import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/models/channel.dart';

MeshChannel _announce(String id, {bool isProtected = false}) => MeshChannel(
      id: id,
      type: ChannelType.userCreated,
      isPasswordProtected: isProtected,
    );

void main() {
  // MeshManager is a process-wide singleton, so each test uses its own ids.
  final manager = MeshManager.instance;

  group('onChannelAnnounced', () {
    test('a later "open" announce does not clear the protected flag', () {
      manager.onChannelAnnounced(_announce('#sticky', isProtected: true));
      manager.onChannelAnnounced(_announce('#sticky', isProtected: false));
      expect(manager.discoveredChannels['#sticky'], isTrue);
    });

    test('an open channel becomes protected when a peer says so', () {
      manager.onChannelAnnounced(_announce('#upgrade'));
      manager.onChannelAnnounced(_announce('#upgrade', isProtected: true));
      expect(manager.discoveredChannels['#upgrade'], isTrue);
    });

    test('ids without a # prefix are ignored', () {
      manager.onChannelAnnounced(_announce('@0011223344556677'));
      manager.onChannelAnnounced(_announce('plain'));
      manager.onChannelAnnounced(_announce('#'));
      expect(manager.discoveredChannels.containsKey('@0011223344556677'),
          isFalse);
      expect(manager.discoveredChannels.containsKey('plain'), isFalse);
      expect(manager.discoveredChannels.containsKey('#'), isFalse);
    });

    test('joined channels are not listed as discovered', () {
      manager.onChannelAnnounced(_announce(MeshManager.emergencyChannelId));
      expect(manager.discoveredChannels
          .containsKey(MeshManager.emergencyChannelId), isFalse);
    });

    test('a flood of unique announces stays bounded, newest kept', () {
      for (var i = 0; i < 1000; i++) {
        manager.onChannelAnnounced(_announce('#flood$i'));
      }
      expect(manager.discoveredChannels.length, lessThanOrEqualTo(100));
      expect(manager.discoveredChannels.containsKey('#flood999'), isTrue);
      expect(manager.discoveredChannels.containsKey('#flood0'), isFalse);
    });

    test('repeat announces only notify listeners on change', () async {
      final events = <Set<String>>[];
      final sub = manager.channelsStream.listen(events.add);
      manager.onChannelAnnounced(_announce('#quiet'));
      manager.onChannelAnnounced(_announce('#quiet'));
      manager.onChannelAnnounced(_announce('#quiet'));
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(events, hasLength(1));
      // Emitted sets are snapshots the listener cannot mutate.
      expect(() => events.single.add('#x'), throwsUnsupportedError);
    });
  });

  group('joinChannel', () {
    test('the protected flag from peers is advisory: a password-less join '
        'still works', () async {
      // Anyone can announce any channel as protected, so the flag must not
      // be able to lock people out of an open channel.
      manager.onChannelAnnounced(_announce('#locked', isProtected: true));
      expect(await manager.joinChannel('#locked'), isTrue);
      expect(manager.joinedChannels.contains('#locked'), isTrue);
      expect(manager.discoveredChannels.containsKey('#locked'), isFalse);
    });
  });

  group('sendBroadcast', () {
    test('refuses DM channels so DM text is never broadcast', () async {
      final before = manager.messages.length;
      expect(
          await manager.sendBroadcast('secret', channelId: '@0011223344556677'),
          isFalse);
      expect(manager.messages.length, before);
    });
  });

  group('resolveIncomingChannel', () {
    const me = 'aaaaaaaaaaaaaaaa';
    const sender = 'bbbbbbbbbbbbbbbb';
    const joined = {'lobby', '#긴급', '#team'};

    String? resolve(String channelId) => MeshManager.resolveIncomingChannel(
          channelId: channelId,
          senderId: sender,
          myPeerId: me,
          joinedChannels: joined,
        );

    test('a DM addressed to me is filed under the sender', () {
      expect(resolve('@$me'), '@$sender');
    });

    test('a DM channel addressed to someone else is dropped', () {
      // Without this check a third peer could post into my DM thread with C.
      expect(resolve('@cccccccccccccccc'), isNull);
      expect(resolve('@$sender'), isNull);
    });

    test('joined channels pass, others are dropped', () {
      expect(resolve('#team'), '#team');
      expect(resolve('lobby'), 'lobby');
      expect(resolve('#other'), isNull);
    });
  });
}
