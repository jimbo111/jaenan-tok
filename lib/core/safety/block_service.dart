import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// 피어 차단 서비스
///
/// 차단된 피어의 메시지를 수신 레이어에서 드롭합니다.
/// 차단 목록(ID + 닉네임)은 SharedPreferences에 영구 저장됩니다.
class BlockService {
  static BlockService? _instance;
  static BlockService get instance => _instance ??= BlockService._();

  BlockService._();

  static const _storageKey = 'blocked_peers_v2';

  /// peerId → nickname
  final Map<String, String> _blockedPeers = {};

  Set<String> get blockedPeers => _blockedPeers.keys.toSet();
  Map<String, String> get blockedPeersWithNames =>
      Map.unmodifiable(_blockedPeers);

  /// 초기화 — 저장된 차단 목록 로드
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();

    // v2 형식 (JSON map)
    final jsonStr = prefs.getString(_storageKey);
    if (jsonStr != null) {
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      _blockedPeers.addAll(map.cast<String, String>());
      return;
    }

    // v1 마이그레이션 (StringList → Map)
    final oldList = prefs.getStringList('blocked_peers') ?? [];
    for (final id in oldList) {
      _blockedPeers[id] = id.substring(0, id.length.clamp(0, 8));
    }
    if (oldList.isNotEmpty) {
      await _save();
      await prefs.remove('blocked_peers');
    }
  }

  /// Forgets the in-memory list. Call after the stored list was wiped.
  void reset() => _blockedPeers.clear();

  /// 피어 차단 여부 확인
  bool isBlocked(String peerId) => _blockedPeers.containsKey(peerId);

  /// 피어 차단 (닉네임 포함)
  Future<void> blockPeer(String peerId, {String? nickname}) async {
    _blockedPeers[peerId] = nickname ?? peerId.substring(0, peerId.length.clamp(0, 8));
    await _save();
  }

  /// 피어 차단 해제
  Future<void> unblockPeer(String peerId) async {
    _blockedPeers.remove(peerId);
    await _save();
  }

  /// 차단 토글
  Future<void> toggleBlock(String peerId, {String? nickname}) async {
    if (_blockedPeers.containsKey(peerId)) {
      await unblockPeer(peerId);
    } else {
      await blockPeer(peerId, nickname: nickname);
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_blockedPeers));
  }
}
