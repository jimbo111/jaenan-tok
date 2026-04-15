import '../constants.dart';
import 'bloom_filter.dart';

/// 메시지 중복 방지 서비스
///
/// 블룸 필터 + 타임스탬프 기반으로 이미 처리된 메시지를 필터링합니다.
class DeduplicationService {
  final Map<String, DateTime> _processedMessages = {};
  BloomFilter _bloomFilter = BloomFilter(
    expectedSize: MeshConstants.bloomFilterExpectedSize,
    falsePositiveRate: MeshConstants.bloomFilterFalsePositiveRate,
  );

  /// 메시지가 이미 처리되었는지 확인
  bool isProcessed(String messageId) {
    // 블룸 필터가 "없음"이면 확실히 새 메시지
    if (!_bloomFilter.contains(messageId)) return false;
    // 블룸 필터 "있음"은 오탐 가능 — 확정 맵에서 확인
    final timestamp = _processedMessages[messageId];
    if (timestamp == null) return false; // 오탐 — 실제로 처리된 적 없음
    final age = DateTime.now().difference(timestamp).inSeconds;
    if (age > MeshConstants.messageExpirySeconds) {
      _processedMessages.remove(messageId);
      return false;
    }
    return true;
  }

  /// 메시지를 처리됨으로 표시
  void markProcessed(String messageId) {
    _processedMessages[messageId] = DateTime.now();
    _bloomFilter.add(messageId);
    if (_bloomFilter.needsRotation) _rotateBloomFilter();
    if (_processedMessages.length > MeshConstants.maxProcessedMessages) {
      _evictOldMessages();
    }
  }

  void _rotateBloomFilter() {
    final recentIds = _processedMessages.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final idsToKeep = recentIds.take(1000).map((e) => e.key);

    _bloomFilter = BloomFilter(
      expectedSize: MeshConstants.bloomFilterExpectedSize,
      falsePositiveRate: MeshConstants.bloomFilterFalsePositiveRate,
    );
    _bloomFilter.bulkAdd(idsToKeep);
  }

  void _evictOldMessages() {
    final sorted = _processedMessages.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final toRemove = sorted
        .take(_processedMessages.length - MeshConstants.maxProcessedMessages + 1000);
    for (final entry in toRemove) {
      _processedMessages.remove(entry.key);
    }
  }
}
