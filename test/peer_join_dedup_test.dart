import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';

/// Join/leave banners: BleMeshService reports a peer on every announce and
/// may report a disconnect more than once, so MeshManager must add one
/// system message per real transition.
void main() {
  // MeshManager is a process-wide singleton, so each test uses its own peer.
  final manager = MeshManager.instance;
  var nextPeer = 0;

  MeshPeer newPeer() {
    final n = nextPeer++;
    return MeshPeer(id: 'peer-$n', nickname: 'nick-$n');
  }

  int count(String kind, MeshPeer peer) => manager.messages
      .where((m) =>
          m.messageType == ContentType.system &&
          m.senderId == kind &&
          m.content == peer.nickname)
      .length;

  int joins(MeshPeer peer) => count(MeshMessage.systemJoinId, peer);
  int leaves(MeshPeer peer) => count(MeshMessage.systemLeaveId, peer);

  group('join banner', () {
    test('repeated connects of one peer add a single banner', () {
      final peer = newPeer();
      manager.onPeerConnected(peer);
      manager.onPeerConnected(peer);
      manager.onPeerConnected(peer);

      expect(joins(peer), 1);
      expect(leaves(peer), 0);
    });

    test('each peer gets its own banner', () {
      final a = newPeer(), b = newPeer();
      manager.onPeerConnected(a);
      manager.onPeerConnected(b);

      expect(joins(a), 1);
      expect(joins(b), 1);
    });

    test('banners go to the lobby as delivered system messages', () {
      final peer = newPeer();
      manager.onPeerConnected(peer);

      final banner = manager.messages.lastWhere((m) =>
          m.senderId == MeshMessage.systemJoinId && m.content == peer.nickname);
      expect(banner.channelId, 'lobby');
      expect(banner.deliveryStatus, DeliveryStatus.delivered);
    });
  });

  group('leave banner', () {
    test('repeated disconnects of one peer add a single banner', () {
      final peer = newPeer();
      manager.onPeerConnected(peer);
      manager.onPeerDisconnected(peer.id);
      manager.onPeerDisconnected(peer.id);
      manager.onPeerDisconnected(peer.id);

      expect(leaves(peer), 1);
    });

    test('a disconnect for a peer that never connected adds nothing', () {
      final before = manager.messages.length;
      manager.onPeerDisconnected('never-connected');

      expect(manager.messages.length, before);
    });
  });

  test('connect, disconnect, reconnect gives two joins and one leave', () {
    final peer = newPeer();
    manager.onPeerConnected(peer);
    manager.onPeerDisconnected(peer.id);
    manager.onPeerConnected(peer);

    expect(joins(peer), 2);
    expect(leaves(peer), 1);
    expect(manager.connectedPeers.where((p) => p.id == peer.id), hasLength(1));
  });
}
