import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/protocol/payload_codec.dart';

Uint8List _id(int seed) => Uint8List.fromList(List.generate(8, (i) => seed + i));

void main() {
  group('MeshPacket.toBinaryData', () {
    test('rejects a payload that does not fit the uint16 length field', () {
      // Regression: the length field was written with setUint16, which keeps
      // only the low 16 bits, so a 65536-byte payload was announced as 0
      // bytes and every receiver mis-parsed the packet.
      final packet = MeshPacket(
        type: MessageType.message,
        senderId: _id(1),
        payload: Uint8List(MeshConstants.maxPayloadSize + 1),
      );
      expect(packet.toBinaryData(), isNull);
    });

    test('accepts a payload of exactly maxPayloadSize', () {
      final packet = MeshPacket(
        type: MessageType.message,
        senderId: _id(1),
        payload: Uint8List(MeshConstants.maxPayloadSize),
      );
      final parsed = MeshPacket.fromBinaryData(packet.toBinaryData()!);
      expect(parsed, isNotNull);
      expect(parsed!.payload.length, MeshConstants.maxPayloadSize);
    });

    test('rejects a ttl that does not fit one byte', () {
      final packet = MeshPacket(
        type: MessageType.message,
        ttl: 256,
        senderId: _id(1),
        payload: Uint8List(1),
      );
      expect(packet.toBinaryData(), isNull);
    });

    test('wire layout is unchanged (v1 compatibility)', () {
      final packet = MeshPacket(
        type: MessageType.message,
        ttl: 7,
        timestamp: 0x0102030405060708,
        senderId: _id(0x10),
        recipientId: _id(0x20),
        payload: Uint8List.fromList([0xAA, 0xBB]),
        signature: Uint8List(64)..fillRange(0, 64, 0xCC),
      );
      final bytes = packet.toBinaryData()!;
      expect(bytes.sublist(0, 14), [
        0x01, 0x04, 0x07, // version, type, ttl
        1, 2, 3, 4, 5, 6, 7, 8, // timestamp
        0x03, // flags: recipient + signature
        0x00, 0x02, // payload length
      ]);
      expect(bytes.length, 14 + 8 + 8 + 2 + 64);
    });
  });

  group('MeshPacket.fromBinaryData', () {
    test('never throws on random or truncated input', () {
      final rng = Random(42);
      final valid = MeshPacket(
        type: MessageType.message,
        senderId: _id(1),
        recipientId: _id(9),
        payload: Uint8List.fromList(utf8.encode('hello')),
        signature: Uint8List(64),
      ).toBinaryData()!;

      for (var len = 0; len <= valid.length; len++) {
        expect(() => MeshPacket.fromBinaryData(valid.sublist(0, len)),
            returnsNormally);
      }
      for (var i = 0; i < 5000; i++) {
        final data = Uint8List.fromList(
            List.generate(rng.nextInt(120), (_) => rng.nextInt(256)));
        if (data.isNotEmpty) data[0] = MeshConstants.protocolVersion;
        if (data.length > 1) data[1] = 1 + rng.nextInt(12);
        expect(() => MeshPacket.fromBinaryData(data), returnsNormally);
      }
    });

    test('parses from a view with a non-zero offset', () {
      final bytes = MeshPacket(
        type: MessageType.announce,
        senderId: _id(1),
        payload: Uint8List.fromList([1, 2, 3]),
      ).toBinaryData()!;
      final backing = Uint8List(bytes.length + 5)..setRange(5, 5 + bytes.length, bytes);
      final view = Uint8List.sublistView(backing, 5);
      final parsed = MeshPacket.fromBinaryData(view);
      expect(parsed, isNotNull);
      expect(parsed!.payload, [1, 2, 3]);
    });

    test('rejects unknown message types', () {
      final bytes = MeshPacket(
        type: MessageType.message,
        senderId: _id(1),
        payload: Uint8List(0),
      ).toBinaryData()!;
      bytes[1] = 0x7F;
      expect(MeshPacket.fromBinaryData(bytes), isNull);
    });
  });

  group('MeshPacket.messageId', () {
    test('is stable across relays (ttl and signature excluded)', () {
      final original = MeshPacket(
        type: MessageType.message,
        timestamp: 1000,
        senderId: _id(1),
        payload: Uint8List.fromList([1]),
      );
      final relayed = original.withSignature(Uint8List(64)).decrementTtl();
      expect(relayed.messageId, original.messageId);
    });
  });

  group('PayloadCodec', () {
    test('text round trip with multibyte channel and text', () {
      final encoded = PayloadCodec.encodeTextMessage('안녕 [SOS]', '#대피소');
      final decoded = PayloadCodec.decodeTextMessage(encoded);
      expect(decoded?.channelId, '#대피소');
      expect(decoded?.text, '안녕 [SOS]');
    });

    test('channel announce round trip keeps the protected flag', () {
      for (final isProtected in [true, false]) {
        final decoded = PayloadCodec.decodeChannelAnnounce(
          PayloadCodec.encodeChannelAnnounce(
              channelId: '#shelter', isProtected: isProtected),
        );
        expect(decoded?.channelId, '#shelter');
        expect(decoded?.isProtected, isProtected);
      }
    });

    test('decoders return null on malformed input instead of throwing', () {
      final rng = Random(7);
      for (var i = 0; i < 3000; i++) {
        final data = Uint8List.fromList(
            List.generate(rng.nextInt(80), (_) => rng.nextInt(256)));
        expect(() => PayloadCodec.decodeTextMessage(data), returnsNormally);
        expect(() => PayloadCodec.decodeAnnounce(data), returnsNormally);
        expect(() => PayloadCodec.decodeChannelAnnounce(data), returnsNormally);
      }
      // Invalid UTF-8 in the channel id.
      expect(
          PayloadCodec.decodeTextMessage(Uint8List.fromList([0, 1, 0xFF, 0x41])),
          isNull);
    });
  });
}
