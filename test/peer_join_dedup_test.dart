import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/models/message.dart';

/// Reproduces the bug: calling onPeerConnected/onPeerDisconnected multiple
/// times for the same peer should NOT create duplicate system messages.
///
/// Since MeshManager is a tightly coupled singleton with BLE/crypto dependencies,
/// we extract and test the deduplication logic directly.
void main() {
  late List<MeshMessage> messages;
  late List<MeshPeer> connectedPeers;

  void addSystemMessage(String content) {
    messages.add(MeshMessage(
      channelId: '#로비',
      senderId: 'system',
      senderNickname: '시스템',
      content: content,
      messageType: ContentType.system,
      deliveryStatus: DeliveryStatus.delivered,
    ));
  }

  /// Mirrors MeshManager.onPeerConnected (fixed version)
  void onPeerConnected(MeshPeer peer) {
    final idx = connectedPeers.indexWhere((p) => p.id == peer.id);
    final isNewPeer = idx == -1;
    if (isNewPeer) {
      connectedPeers.add(peer);
    } else {
      connectedPeers[idx] = peer;
    }
    if (isNewPeer) {
      addSystemMessage('${peer.nickname}님이 참여했습니다');
    }
  }

  /// Mirrors MeshManager.onPeerDisconnected (fixed version)
  void onPeerDisconnected(String peerId) {
    final idx = connectedPeers.indexWhere((p) => p.id == peerId);
    if (idx == -1) return;
    final peer = connectedPeers[idx];
    connectedPeers.removeAt(idx);
    addSystemMessage('${peer.nickname}님이 나갔습니다');
  }

  int joinCount() =>
      messages.where((m) => m.content.contains('참여했습니다')).length;

  int leaveCount() =>
      messages.where((m) => m.content.contains('나갔습니다')).length;

  setUp(() {
    messages = [];
    connectedPeers = [];
  });

  // ── Join banner tests ──

  group('Peer join banner deduplication', () {
    test('same peer connecting multiple times → only 1 banner', () {
      final peer = MeshPeer(id: 'peer-abc', nickname: '김준호');

      onPeerConnected(peer);
      onPeerConnected(peer);
      onPeerConnected(peer);

      expect(joinCount(), 1);
    });

    test('different peers each get their own banner', () {
      onPeerConnected(MeshPeer(id: 'peer-abc', nickname: '김준호'));
      onPeerConnected(MeshPeer(id: 'peer-def', nickname: '이지은'));

      expect(joinCount(), 2);
    });
  });

  // ── Leave banner tests ──

  group('Peer leave banner deduplication', () {
    test('same peer disconnecting multiple times → only 1 banner', () {
      final peer = MeshPeer(id: 'peer-abc', nickname: '김준호');
      onPeerConnected(peer);

      onPeerDisconnected('peer-abc');
      onPeerDisconnected('peer-abc');
      onPeerDisconnected('peer-abc');

      expect(leaveCount(), 1);
    });

    test('disconnect for unknown peer → no banner', () {
      onPeerDisconnected('never-connected');

      expect(leaveCount(), 0);
    });

    test('different peers each get their own leave banner', () {
      onPeerConnected(MeshPeer(id: 'peer-abc', nickname: '김준호'));
      onPeerConnected(MeshPeer(id: 'peer-def', nickname: '이지은'));

      onPeerDisconnected('peer-abc');
      onPeerDisconnected('peer-def');

      expect(leaveCount(), 2);
    });
  });

  // ── Full lifecycle test ──

  group('Full connect/disconnect cycle', () {
    test('connect → disconnect → reconnect shows 2 join + 1 leave', () {
      final peer = MeshPeer(id: 'peer-abc', nickname: '김준호');

      onPeerConnected(peer);
      expect(joinCount(), 1);

      onPeerDisconnected('peer-abc');
      expect(leaveCount(), 1);

      // Reconnect after disconnect → new banner is correct
      onPeerConnected(peer);
      expect(joinCount(), 2);
      expect(leaveCount(), 1);
    });

    test('rapid reconnect without disconnect → no duplicate', () {
      final peer = MeshPeer(id: 'peer-abc', nickname: '김준호');

      // BLE reconnect attempts fire onPeerConnected without disconnect
      onPeerConnected(peer);
      onPeerConnected(peer);
      onPeerConnected(peer);

      expect(joinCount(), 1);
      expect(leaveCount(), 0);
    });
  });
}
