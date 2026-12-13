import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

import '../../models/message.dart';

/// SQLite 메시지 영구 저장소
///
/// 앱 재시작 후에도 메시지 이력을 보존합니다.
/// 재난 상황에서 배터리 방전/폰 재시작 후 컨텍스트 유지에 필수적입니다.
class MessageDb {
  static MessageDb? _instance;
  static MessageDb get instance => _instance ??= MessageDb._();

  MessageDb._();

  /// Binds to an already-open database (tests use an in-memory one).
  @visibleForTesting
  MessageDb.forTesting(Database db) : _dbFuture = Future.value(db);

  /// Replaces the shared instance (tests).
  @visibleForTesting
  static void debugSetInstance(MessageDb db) => _instance = db;

  /// Schema version. v2 adds idx_messages_timestamp and
  /// joined_channels.is_protected.
  static const int schemaVersion = 2;

  /// Rows kept on disk. Older messages are pruned each time the database is
  /// opened so storage cannot grow without bound over months of relaying.
  static const int maxStoredMessages = 50000;

  // The future itself is cached, not its result, so concurrent first
  // callers share one open instead of each opening its own connection.
  Future<Database>? _dbFuture;

  Future<Database> get database => _dbFuture ??= _initDb();

  Future<Database> _initDb() async {
    try {
      final dbPath = await getDatabasesPath();
      final path = p.join(dbPath, 'jaenan_tok_messages.db');

      return await openDatabase(
        path,
        version: schemaVersion,
        onCreate: createSchema,
        onUpgrade: upgradeSchema,
        onOpen: (db) async {
          await pruneOldMessages(db);
          await failInterruptedSends(db);
        },
      );
    } catch (_) {
      // Do not cache a failed open; let the next caller retry.
      _dbFuture = null;
      rethrow;
    }
  }

