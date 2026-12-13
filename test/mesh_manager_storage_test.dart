import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/core/storage/message_db.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  late MessageDb store;

  /// Lets the manager's fire-and-forget writes reach the database.
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await IdentityService.instance.initialize();
    store = MessageDb.forTesting(await openDb());
    MessageDb.debugSetInstance(store);
    await store.saveJoinedChannels({'lobby', '#open', '#locked'},
        protectedChannels: {'#locked'});
    await manager.restoreSavedState();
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
}
