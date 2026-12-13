import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/crypto/encryption_service.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/core/storage/message_db.dart';
import 'package:jaenan_tok/models/channel.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A store whose reads fail until [failing] is cleared.
class _FlakyDb extends MessageDb {
  _FlakyDb(super.db) : super.forTesting();

  bool failing = true;

  @override
  Future<List<MeshMessage>> loadAllMessages({int limit = 1000}) => failing
      ? Future.error(StateError('disk error'))
      : super.loadAllMessages(limit: limit);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  Future<Database> openDb() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: MessageDb.schemaVersion,
        onCreate: MessageDb.createSchema,
        singleInstance: false,
      ));

  // MeshManager is a process-wide singleton and restores only once, so the
  // tests run in order against one manager.
  final manager = MeshManager.instance;
  late _FlakyDb store;

  /// Lets the manager's fire-and-forget writes reach the database.
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await IdentityService.instance.initialize();
    store = _FlakyDb(await openDb());
    MessageDb.debugSetInstance(store);
    await store.saveJoinedChannels({'lobby', '#open', '#locked'},
        protectedChannels: {'#locked'});
  });

  test('a failed restore is retried and does not wipe the saved channels',
      () async {
    await expectLater(manager.restoreSavedState(), throwsStateError);

    // Channel changes before a successful restore must not overwrite what
    // is still only on disk.
    expect(await manager.joinChannel('#early'), isTrue);
    await settle();
    expect((await store.loadJoinedChannels()).keys,
        containsAll(['#open', '#locked']));

    store.failing = false;
    await manager.restoreSavedState();
    expect(manager.joinedChannels, containsAll(['#open', '#early']));
  });

  test('a restored protected channel is offered as discovered, not joined',
      () {
    expect(manager.joinedChannels.contains('#open'), isTrue);
    expect(manager.joinedChannels.contains('#locked'), isFalse);
    expect(manager.discoveredChannels['#locked'], isTrue);
  });

  test('saving channels keeps a protected channel that awaits its password',
      () async {
    expect(await manager.joinChannel('#new'), isTrue);
    await settle();

    final saved = await store.loadJoinedChannels();
    expect(saved['#new'], isFalse);
    expect(saved['#locked'], isTrue);
    expect(manager.joinedChannels.contains('#locked'), isFalse);
  });

  test('joining it with the password keeps it saved as protected', () async {
    expect(await manager.joinChannel('#locked', password: 'pw'), isTrue);
    await settle();

    expect(manager.joinedChannels.contains('#locked'), isTrue);
    expect((await store.loadJoinedChannels())['#locked'], isTrue);
  });

  test('leaving it removes it from storage', () async {
    manager.leaveChannel('#locked');
    await settle();

    expect((await store.loadJoinedChannels()).containsKey('#locked'), isFalse);
  });

  test('a failed database write does not raise an unhandled error', () async {
    final closed = await openDb();
    await closed.close();
    MessageDb.debugSetInstance(MessageDb.forTesting(closed));
    addTearDown(() => MessageDb.debugSetInstance(store));

    await manager.sendBroadcast('hello', channelId: 'lobby');
    manager.leaveChannel('#new');
    await settle();
  });

  test('join and leave are stored as nickname plus kind, not as Korean text',
      () {
    manager.onPeerConnected(MeshPeer(id: 'p1', nickname: 'Kim'));
    manager.onPeerDisconnected('p1');

    final system = manager.messages
        .where((m) => m.messageType == ContentType.system)
        .toList();
    expect(system.map((m) => m.senderId),
        [MeshMessage.systemJoinId, MeshMessage.systemLeaveId]);
    expect(system.map((m) => m.content), ['Kim', 'Kim']);
  });

  test('a failed send reports MeshError.sendFailed', () async {
    final errors = <MeshError?>[];
    final sub = manager.errorStream.listen(errors.add);
    expect(await manager.sendBroadcast('hello', channelId: 'lobby'), isFalse);
    await settle();
    await sub.cancel();

    expect(errors, [MeshError.sendFailed]);
  });

  test('a DM without a session reports MeshError.dmSessionNotReady', () async {
    final errors = <MeshError?>[];
    final sub = manager.errorStream.listen(errors.add);
    expect(await manager.sendDirectMessage('hi', '0011223344556677'), isFalse);
    await settle();
    await sub.cancel();

    expect(errors, [MeshError.dmSessionNotReady]);
  });

  test('clearLocalData drops messages, channels, channel keys and sessions',
      () async {
    final encryption = EncryptionService.instance;
    expect(await manager.joinChannel('#open2'), isTrue);
    expect(await manager.joinChannel('#secret', password: 'pw'), isTrue);
    manager.onChannelAnnounced(MeshChannel(
        id: '#nearby', type: ChannelType.userCreated));
    expect(encryption.registerPeer('p1', Uint8List(32)), isTrue);
    expect(manager.messages, isNotEmpty);
    final emitted = <List<MeshMessage>>[];
    final sub = manager.messagesStream.listen(emitted.add);

    manager.clearLocalData();
    await settle();
    await sub.cancel();

    const defaults = {'lobby', MeshManager.emergencyChannelId};
    expect(manager.messages, isEmpty);
    expect(emitted.last, isEmpty);
    expect(manager.joinedChannels, defaults);
    expect(manager.discoveredChannels, isEmpty);
    expect(manager.currentChannel, 'lobby');
    expect((await store.loadJoinedChannels()).keys.toSet(), defaults);
    expect(encryption.hasChannelKey('#secret'), isFalse);
    // The pin went with the session: a different key is accepted again.
    expect(encryption.registerPeer('p1', Uint8List(32)..[0] = 1), isTrue);
    // A protected channel is not remembered as protected either.
    expect(await manager.joinChannel('#secret'), isTrue);
  });
}