  /// Creates the current schema on a fresh database.
  @visibleForTesting
  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE messages (
        id TEXT PRIMARY KEY,
        channel_id TEXT NOT NULL,
        sender_id TEXT NOT NULL,
        sender_nickname TEXT NOT NULL,
        content TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        recipient_id TEXT,
        delivery_status TEXT NOT NULL,
        message_type TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_messages_channel
      ON messages(channel_id, timestamp DESC)
    ''');

    await db.execute('''
      CREATE INDEX idx_messages_timestamp ON messages(timestamp)
    ''');

    await db.execute('''
      CREATE TABLE joined_channels (
        channel_id TEXT PRIMARY KEY,
        is_protected INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  /// Migrates an existing database without losing rows.
  @visibleForTesting
  static Future<void> upgradeSchema(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Startup loads the newest messages across all channels; without this
      // index that query scans and sorts the whole table.
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_messages_timestamp ON messages(timestamp)');
      // Rows from v1 predate the flag and default to unprotected, which is
      // how v1 treated them.
      await db.execute('ALTER TABLE joined_channels '
          'ADD COLUMN is_protected INTEGER NOT NULL DEFAULT 0');
    }
  }

  /// Deletes everything but the newest [maxStoredMessages] messages.
  @visibleForTesting
  static Future<void> pruneOldMessages(Database db,
      {int keep = maxStoredMessages}) async {
    await db.rawDelete(
      'DELETE FROM messages WHERE id IN '
      '(SELECT id FROM messages ORDER BY timestamp DESC LIMIT -1 OFFSET ?)',
      [keep],
    );
  }

  /// Marks messages still stored as sending as failed. Run when the
  /// database is opened: nothing can be in flight then, so such a row means
  /// the app was killed mid-send and would otherwise show as sending forever.
  @visibleForTesting
  static Future<void> failInterruptedSends(Database db) async {
    await db.update(
      'messages',
      {'delivery_status': DeliveryStatus.failed.name},
      where: 'delivery_status = ?',
      whereArgs: [DeliveryStatus.sending.name],
    );
  }

  // -- 메시지 CRUD --

  /// 메시지 저장 (삽입 또는 업데이트)
  Future<void> saveMessage(MeshMessage message) async {
    final db = await database;
    await db.insert(
      'messages',
      _messageToMap(message),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 여러 메시지 일괄 저장
  Future<void> saveMessages(List<MeshMessage> messages) async {
    final db = await database;
    final batch = db.batch();
    for (final msg in messages) {
      batch.insert(
        'messages',
        _messageToMap(msg),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// 특정 채널의 메시지 로드 (최신 [limit]개, 오래된 것부터 정렬)
  Future<List<MeshMessage>> loadMessages(String channelId,
      {int limit = 200}) async {
    final db = await database;
    // Select the newest rows, then flip to chronological order. Ordering
    // ASC with LIMIT would return the oldest rows instead.
    final maps = await db.query(
      'messages',
      where: 'channel_id = ?',
      whereArgs: [channelId],
      orderBy: 'timestamp DESC, rowid DESC',
      limit: limit,
    );
    return maps.reversed.map(_messageFromMap).toList();
  }

  /// 모든 메시지 로드 (앱 시작 시) — 최신 [limit]개, 오래된 것부터 정렬
  Future<List<MeshMessage>> loadAllMessages({int limit = 1000}) async {
    final db = await database;
    final maps = await db.query(
      'messages',
      orderBy: 'timestamp DESC, rowid DESC',
      limit: limit,
    );
    return maps.reversed.map(_messageFromMap).toList();
  }

  /// 메시지 전달 상태 업데이트
  Future<void> updateDeliveryStatus(
      String messageId, DeliveryStatus status) async {
    final db = await database;
    await db.update(
      'messages',
      {'delivery_status': status.name},
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  /// 모든 메시지 삭제
  Future<void> deleteAllMessages() async {
    final db = await database;
    await db.delete('messages');
  }

  // -- 채널 영구 저장 --

  /// 참여 중인 채널 저장
  ///
  /// [protectedChannels] marks which of [channels] are password protected.
  Future<void> saveJoinedChannels(Set<String> channels,
      {Set<String> protectedChannels = const {}}) async {
    // Snapshot before the first await: callers pass live sets that may
    // change while the database opens.
    final rows = [
      for (final ch in channels)
        {
          'channel_id': ch,
          'is_protected': protectedChannels.contains(ch) ? 1 : 0,
        },
    ];
    final db = await database;
    // One transaction: sqflite serializes transactions, so overlapping
    // saves (join then leave in quick succession) cannot interleave their
    // delete and inserts and leave a stale or failed write behind.
    await db.transaction((txn) async {
      await txn.delete('joined_channels');
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert('joined_channels', row);
      }
      await batch.commit(noResult: true);
    });
  }

  /// 참여 중인 채널 로드 — channelId → isProtected
  Future<Map<String, bool>> loadJoinedChannels() async {
    final db = await database;
    final maps = await db.query('joined_channels');
    return {
      for (final m in maps)
        m['channel_id'] as String: (m['is_protected'] as int? ?? 0) != 0,
    };
  }

  // -- 변환 헬퍼 --

  Map<String, dynamic> _messageToMap(MeshMessage msg) => {
        'id': msg.id,
        'channel_id': msg.channelId,
        'sender_id': msg.senderId,
        'sender_nickname': msg.senderNickname,
        'content': msg.content,
        'timestamp': msg.timestamp.millisecondsSinceEpoch,
        'recipient_id': msg.recipientId,
        'delivery_status': msg.deliveryStatus.name,
        'message_type': msg.messageType.name,
      };

  MeshMessage _messageFromMap(Map<String, dynamic> map) => MeshMessage(
        id: map['id'] as String,
        channelId: map['channel_id'] as String,
        senderId: map['sender_id'] as String,
        senderNickname: map['sender_nickname'] as String,
        content: map['content'] as String,
        timestamp:
            DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
        recipientId: map['recipient_id'] as String?,
        deliveryStatus: DeliveryStatus.values.firstWhere(
            (e) => e.name == map['delivery_status'],
            orElse: () => DeliveryStatus.delivered),
        messageType: ContentType.values.firstWhere(
            (e) => e.name == map['message_type'],
            orElse: () => ContentType.text),
      );

  /// 데이터베이스 닫기
  Future<void> close() async {
    final pending = _dbFuture;
    _dbFuture = null;
    if (pending != null) await (await pending).close();
  }
}
