import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as hash_lib;
import 'dart:convert';

import 'noise_handshake.dart';

/// 암호화 서비스
///
/// 두 가지 암호화 모드:
/// - **피어 간**: Noise Protocol XX 핸드셰이크 → ChaChaPoly 트랜스포트
/// - **채널**: PBKDF2-HMAC-SHA256 비밀번호 파생 → AES-256-GCM
class EncryptionService {
  static EncryptionService? _instance;
  static EncryptionService get instance =>
      _instance ??= EncryptionService._();

  EncryptionService._();

  final Map<String, _SessionState> _sessions = {};
  final Map<String, SecretKey> _channelKeys = {};
  // Fix 3: store peer public keys for post-handshake verification
  final Map<String, Uint8List> _peerPublicKeys = {};
  // Fix 5: mutex set to prevent concurrent processKeyExchange for same peer
  final Set<String> _handshakeInProgress = {};

  static const _handshakeTimeout = Duration(seconds: 30);

  /// 피어 공개키 등록
  void registerPeer(String peerId, Uint8List publicKey) {
    _sessions.putIfAbsent(peerId, () => _SessionState());
    // Fix 3: persist the expected public key for post-handshake verification
    _peerPublicKeys[peerId] = publicKey;
  }

  /// 핸드셰이크 완료 여부
  bool isHandshakeComplete(String peerId) {
    return _sessions[peerId]?.isHandshakeComplete ?? false;
  }

  // -- Noise XX 핸드셰이크 --

  /// 핸드셰이크 시작 (Message 1 → e). 비동기.
  Future<Uint8List?> initiateHandshake(String peerId) async {
    // Fix 4: skip if a handshake is already in progress and not yet timed out
    final existing = _sessions[peerId];
    if (existing?.handshakeState != null && existing?.handshakeStartTime != null) {
      final elapsed = DateTime.now().difference(existing!.handshakeStartTime!);
      if (elapsed < const Duration(seconds: 15)) return null;
    }

    final handshake = NoiseHandshakeState(role: NoiseRole.initiator);
    await handshake.initialize();
    _sessions[peerId] ??= _SessionState();
    _sessions[peerId]!.handshakeState = handshake;
    _sessions[peerId]!.handshakeStartTime = DateTime.now();
    return handshake.writeMessage();
  }

  /// 수신된 핸드셰이크 메시지 처리. 응답 데이터 반환 (완료 시 null).
  Future<Uint8List?> processKeyExchange(
      Uint8List data, String fromPeerId) async {
    // Fix 5: mutex — reject concurrent calls for the same peer
    if (_handshakeInProgress.contains(fromPeerId)) return null;
    _handshakeInProgress.add(fromPeerId);

    try {
      var session = _sessions[fromPeerId];

      // 새 세션, registerPeer()가 빈 세션을 만든 경우, 또는
      // 기존 완료 세션의 재핸드셰이크 (상대 기기 재시작 시) → 응답자로 초기화
      if (session == null || session.handshakeState == null) {
        final handshake = NoiseHandshakeState(role: NoiseRole.responder);
        await handshake.initialize();
        session ??= _SessionState();
        session.handshakeState = handshake;
        session.handshakeStartTime = DateTime.now();
        _sessions[fromPeerId] = session;

        await handshake.readMessage(data);
        return handshake.writeMessage();
      }

      final handshake = session.handshakeState;
      if (handshake == null) return null;

      await handshake.readMessage(data);

      if (!handshake.isComplete) {
        session.lastActivity = DateTime.now();
        final response = await handshake.writeMessage();

        // 이니시에이터: msg3 작성 후 핸드셰이크가 완료될 수 있음
        if (handshake.isComplete) {
          final expectedKey = _peerPublicKeys[fromPeerId];
          final remoteKey = handshake.remoteStaticPublicKey;
          if (expectedKey != null && remoteKey != null) {
            final remoteKeyBytes = Uint8List.fromList(remoteKey.bytes);
            if (_constantTimeEqual(remoteKeyBytes, expectedKey)) {
              final transport = await handshake.createTransportState();
              session.transportState = transport;
              session.isHandshakeComplete = true;
              session.handshakeState = null;
              session.handshakeStartTime = null;
            }
          }
        }

        return response;
      } else {
        // Fix 3: verify remote static public key matches registered peer key
        final expectedKey = _peerPublicKeys[fromPeerId];
        final remoteKey = handshake.remoteStaticPublicKey;
        // Default-deny: reject if peer not pre-registered or key missing
        if (expectedKey == null || remoteKey == null) {
          session.handshakeState = null;
          session.handshakeStartTime = null;
          if (!session.isHandshakeComplete) {
            _sessions.remove(fromPeerId);
          }
          return null;
        }
        final remoteKeyBytes = Uint8List.fromList(remoteKey.bytes);
        if (remoteKeyBytes.length != expectedKey.length ||
            !_constantTimeEqual(remoteKeyBytes, expectedKey)) {
          // Key mismatch — tear down the session to prevent MITM
          session.handshakeState = null;
          session.handshakeStartTime = null;
          if (!session.isHandshakeComplete) {
            _sessions.remove(fromPeerId);
          }
          return null;
        }

        final transport = await handshake.createTransportState();
        session.transportState = transport;
        session.isHandshakeComplete = true;
        session.handshakeState = null;
        session.handshakeStartTime = null;
        session.lastActivity = DateTime.now();
        return null;
      }
    } finally {
      // Fix 5: always release the mutex
      _handshakeInProgress.remove(fromPeerId);
    }
  }

