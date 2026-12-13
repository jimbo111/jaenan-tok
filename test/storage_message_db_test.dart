import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/storage/message_db.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MeshMessage _msg(int ts, {String channel = 'lobby', String? id}) => MeshMessage(
      id: id ?? 'm$ts',
      channelId: channel,
      senderId: 's',
      senderNickname: 'n',
      content: 'c$ts',
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
      deliveryStatus: DeliveryStatus.delivered,
    );

const _v1Schema = [
  '''CREATE TABLE messages (
    id TEXT PRIMARY KEY, channel_id TEXT NOT NULL, sender_id TEXT NOT NULL,
    sender_nickname TEXT NOT NULL, content TEXT NOT NULL,
    timestamp INTEGER NOT NULL, recipient_id TEXT,
    delivery_status TEXT NOT NULL, message_type TEXT NOT NULL)''',
  'CREATE INDEX idx_messages_channel ON messages(channel_id, timestamp DESC)',
  'CREATE TABLE joined_channels (channel_id TEXT PRIMARY KEY)',
];

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;

  Future<MessageDb> openFresh() async {
    final db = await factory.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: MessageDb.schemaVersion,
          onCreate: MessageDb.createSchema,
          singleInstance: false,
        ));
    return MessageDb.forTesting(db);
  }

  test('loadAllMessages returns the newest N in chronological order', () async {
    final store = await openFresh();
    await store.saveMessages([for (var i = 0; i < 50; i++) _msg(i)]);
    final loaded = await store.loadAllMessages(limit: 10);
    expect(loaded.map((m) => m.timestamp.millisecondsSinceEpoch),
        [40, 41, 42, 43, 44, 45, 46, 47, 48, 49]);
  });

  test('loadMessages returns the newest N of one channel', () async {
    final store = await openFresh();
    await store.saveMessages([
      for (var i = 0; i < 30; i++) _msg(i, channel: i.isEven ? '#a' : '#b'),
    ]);
    final loaded = await store.loadMessages('#a', limit: 3);
    expect(loaded.map((m) => m.timestamp.millisecondsSinceEpoch), [24, 26, 28]);
  });

  test('messages left in sending by a killed app become failed', () async {
    final store = await openFresh();
    await store.saveMessages([
      _msg(1, id: 'interrupted').copyWith(deliveryStatus: DeliveryStatus.sending),
      _msg(2, id: 'sent').copyWith(deliveryStatus: DeliveryStatus.sent),
    ]);
    await MessageDb.failInterruptedSends(await store.database);

    final loaded = await store.loadAllMessages();
    expect(loaded.map((m) => m.deliveryStatus),
        [DeliveryStatus.failed, DeliveryStatus.sent]);
  });

  test('joined channels round trip with protection flag', () async {
    final store = await openFresh();
    await store.saveJoinedChannels({'lobby', '#open', '#locked'},
        protectedChannels: {'#locked'});
    expect(await store.loadJoinedChannels(),
        {'lobby': false, '#open': false, '#locked': true});
  });

  test('overlapping saves do not fail and the last one wins', () async {
    final store = await openFresh();
    final a = store.saveJoinedChannels({'lobby', '#x'});
    final b = store.saveJoinedChannels({'lobby'});
    await Future.wait([a, b]);
    expect((await store.loadJoinedChannels()).keys.toSet(), {'lobby'});
  });

  test('v1 -> v2 upgrade keeps rows and adds the flag and index', () async {
    final path = '${(await factory.getDatabasesPath())}/upgrade_test.db';
    await factory.deleteDatabase(path);
    final v1 = await factory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            for (final sql in _v1Schema) {
              await db.execute(sql);
            }
          },
        ));
    await v1.insert('joined_channels', {'channel_id': '#old'});
    await MessageDb.forTesting(v1).saveMessage(_msg(1));
    await v1.close();

    final v2 = await factory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: MessageDb.schemaVersion,
          onCreate: MessageDb.createSchema,
          onUpgrade: MessageDb.upgradeSchema,
        ));
    final store = MessageDb.forTesting(v2);
    expect(await store.loadJoinedChannels(), {'#old': false});
    expect((await store.loadAllMessages()).single.id, 'm1');
    final idx = await v2.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='index' AND name='idx_messages_timestamp'");
    expect(idx, hasLength(1));
    await v2.close();
    await factory.deleteDatabase(path);
  });

  test('pruneOldMessages keeps only the newest rows', () async {
    final store = await openFresh();
    await store.saveMessages([for (var i = 0; i < 20; i++) _msg(i)]);
    await MessageDb.pruneOldMessages(await store.database, keep: 5);
    final left = await store.loadAllMessages(limit: 100);
    expect(left.map((m) => m.timestamp.millisecondsSinceEpoch),
        [15, 16, 17, 18, 19]);
  });

  test('default prune keeps exactly maxStoredMessages, dropping the oldest',
      () async {
    final store = await openFresh();
    const total = MessageDb.maxStoredMessages + 10;
    await store.saveMessages([for (var i = 0; i < total; i++) _msg(i)]);
    final db = await store.database;
    await MessageDb.pruneOldMessages(db);
    final count =
        (await db.rawQuery('SELECT COUNT(*) AS n FROM messages')).first['n'];
    expect(count, MessageDb.maxStoredMessages);
    final oldest =
        (await db.rawQuery('SELECT MIN(timestamp) AS t FROM messages')).first['t'];
    expect(oldest, 10);
  });
}
