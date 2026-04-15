/// 피어별 메시지 수신 속도 제한
///
/// 재난 상황에서 악의적 기기의 메시지 폭탄으로부터 배터리를 보호합니다.
/// TTL=7 릴레이 증폭 공격을 방지합니다.
class RateLimiter {
  static RateLimiter? _instance;
  static RateLimiter get instance => _instance ??= RateLimiter._();

  RateLimiter._();

  /// 피어별 수신 기록: peerId → 타임스탬프 목록
  final Map<String, List<DateTime>> _peerHistory = {};

  /// 글로벌 릴레이 카운터
  final List<DateTime> _relayHistory = [];

  /// 임시 블랙리스트 (과도한 전송 피어)
  final Map<String, DateTime> _blacklist = {};

  // -- 설정 --

  /// 피어당 최대 메시지 수 (윈도우 내)
  /// 피어당 최대 메시지 수 — 긴급 상황 버스트를 허용하되 폭탄 공격 차단
  static const int maxMessagesPerPeer = 30;

  /// 속도 제한 윈도우 (초)
  static const int windowSeconds = 10;

  /// 글로벌 릴레이 예산 (분당)
  static const int maxRelaysPerMinute = 300;

  /// 블랙리스트 지속 시간 (초) — 짧게 유지하여 SOS 차단 최소화
  static const int blacklistDurationSeconds = 15;

  /// 피어로부터의 메시지 수신을 허용하는지 확인
  bool allowMessage(String peerId) {
    _cleanupBlacklist();

    // 블랙리스트 확인
    if (_blacklist.containsKey(peerId)) return false;

    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(seconds: windowSeconds));

    // 피어 기록 정리
    final history = _peerHistory[peerId] ??= [];
    history.removeWhere((t) => t.isBefore(cutoff));

    if (history.length >= maxMessagesPerPeer) {
      // 속도 초과 — 임시 블랙리스트
      _blacklist[peerId] = now;
      _peerHistory.remove(peerId);
      return false;
    }

    history.add(now);
    return true;
  }

  /// 릴레이를 허용하는지 확인 (글로벌 예산)
  bool allowRelay() {
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(minutes: 1));

    _relayHistory.removeWhere((t) => t.isBefore(cutoff));

    if (_relayHistory.length >= maxRelaysPerMinute) return false;

    _relayHistory.add(now);
    return true;
  }

  /// 특정 피어가 블랙리스트에 있는지 확인
  bool isBlacklisted(String peerId) {
    _cleanupBlacklist();
    return _blacklist.containsKey(peerId);
  }

  void _cleanupBlacklist() {
    final now = DateTime.now();
    _blacklist.removeWhere((_, expiry) =>
        now.difference(expiry).inSeconds > blacklistDurationSeconds);
  }

  /// 연결 해제된 피어의 히스토리 정리 (메모리 누수 방지)
  void removePeer(String peerId) {
    _peerHistory.remove(peerId);
    _blacklist.remove(peerId);
  }

  /// 통계 조회 (디버그/모니터링용)
  ({int activePeers, int relaysThisMinute, int blacklisted}) get stats {
    _cleanupBlacklist();
    return (
      activePeers: _peerHistory.length,
      relaysThisMinute: _relayHistory.length,
      blacklisted: _blacklist.length,
    );
  }
}