  /// Constant-time byte comparison to prevent timing attacks
  bool _constantTimeEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    int result = 0;
    for (int i = 0; i < a.length; i++) {
      result |= a[i] ^ b[i];
    }
    return result == 0;
  }

  // -- 피어 메시지 암호화/복호화 --

  /// 피어 대상 암호화
  Future<Uint8List?> encrypt(Uint8List data, String forPeerId) async {
    final session = _sessions[forPeerId];
    if (session == null || !session.isHandshakeComplete) return null;
    return session.transportState?.encrypt(data);
  }

  /// 피어로부터 복호화
  Future<Uint8List?> decrypt(Uint8List data, String fromPeerId) async {
    final session = _sessions[fromPeerId];
    if (session == null || !session.isHandshakeComplete) return null;
    _sessions[fromPeerId]?.lastActivity = DateTime.now();
    return session.transportState?.decrypt(data);
  }

  // -- 채널 암호화 (비밀번호 기반) --

  /// 채널 키 파생 (PBKDF2-HMAC-SHA256, 100k iterations)
  Future<bool> deriveChannelKey(String password, String channelId) async {
    if (password.isEmpty) return false;

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 100000,
      bits: 256,
    );

    final saltHash = hash_lib.sha256.convert(utf8.encode(channelId));
    final derived = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: saltHash.bytes,
    );

    _channelKeys[channelId] = derived;
    return true;
  }

  /// 채널 암호화 (AES-256-GCM)
  Future<Uint8List?> encryptForChannel(
      Uint8List data, String channelId) async {
    final key = _channelKeys[channelId];
    if (key == null) return null;

    final algo = AesGcm.with256bits();
    try {
      final box = await algo.encrypt(data, secretKey: key);
      return Uint8List.fromList(
          [...box.nonce, ...box.cipherText, ...box.mac.bytes]);
    } catch (_) {
      return null;
    }
  }

  /// 채널 복호화
  Future<Uint8List?> decryptFromChannel(
      Uint8List data, String channelId) async {
    final key = _channelKeys[channelId];
    if (key == null) return null;
    if (data.length < 12 + 16) return null;

    final algo = AesGcm.with256bits();
    try {
      final nonce = data.sublist(0, 12);
      final ct = data.sublist(12, data.length - 16);
      final mac = data.sublist(data.length - 16);
      final box = SecretBox(ct, nonce: nonce, mac: Mac(mac));
      final plaintext = await algo.decrypt(box, secretKey: key);
      return Uint8List.fromList(plaintext);
    } catch (_) {
      return null;
    }
  }

  /// 모든 알려진 채널 키로 복호화 시도
  Future<({Uint8List plaintext, String channelId})?> decryptFromAnyChannel(
      Uint8List data) async {
    for (final entry in _channelKeys.entries) {
      final result = await decryptFromChannel(data, entry.key);
      if (result != null) {
        return (plaintext: result, channelId: entry.key);
      }
    }
    return null;
  }

  // -- 세션 관리 --

  /// 세션 제거
  void removeSession(String peerId) {
    _sessions.remove(peerId);
  }

  /// 채널 키 제거 (채널 나가기 시 호출)
  void removeChannelKey(String channelId) {
    _channelKeys.remove(channelId);
  }

  /// 오래된 핸드셰이크 정리
  void cleanupStaleHandshakes() {
    final now = DateTime.now();
    final stalePeers = <String>[];

    for (final entry in _sessions.entries) {
      final session = entry.value;
      if (session.handshakeState != null &&
          session.handshakeStartTime != null &&
          now.difference(session.handshakeStartTime!) > _handshakeTimeout) {
        stalePeers.add(entry.key);
      }
    }

    for (final peerId in stalePeers) {
      final session = _sessions[peerId]!;
      // Fix 6: only clear the stale handshake state, not the entire session.
      // If the session already has a completed transport, preserve it.
      session.handshakeState = null;
      session.handshakeStartTime = null;
      if (!session.isHandshakeComplete) {
        // No completed transport to preserve — remove the dead session entirely
        _sessions.remove(peerId);
      }
    }
  }
}

class _SessionState {
  NoiseHandshakeState? handshakeState;
  NoiseTransportState? transportState;
  bool isHandshakeComplete = false;
  DateTime lastActivity = DateTime.now();
  DateTime? handshakeStartTime;
}
