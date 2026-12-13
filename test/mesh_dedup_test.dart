import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/mesh/deduplication.dart';

void main() {
  group('DeduplicationService', () {
    test('ids still held after many inserts are reported as processed', () {
      // Regression: the bloom filter used to be rebuilt with only the 1000
      // newest ids once it saw more than bloomFilterExpectedSize inserts,
      // while the exact map still held ~9000 ids. Those ids then looked new
      // again and were re-delivered and re-relayed.
      final dedup = DeduplicationService();
      const total = MeshConstants.bloomFilterExpectedSize + 1;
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
