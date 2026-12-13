import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/ble/ble_mesh_service.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/protocol/fragmentation.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/protocol/payload_codec.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = BleMeshService.instance;
  final identity = IdentityService.instance;
  late List<Uint8List> frames;

  // About 1,500 bytes of UTF-8, the chat box limit.
  final longText = '가나다라마' * 100;

  /// A link that carries [limit] bytes per write, like one at MTU 185.
  void link({int limit = MeshConstants.defaultMtu, int? failAt}) {
    frames = [];
    service.debugSendSink = (frame) {
      if (frame.length > limit) return false;
      if (frames.length == failAt) return false;
      frames.add(frame);
      return true;
    };
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await identity.initialize();
  });

  tearDown(() => service.debugSendSink = null);

  Future<bool> verifies(MeshPacket packet) => identity.verifySignature(
        signature: packet.signature!,
        data: packet.dataToSign,
        publicKey: identity.signingPublicKey,
      );

  test('a message that fits one 182-byte write goes out unfragmented, '
      'byte for byte as before', () async {
    link();
    // 86 bytes of packet overhead, 2 + 5 of channel id: exactly 182.
    final text = 'a' * (MeshConstants.defaultMtu - 86 - 2 - 5);

    expect(await service.sendMessage(text, channelId: 'lobby'), isTrue);

    expect(frames, hasLength(1));
    expect(frames.single.length, MeshConstants.defaultMtu);
    final sent = MeshPacket.fromBinaryData(frames.single)!;
    // What v1.0.1 builds for the same input (Ed25519 is deterministic).
    final expected = MeshPacket(
      type: MessageType.message,
      senderId: identity.myPeerIdBytes,
      timestamp: sent.timestamp,
      payload: PayloadCodec.encodeTextMessage(text, 'lobby'),
    );
    final signed = expected
        .withSignature(await identity.sign(expected.dataToSign));
    expect(frames.single, signed.toBinaryData());
  });

  test('one byte more is sent as fragments that reassemble to the signed '
      'packet', () async {
    link();
    final text = 'a' * (MeshConstants.defaultMtu - 86 - 2 - 5 + 1);

    expect(await service.sendMessage(text, channelId: 'lobby'), isTrue);

    expect(frames, hasLength(3));
    final reassembler = Reassembler();
    Uint8List? inner;
    for (final frame in frames) {
      expect(frame.length, lessThanOrEqualTo(MeshConstants.defaultMtu));
      final packet = MeshPacket.fromBinaryData(frame)!;
      expect(await verifies(packet), isTrue);
      expect(packet.ttl, MeshConstants.defaultTtl);
      inner = reassembler.add(Fragment.parse(packet)!, identity.myPeerId, 'l');
    }
    final message = MeshPacket.fromBinaryData(inner!)!;
    expect(message.type, MessageType.message);
    expect(await verifies(message), isTrue);
    expect(PayloadCodec.decodeTextMessage(message.payload)!.text, text);
    expect(MeshPacket.fromBinaryData(frames.first)!.timestamp,
        message.timestamp);
  });

  test('the chat box limit in Korean is sent in order and succeeds',
      () async {
    link();
    expect(await service.sendMessage(longText, channelId: 'lobby'), isTrue);

    final fragments = [
      for (final f in frames) Fragment.parse(MeshPacket.fromBinaryData(f)!)!,
    ];
    expect(fragments.map((f) => f.index),
        List.generate(fragments.first.total, (i) => i));
  });

  test('a link that carries the whole packet also gets it whole, first',
      () async {
    link(limit: 509);
    final text = 'b' * 300;

    expect(await service.sendMessage(text, channelId: 'lobby'), isTrue);

    final whole = MeshPacket.fromBinaryData(frames.first)!;
    expect(whole.type, MessageType.message);
    expect(PayloadCodec.decodeTextMessage(whole.payload)!.text, text);
    final rest = frames.skip(1).map((f) => MeshPacket.fromBinaryData(f)!);
    expect(rest.every((p) => Fragmentation.isFragment(p.type)), isTrue);
    expect(rest, isNotEmpty);
  });

  test('the send fails when a fragment is accepted by no link, and stops '
      'there', () async {
    link(failAt: 2);
    expect(await service.sendMessage(longText, channelId: 'lobby'), isFalse);
    expect(frames, hasLength(2));
  });

  test('a packet over the fragmentation cap is reported as failed', () async {
    link();
    final text = 'c' * Fragmentation.maxInnerSize;
    expect(await service.sendMessage(text, channelId: 'lobby'), isFalse);
    expect(frames, isEmpty);
  });

  test('fragments leave at least 30 ms apart', () async {
    expect(BleMeshService.fragmentGap, const Duration(milliseconds: 30));
    final clock = Stopwatch()..start();
    final sentAt = <int>[];
    service.debugSendSink = (frame) {
      // The whole packet is offered first; this link is too small for it.
      if (frame.length > MeshConstants.defaultMtu) return false;
      sentAt.add(clock.elapsedMilliseconds);
      return true;
    };

    expect(await service.sendMessage('d' * 400, channelId: 'lobby'), isTrue);

    expect(sentAt.length, greaterThan(4));
    for (var i = 1; i < sentAt.length; i++) {
      // 1 ms of slack for the truncation of both readings.
      expect(sentAt[i] - sentAt[i - 1], greaterThanOrEqualTo(29),
          reason: 'fragment $i');
    }
  });

  test('fragment writes are acknowledged with a 3 s timeout; other writes '
      'are unchanged', () {
    expect(BleMeshService.writeMode(acknowledged: true, canAcknowledge: true),
        (withoutResponse: false, timeout: 3));
    // A peer whose characteristic lacks the write property.
    expect(BleMeshService.writeMode(acknowledged: true, canAcknowledge: false),
        (withoutResponse: true, timeout: 15));
    expect(BleMeshService.writeMode(acknowledged: false, canAcknowledge: true),
        (withoutResponse: true, timeout: 15));
  });

  test('with no link nothing is sent', () async {
    expect(await service.sendMessage(longText, channelId: 'lobby'), isFalse);
  });
}
