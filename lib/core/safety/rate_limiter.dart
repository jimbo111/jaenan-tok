import 'package:flutter/foundation.dart';

/// 피어별 메시지 수신 속도 제한
///
/// 재난 상황에서 악의적 기기의 메시지 폭탄으로부터 배터리를 보호합니다.
/// TTL=7 릴레이 증폭 공격을 방지합니다.
///
/// Times come from a monotonic clock, so wall-clock changes (manual time
/// edits, network time sync) cannot extend a window or a blacklist.
class RateLimiter {
  static RateLimiter? _instance;
  static RateLimiter get instance =>
      _instance ??= RateLimiter._(_monotonicMicros);

  RateLimiter._(this._nowMicros);

  /// Limiter driven by [nowMicros], a monotonic clock in microseconds.
  @visibleForTesting
  RateLimiter.withClock(int Function() nowMicros) : _nowMicros = nowMicros;

  static final Stopwatch _clock = Stopwatch()..start();
  static int _monotonicMicros() => _clock.elapsedMicroseconds;

  final int Function() _nowMicros;

  /// 피어별 수신 기록: peerId → 타임스탬프 목록 (oldest first)
  final Map<String, List<int>> _peerHistory = {};

  /// 글로벌 릴레이 카운터
  final List<int> _relayHistory = [];

  /// Global signature-check counter
  final List<int> _verifyHistory = [];

  /// 임시 블랙리스트 (과도한 전송 피어): peerId → blacklisted at
  final Map<String, int> _blacklist = {};

  /// Last time idle peer histories were pruned.
  int _lastPruneMicros = 0;

  // -- 설정 --

  /// 피어당 최대 메시지 수 (윈도우 내)
  /// 피어당 최대 메시지 수 — 긴급 상황 버스트를 허용하되 폭탄 공격 차단
  static const int maxMessagesPerPeer = 30;

  /// 속도 제한 윈도우 (초)
  static const int windowSeconds = 10;

  /// 글로벌 릴레이 예산 (분당)
  static const int maxRelaysPerMinute = 300;

  /// Signature checks on unverified packets, all senders together, per
  /// window. Ten peers sending at their own limit fit inside it.
  static const int maxVerificationsPerWindow = 300;

  /// 블랙리스트 지속 시간 (초) — 짧게 유지하여 SOS 차단 최소화
  static const int blacklistDurationSeconds = 15;

  static const int _windowMicros = windowSeconds * 1000000;
  static const int _relayWindowMicros = 60 * 1000000;
  static const int _blacklistMicros = blacklistDurationSeconds * 1000000;

  /// Counts one message from [peerId] and returns whether it is within the
  /// per-peer limit; going over blacklists the peer.
  ///
  /// Call this only for packets whose signature has verified. The sender ID
  /// of an unverified packet is whatever the sender wrote, so counting those
  /// would let anyone blacklist a real peer by forging its ID.
  bool allowMessage(String peerId) {
    final now = _nowMicros();
    _cleanupBlacklist(now);
    _pruneIdlePeers(now);

    // 블랙리스트 확인
    if (_blacklist.containsKey(peerId)) return false;

    final cutoff = now - _windowMicros;

    // 피어 기록 정리
    final history = _peerHistory[peerId] ??= [];
    history.removeWhere((t) => t < cutoff);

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
    final now = _nowMicros();
    final cutoff = now - _relayWindowMicros;

    _relayHistory.removeWhere((t) => t < cutoff);

    if (_relayHistory.length >= maxRelaysPerMinute) return false;

    _relayHistory.add(now);
    return true;
  }

  /// Global budget for signature checks on packets not verified yet. Forged
  /// packets cannot be charged to a sender, so this is what bounds the CPU a
  /// flood of them can burn.
  bool allowVerification() {
    final now = _nowMicros();
    final cutoff = now - _windowMicros;

    _verifyHistory.removeWhere((t) => t < cutoff);

    if (_verifyHistory.length >= maxVerificationsPerWindow) return false;

    _verifyHistory.add(now);
    return true;
  }

  /// 특정 피어가 블랙리스트에 있는지 확인
  bool isBlacklisted(String peerId) {
    _cleanupBlacklist(_nowMicros());
    return _blacklist.containsKey(peerId);
  }

  void _cleanupBlacklist(int now) {
    _blacklist.removeWhere((_, since) => now - since > _blacklistMicros);
  }

  /// Drop histories with no message inside the window. Sender IDs come from
  /// the packet header, so without this every spoofed ID would stay in
  /// memory until the app restarts. Runs at most once per window.
  void _pruneIdlePeers(int now) {
    if (now - _lastPruneMicros < _windowMicros) return;
    _lastPruneMicros = now;
    final cutoff = now - _windowMicros;
    _peerHistory.removeWhere((_, h) => h.isEmpty || h.last < cutoff);
  }

  /// 연결 해제된 피어의 히스토리 정리 (메모리 누수 방지)
  void removePeer(String peerId) {
    _peerHistory.remove(peerId);
    _blacklist.remove(peerId);
  }

  /// 통계 조회 (디버그/모니터링용)
  ({int activePeers, int relaysThisMinute, int blacklisted}) get stats {
    final now = _nowMicros();
    _cleanupBlacklist(now);
    _pruneIdlePeers(now);
    return (
      activePeers: _peerHistory.length,
      relaysThisMinute: _relayHistory.length,
      blacklisted: _blacklist.length,
    );
  }
}
