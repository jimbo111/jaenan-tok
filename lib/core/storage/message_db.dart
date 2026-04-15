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

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'jaenan_tok_messages.db');

    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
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
          CREATE TABLE joined_channels (
            channel_id TEXT PRIMARY KEY
          )
        ''');
      },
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

  /// 특정 채널의 메시지 로드 (최신순)
  Future<List<MeshMessage>> loadMessages(String channelId,
      {int limit = 200}) async {
    final db = await database;
    final maps = await db.query(
      'messages',
      where: 'channel_id = ?',
      whereArgs: [channelId],
      orderBy: 'timestamp ASC',
      limit: limit,
    );
    return maps.map(_messageFromMap).toList();
  }

  /// 모든 메시지 로드 (앱 시작 시)
  Future<List<MeshMessage>> loadAllMessages({int limit = 1000}) async {
    final db = await database;
    final maps = await db.query(
      'messages',
      orderBy: 'timestamp ASC',
      limit: limit,
    );
    return maps.map(_messageFromMap).toList();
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
  Future<void> saveJoinedChannels(Set<String> channels) async {
    final db = await database;
    await db.delete('joined_channels');
    final batch = db.batch();
    for (final ch in channels) {
      batch.insert('joined_channels', {'channel_id': ch});
    }
    await batch.commit(noResult: true);
  }

  /// 참여 중인 채널 로드
  Future<Set<String>> loadJoinedChannels() async {
    final db = await database;
    final maps = await db.query('joined_channels');
    return maps.map((m) => m['channel_id'] as String).toSet();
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
    await _db?.close();
    _db = null;
  }
}
