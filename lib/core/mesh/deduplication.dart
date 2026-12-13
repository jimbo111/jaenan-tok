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
  DeduplicationService({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<String, DateTime> _processedMessages = {};

  /// How long an id is remembered. It must cover the whole time a packet is
  /// accepted by the replay window: one stamped timestampFutureTolerance
  /// ahead stays acceptable for messageExpirySeconds plus that tolerance,
  /// and forgetting its id earlier would let it be replayed in the gap.
  static const int retentionSeconds = MeshConstants.messageExpirySeconds +
      MeshConstants.timestampFutureTolerance;

  /// Number of ids currently held (tests and diagnostics).
  int get length => _processedMessages.length;

  /// 메시지가 이미 처리되었는지 확인
  bool isProcessed(String messageId) {
    final timestamp = _processedMessages[messageId];
    if (timestamp == null) return false;
    if (_now().difference(timestamp).inSeconds > retentionSeconds) {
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
    _processedMessages[messageId] = _now();
    if (_processedMessages.length > MeshConstants.maxProcessedMessages) {
      _evictOldMessages();
    }
  }

  /// Forget an id, so the packet is processed again if it is received
  /// again. Only for a packet that was given up on without a verdict (pushed
  /// out of the unverified hold); a packet that failed verification stays
  /// marked.
  void unmarkProcessed(String messageId) {
    _processedMessages.remove(messageId);
  }

  /// Over the cap: drop every expired id first, then, only if that was not
  /// enough, the oldest ones still inside the replay window. Insertion order
  /// is time order, so both are taken from the front. Giving up an unexpired
  /// id reopens a replay for that packet, so no more go than needed.
  void _evictOldMessages() {
    final now = _now();
    while (_processedMessages.isNotEmpty) {
      final oldest = _processedMessages.entries.first;
      final expired = now.difference(oldest.value).inSeconds > retentionSeconds;
      if (!expired &&
          _processedMessages.length <= MeshConstants.maxProcessedMessages) {
        break;
      }
      _processedMessages.remove(oldest.key);
    }
  }
}
