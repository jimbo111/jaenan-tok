import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// DM 동의 상태
enum DmConsentState { pending, accepted, declined }

/// DM 동의 항목
class DmConsentEntry {
  final String peerId;
  final String nickname;
  final DmConsentState state;

  const DmConsentEntry({
    required this.peerId,
    required this.nickname,
    required this.state,
  });

  Map<String, dynamic> toJson() => {
        'nickname': nickname,
        'state': state.name,
      };

  factory DmConsentEntry.fromJson(String peerId, Map<String, dynamic> json) {
    return DmConsentEntry(
      peerId: peerId,
      nickname: json['nickname'] as String? ?? '',
      state: DmConsentState.values.firstWhere(
        (s) => s.name == json['state'],
        orElse: () => DmConsentState.pending,
      ),
    );
  }
}

/// DM 동의 관리 서비스
///
/// 새로운 DM 피어를 등록하고 수락/거절 상태를 추적합니다.
/// SharedPreferences에 영구 저장됩니다.
class DmConsentService {
  static DmConsentService? _instance;
  static DmConsentService get instance => _instance ??= DmConsentService._();

  DmConsentService._();

  static const _storageKey = 'dm_consent_v1';

  final Map<String, DmConsentEntry> _consents = {};
  final _controller = StreamController<Map<String, DmConsentEntry>>.broadcast();

  /// 반응형 UI를 위한 스트림
  Stream<Map<String, DmConsentEntry>> get stream => _controller.stream;

  /// 현재 모든 DM 동의 항목
  Map<String, DmConsentEntry> get consents => Map.unmodifiable(_consents);

  /// 초기화 — 저장된 동의 목록 로드
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_storageKey);
    if (jsonStr != null) {
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      for (final entry in map.entries) {
        _consents[entry.key] = DmConsentEntry.fromJson(
          entry.key,
          entry.value as Map<String, dynamic>,
        );
      }
    }
    _controller.add(Map.unmodifiable(_consents));
  }

  /// 피어의 DM 동의 상태 조회
  DmConsentState getConsent(String peerId) =>
      _consents[peerId]?.state ?? DmConsentState.pending;

  /// DM 피어 등록 (이미 등록된 경우 닉네임만 업데이트)
  Future<void> registerPeer(String peerId, String nickname) async {
    if (_consents.containsKey(peerId)) {
      // 닉네임 업데이트 (상태 유지)
      final existing = _consents[peerId]!;
      if (existing.nickname != nickname) {
        _consents[peerId] = DmConsentEntry(
          peerId: peerId,
          nickname: nickname,
          state: existing.state,
        );
        await _save();
        _controller.add(Map.unmodifiable(_consents));
      }
      return;
    }
    _consents[peerId] = DmConsentEntry(
      peerId: peerId,
      nickname: nickname,
      state: DmConsentState.pending,
    );
    await _save();
    _controller.add(Map.unmodifiable(_consents));
  }

  /// DM 수락
  Future<void> accept(String peerId) async {
    final existing = _consents[peerId];
    _consents[peerId] = DmConsentEntry(
      peerId: peerId,
      nickname: existing?.nickname ?? '',
      state: DmConsentState.accepted,
    );
    await _save();
    _controller.add(Map.unmodifiable(_consents));
  }

  /// DM 거절
  Future<void> decline(String peerId) async {
    final existing = _consents[peerId];
    _consents[peerId] = DmConsentEntry(
      peerId: peerId,
      nickname: existing?.nickname ?? '',
      state: DmConsentState.declined,
    );
    await _save();
    _controller.add(Map.unmodifiable(_consents));
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final map = _consents.map((k, v) => MapEntry(k, v.toJson()));
    await prefs.setString(_storageKey, jsonEncode(map));
  }
}
