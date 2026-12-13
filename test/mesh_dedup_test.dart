import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/mesh/deduplication.dart';

void main() {
  group('DeduplicationService', () {
    test('ids still held after many inserts are reported as processed', () {
      // Regression: a bloom filter in front of the map used to be rebuilt
      // with only the 1000 newest ids once it saw more than 10000 inserts,
      // while the exact map still held ~9000 ids. Those ids then looked new
      // again and were re-delivered and re-relayed.
      final dedup = DeduplicationService();
      const total = 10001;
      for (var i = 0; i < total; i++) {
        dedup.markProcessed('id_$i');
      }
      // 5000 inserts ago: well inside the retained window.
      expect(dedup.isProcessed('id_${total - 5000}'), isTrue);
      expect(dedup.isProcessed('id_${total - 1}'), isTrue);
    });

    test('memory stays bounded and oldest ids are evicted first', () {
      final dedup = DeduplicationService();
      const total = MeshConstants.maxProcessedMessages * 2;
      for (var i = 0; i < total; i++) {
        dedup.markProcessed('id_$i');
      }
      expect(dedup.length, lessThanOrEqualTo(MeshConstants.maxProcessedMessages));
      expect(dedup.isProcessed('id_0'), isFalse);
      expect(dedup.isProcessed('id_${total - 1}'), isTrue);
    });

    test('the cap leaves room for two ids per packet', () {
      // Each packet marks a signed id and a message id.
      expect(MeshConstants.maxProcessedMessages, greaterThanOrEqualTo(30000));
    });

    test('at the cap, expired ids go first and unexpired ones are kept', () {
      var now = DateTime(2026);
      final dedup = DeduplicationService(now: () => now);
      for (var i = 0; i < 500; i++) {
        dedup.markProcessed('stale_$i');
      }
      now = now.add(
          const Duration(seconds: DeduplicationService.retentionSeconds + 1));
      const live = MeshConstants.maxProcessedMessages - 500;
      for (var i = 0; i < live; i++) {
        dedup.markProcessed('live_$i');
      }
      expect(dedup.length, MeshConstants.maxProcessedMessages);

      dedup.markProcessed('one_more');

      // Every expired id is gone and nothing still inside the replay window
      // was given up for it.
      expect(dedup.length, live + 1);
      expect(dedup.isProcessed('live_0'), isTrue);
      expect(dedup.isProcessed('one_more'), isTrue);
    });

    test('with nothing expired, only as many of the oldest go as needed', () {
      final dedup = DeduplicationService();
      for (var i = 0; i < MeshConstants.maxProcessedMessages + 1; i++) {
        dedup.markProcessed('id_$i');
      }
      expect(dedup.length, MeshConstants.maxProcessedMessages);
      expect(dedup.isProcessed('id_0'), isFalse);
      expect(dedup.isProcessed('id_1'), isTrue);
    });

    test('re-marking an id refreshes it so it is not evicted as old', () {
      final dedup = DeduplicationService();
      dedup.markProcessed('keep');
      for (var i = 0; i < MeshConstants.maxProcessedMessages - 10; i++) {
        dedup.markProcessed('filler_$i');
      }
      dedup.markProcessed('keep');
      for (var i = 0; i < 100; i++) {
        dedup.markProcessed('more_$i');
      }
      expect(dedup.isProcessed('keep'), isTrue);
    });

    test('an id is kept for the whole replay window, future tolerance included',
        () {
      var now = DateTime(2026);
      final dedup = DeduplicationService(now: () => now);
      dedup.markProcessed('m');

      // A packet stamped timestampFutureTolerance ahead is still inside the
      // replay window this long after it was first seen.
      now = now.add(const Duration(
          seconds: MeshConstants.messageExpirySeconds +
              MeshConstants.timestampFutureTolerance));
      expect(dedup.isProcessed('m'), isTrue);

      now = now.add(const Duration(seconds: 1));
      expect(dedup.isProcessed('m'), isFalse);
    });
  });
}
