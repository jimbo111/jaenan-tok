import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:cryptography/cryptography.dart';
import 'package:jaenan_tok/core/ble/ble_mesh_service.dart';
import 'package:jaenan_tok/core/protocol/fragmentation.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/protocol/payload_codec.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/channel.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';

/// Shared helpers for the frag_* tests.

class RecordingDelegate implements BleMeshDelegate {
  final List<MeshMessage> messages = [];

  @override
  void onMessageReceived(MeshMessage message) => messages.add(message);
  @override
  void onPeerConnected(MeshPeer peer) {}
  @override
  void onPeerDisconnected(String peerId) {}
  @override
  void onPeerListUpdated(List<MeshPeer> peers) {}
  @override
  void onChannelAnnounced(MeshChannel channel) {}
  @override
  void onBluetoothStateChanged(BleMeshBluetoothState state) {}
}

/// A remote peer with its own Ed25519 identity.
class RemotePeer {
  RemotePeer(this.idBytes, this.keyPair, this.signingPublicKey);

  final Uint8List idBytes;
  final SimpleKeyPair keyPair;
  final Uint8List signingPublicKey;

  String get id => hex.encode(idBytes);

  static Future<RemotePeer> create(List<int> id) async {
    final keyPair = await Ed25519().newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    return RemotePeer(
        Uint8List.fromList(id), keyPair, Uint8List.fromList(publicKey.bytes));
  }

  Future<MeshPacket> sign(MeshPacket packet) async {
    final sig = await Ed25519().sign(packet.dataToSign, keyPair: keyPair);
    return packet.withSignature(Uint8List.fromList(sig.bytes));
  }

  MeshPacket announce() => MeshPacket(
        type: MessageType.announce,
        senderId: idBytes,
        payload: PayloadCodec.encodeAnnounce(
          nickname: 'remote',
          publicKey: Uint8List(32),
          signingPublicKey: signingPublicKey,
        ),
      );

  MeshPacket text(String body, {String channel = 'lobby', int? timestamp}) =>
      MeshPacket(
        type: MessageType.message,
        senderId: idBytes,
        timestamp: timestamp,
        payload: PayloadCodec.encodeTextMessage(body, channel),
      );

  /// The signed text message and the signed fragments that carry it.
  Future<({MeshPacket inner, List<MeshPacket> fragments})> fragmented(
      String body,
      {String channel = 'lobby'}) async {
    final inner = await sign(text(body, channel: channel));
    final unsigned = Fragmentation.split(inner.toBinaryData()!,
        senderId: idBytes, timestamp: inner.timestamp)!;
    return (
      inner: inner,
      fragments: [for (final f in unsigned) await sign(f)],
    );
  }
}

/// [length] bytes that differ from position to position and by [seed].
Uint8List patternBytes(int length, [int seed = 0]) => Uint8List.fromList(
    List.generate(length, (i) => (i * 31 + seed * 7 + (i >> 8)) & 0xFF));
