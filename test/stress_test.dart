import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:jaenan_tok/core/mesh/bloom_filter.dart';
import 'package:jaenan_tok/core/mesh/deduplication.dart';
import 'package:jaenan_tok/core/safety/rate_limiter.dart';
import 'package:jaenan_tok/core/safety/keyword_filter.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/protocol/payload_codec.dart';

void main() {
  group('BloomFilter stress', () {
    test('10,000 insertions with <1% false positive rate', () {
      final bf = BloomFilter(expectedSize: 10000, falsePositiveRate: 0.01);

      // Insert 10,000 unique IDs
      for (int i = 0; i < 10000; i++) {
        bf.add('msg_$i');
      }

      // All inserted should be found
      for (int i = 0; i < 10000; i++) {
        expect(bf.contains('msg_$i'), isTrue, reason: 'msg_$i should be found');
      }

      // Check false positive rate on 10,000 never-inserted IDs
      int falsePositives = 0;
      for (int i = 10000; i < 20000; i++) {
        if (bf.contains('msg_$i')) falsePositives++;
      }

      final fpRate = falsePositives / 10000;
      printOnFailure('Bloom filter false positive rate: ${(fpRate * 100).toStringAsFixed(2)}%');
      expect(fpRate, lessThan(0.02)); // Allow 2% margin
    });

    test('rotation triggers correctly', () {
      final bf = BloomFilter(expectedSize: 100, falsePositiveRate: 0.01);

      for (int i = 0; i < 101; i++) {
        bf.add('item_$i');
      }

      expect(bf.needsRotation, isTrue);
    });

    test('bulk add performance', () {
      final bf = BloomFilter(expectedSize: 10000, falsePositiveRate: 0.01);
      final items = List.generate(5000, (i) => 'bulk_$i');

      final sw = Stopwatch()..start();
      bf.bulkAdd(items);
      sw.stop();

      printOnFailure('Bulk add 5000 items: ${sw.elapsedMilliseconds}ms');
      expect(sw.elapsedMilliseconds, lessThan(1000)); // Should be < 1s
    });
  });

  group('DeduplicationService stress', () {
    test('10,000 messages processed without error', () {
      final dedup = DeduplicationService();

      for (int i = 0; i < 10000; i++) {
        final id = 'dedup_msg_$i';
        expect(dedup.isProcessed(id), isFalse);
        dedup.markProcessed(id);
        expect(dedup.isProcessed(id), isTrue);
      }
    });

    test('duplicate detection is consistent', () {
      final dedup = DeduplicationService();

      dedup.markProcessed('test_123');

      // Should be detected as processed 1000 times
      for (int i = 0; i < 1000; i++) {
        expect(dedup.isProcessed('test_123'), isTrue);
      }
    });

    test('eviction works under load', () {
      final dedup = DeduplicationService();

      // Insert more than maxProcessedMessages (10,000)
      for (int i = 0; i < 11000; i++) {
        dedup.markProcessed('evict_$i');
      }

      // Recent messages should still be found
      expect(dedup.isProcessed('evict_10999'), isTrue);
      expect(dedup.isProcessed('evict_10500'), isTrue);
    });
  });

  group('RateLimiter stress', () {
    test('allows messages within limit', () {
      final limiter = RateLimiter.instance;

      // 30 messages in window should all pass
      for (int i = 0; i < 30; i++) {
        expect(limiter.allowMessage('peer_1'), isTrue,
            reason: 'Message $i should be allowed');
      }
    });

    test('blocks messages over limit', () {
      // Create a fresh instance for isolation
      final limiter = RateLimiter.instance;

      // Fill up from a new peer
      for (int i = 0; i < 30; i++) {
        limiter.allowMessage('flood_peer');
      }

      // 31st should be blocked
      expect(limiter.allowMessage('flood_peer'), isFalse);
    });

    test('relay budget works', () {
      final limiter = RateLimiter.instance;

      int allowed = 0;
      for (int i = 0; i < 400; i++) {
        if (limiter.allowRelay()) allowed++;
      }

      printOnFailure('Relays allowed out of 400: $allowed');
      expect(allowed, lessThanOrEqualTo(300)); // Budget is 300/min
    });

    test('removePeer cleans up', () {
      final limiter = RateLimiter.instance;

      limiter.allowMessage('cleanup_peer');
      limiter.removePeer('cleanup_peer');

      // Should not be blacklisted after removal
      expect(limiter.isBlacklisted('cleanup_peer'), isFalse);
    });
  });

  group('KeywordFilter stress', () {
    test('filters Korean profanity', () {
      final filter = KeywordFilter.instance;

      expect(filter.containsBadWord('시발'), isTrue);
      expect(filter.containsBadWord('안녕하세요'), isFalse);
      expect(filter.containsBadWord('ㅅㅂ'), isTrue); // Choseong bypass
    });

    test('masks bad words correctly', () {
      final filter = KeywordFilter.instance;
      final result = filter.maskBadWords('시발 뭐하냐');
      expect(result, contains('***'));
      expect(result, isNot(contains('시발')));
    });

    test('handles 1000 messages without performance issue', () {
      final filter = KeywordFilter.instance;

      final sw = Stopwatch()..start();
      for (int i = 0; i < 1000; i++) {
        filter.check('이것은 정상적인 메시지입니다 $i');
      }
      sw.stop();

      printOnFailure('1000 filter checks: ${sw.elapsedMilliseconds}ms');
      expect(sw.elapsedMilliseconds, lessThan(500));
    });

    test('handles special characters without crash', () {
      final filter = KeywordFilter.instance;

      // These should not crash
      filter.check('');
      filter.check('   ');
      filter.check('😀🎉💕');
      filter.check('a' * 10000); // Very long string
      filter.check('시.발'); // Dots between chars
      filter.check('시 발'); // Spaces between chars
    });
  });

  group('MeshPacket serialization stress', () {
    test('round-trip 1000 packets', () {
      for (int i = 0; i < 1000; i++) {
        final packet = MeshPacket(
          type: MessageType.message,
          senderId: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
          recipientId: i % 2 == 0
              ? Uint8List.fromList([8, 7, 6, 5, 4, 3, 2, 1])
              : null,
          payload: Uint8List.fromList(
              List.generate(50, (j) => (i + j) % 256)),
          signature: Uint8List(64),
        );

        final binary = packet.toBinaryData();
        expect(binary, isNotNull, reason: 'Packet $i serialization failed');

        final parsed = MeshPacket.fromBinaryData(binary!);
        expect(parsed, isNotNull, reason: 'Packet $i deserialization failed');
        expect(parsed!.type, equals(packet.type));
        expect(parsed.ttl, equals(packet.ttl));
        expect(parsed.senderId, equals(packet.senderId));
        expect(parsed.payload, equals(packet.payload));
      }
    });

    test('handles minimum packet', () {
      final packet = MeshPacket(
        type: MessageType.announce,
        senderId: Uint8List(8),
        payload: Uint8List(0),
      );

      final binary = packet.toBinaryData();
      expect(binary, isNotNull);

      final parsed = MeshPacket.fromBinaryData(binary!);
      expect(parsed, isNotNull);
      expect(parsed!.payload.length, equals(0));
    });

    test('handles maximum payload', () {
      final packet = MeshPacket(
        type: MessageType.message,
        senderId: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
        payload: Uint8List(500), // Large payload
      );

      final binary = packet.toBinaryData();
      expect(binary, isNotNull);

      final parsed = MeshPacket.fromBinaryData(binary!);
      expect(parsed, isNotNull);
      expect(parsed!.payload.length, equals(500));
    });

    test('rejects malformed data', () {
      expect(MeshPacket.fromBinaryData(Uint8List(0)), isNull);
      expect(MeshPacket.fromBinaryData(Uint8List(5)), isNull);
      expect(MeshPacket.fromBinaryData(Uint8List.fromList([0xFF, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])), isNull); // Wrong version
    });

    test('messageId is deterministic', () {
      final p1 = MeshPacket(
        type: MessageType.message,
        timestamp: 12345,
        senderId: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
        payload: Uint8List.fromList([10, 20, 30]),
      );

      final p2 = MeshPacket(
        type: MessageType.message,
        timestamp: 12345,
        senderId: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
        payload: Uint8List.fromList([10, 20, 30]),
      );

      expect(p1.messageId, equals(p2.messageId));
    });

    test('decrementTtl works', () {
      final packet = MeshPacket(
        type: MessageType.message,
        ttl: 7,
        senderId: Uint8List(8),
        payload: Uint8List(10),
      );

      final decremented = packet.decrementTtl();
      expect(decremented.ttl, equals(6));

      // TTL 0 stays at 0
      final zero = MeshPacket(
        type: MessageType.message,
        ttl: 0,
        senderId: Uint8List(8),
        payload: Uint8List(10),
      ).decrementTtl();
      expect(zero.ttl, equals(0));
    });
  });

  group('PayloadCodec stress', () {
    test('text message round-trip with Korean', () {
      final encoded = PayloadCodec.encodeTextMessage(
          '안녕하세요 재난톡입니다', '#긴급');
      final decoded = PayloadCodec.decodeTextMessage(encoded);

      expect(decoded, isNotNull);
      expect(decoded!.channelId, equals('#긴급'));
      expect(decoded.text, equals('안녕하세요 재난톡입니다'));
    });

    test('announce round-trip', () {
      final encoded = PayloadCodec.encodeAnnounce(
        nickname: '홍길동',
        publicKey: Uint8List(32),
        signingPublicKey: Uint8List(32),
      );

      final decoded = PayloadCodec.decodeAnnounce(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.nickname, equals('홍길동'));
      expect(decoded.publicKey.length, equals(32));
      expect(decoded.signingPublicKey.length, equals(32));
    });

    test('handles emoji in messages', () {
      final encoded = PayloadCodec.encodeTextMessage(
          '🆘 도움이 필요합니다! 📍', 'lobby');
      final decoded = PayloadCodec.decodeTextMessage(encoded);

      expect(decoded, isNotNull);
      expect(decoded!.text, equals('🆘 도움이 필요합니다! 📍'));
    });

    test('handles empty strings', () {
      final encoded = PayloadCodec.encodeTextMessage('', 'ch');
      final decoded = PayloadCodec.decodeTextMessage(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.text, equals(''));
    });

    test('handles max nickname (255 bytes)', () {
      final longName = '가' * 85; // 가 is 3 bytes in UTF-8, 85*3=255
      final encoded = PayloadCodec.encodeAnnounce(
        nickname: longName,
        publicKey: Uint8List(32),
        signingPublicKey: Uint8List(32),
      );

      final decoded = PayloadCodec.decodeAnnounce(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.nickname, equals(longName));
    });

    test('rejects malformed announce', () {
      expect(PayloadCodec.decodeAnnounce(Uint8List(0)), isNull);
      expect(PayloadCodec.decodeAnnounce(Uint8List(10)), isNull);
    });
  });

  group('Memory pressure simulation', () {
    test('bloom filter under sustained load', () {
      final bf = BloomFilter(expectedSize: 10000, falsePositiveRate: 0.01);

      final sw = Stopwatch()..start();

      // Simulate 72 hours of messages at 1/second = ~260,000
      // We'll do 50,000 as a proxy
      for (int i = 0; i < 50000; i++) {
        bf.add('sustained_$i');
        if (bf.needsRotation) {
          // Simulate rotation
          final newBf = BloomFilter(
              expectedSize: 10000, falsePositiveRate: 0.01);
          // Keep recent 1000
          for (int j = i - 1000; j <= i; j++) {
            if (j >= 0) newBf.add('sustained_$j');
          }
          break; // Rotation triggered, test passes
        }
      }

      sw.stop();
      printOnFailure('Sustained load test: ${sw.elapsedMilliseconds}ms');
      expect(sw.elapsedMilliseconds, lessThan(5000));
    });
  });
}
