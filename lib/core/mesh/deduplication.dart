import '../constants.dart';

/// 메시지 중복 방지 서비스
///
/// Exact map of processed message ids kept in insertion order, which equals
/// processing-time order. Dart's default Map is a LinkedHashMap, so the
/// oldest entries are always at the front and can be evicted in O(k)
/// without sorting.
///
/// An earlier version put a bloom filter in front of this map. The map
/// is already O(1) and authoritative, so the filter only added SHA-256 work
/// per lookup, and its rotation dropped ids the map still held, which let
/// duplicates through. The map alone is both faster and correct.
class DeduplicationService {
  final Map<String, DateTime> _processedMessages = {};

  /// Number of ids currently held (tests and diagnostics).
  int get length => _processedMessages.length;

  /// 메시지가 이미 처리되었는지 확인
  bool isProcessed(String messageId) {
    final timestamp = _processedMessages[messageId];
    if (timestamp == null) return false;
    final age = DateTime.now().difference(timestamp).inSeconds;
    if (age > MeshConstants.messageExpirySeconds) {
      _processedMessages.remove(messageId);
      return false;
    }
    return true;
  }

  /// 메시지를 처리됨으로 표시
  void markProcessed(String messageId) {
    // Remove then re-insert so a refreshed id moves to the back and
    // insertion order keeps matching time order.
    _processedMessages.remove(messageId);
    _processedMessages[messageId] = DateTime.now();
    if (_processedMessages.length > MeshConstants.maxProcessedMessages) {
      _evictOldMessages();
    }
  }

  /// Forget an id. Call this when a packet fails verification (for example a
  /// bad signature) so a forged copy cannot block the genuine packet that
  /// shares its id.
  void unmarkProcessed(String messageId) {
    _processedMessages.remove(messageId);
  }

  /// Evict oldest first, freeing 1000 slots at a time.
  void _evictOldMessages() {
    final removeCount =
        _processedMessages.length - MeshConstants.maxProcessedMessages + 1000;
    final oldest = _processedMessages.keys.take(removeCount).toList();
    for (final key in oldest) {
      _processedMessages.remove(key);
    }
  }
}
