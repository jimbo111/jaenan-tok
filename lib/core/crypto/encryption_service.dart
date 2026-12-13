import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as hash_lib;
import 'dart:convert';

import 'identity_service.dart';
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

  // Per-peer serialization of handshake work. Messages for the same peer are
  // processed one at a time instead of being dropped while another is in
  // flight; the queue depth is capped so a flood cannot pile up work.
  final Map<String, Future<void>> _peerQueues = {};
  final Map<String, int> _peerQueueDepth = {};
  static const _maxQueuedHandshakeOps = 4;

  static const _handshakeTimeout = Duration(seconds: 30);
  static const _message1Length = 32;

  /// 피어 공개키 등록
  ///
  /// The first static key registered for a peer ID is pinned until
  /// [removeSession]. Returns false (and changes nothing) if [publicKey] is
  /// malformed or differs from the pinned key: announces are self-signed, so
  /// accepting a new key here would let anyone claiming the peer ID complete
  /// a handshake as that peer.
  bool registerPeer(String peerId, Uint8List publicKey) {
    if (publicKey.length != 32) return false;
    final pinned = _peerPublicKeys[peerId];
    if (pinned != null) return _constantTimeEqual(pinned, publicKey);
    _sessions.putIfAbsent(peerId, () => _SessionState());
    _peerPublicKeys[peerId] = Uint8List.fromList(publicKey);
    return true;
  }

  /// 핸드셰이크 완료 여부
  bool isHandshakeComplete(String peerId) {
    return _sessions[peerId]?.isHandshakeComplete ?? false;
  }

  // -- Noise XX 핸드셰이크 --

  /// 핸드셰이크 시작 (Message 1 → e). 비동기.
  Future<Uint8List?> initiateHandshake(String peerId) {
    return _serialized(peerId, () async {
      // Fix 4: skip if a handshake is already in progress and not yet timed out
      final existing = _sessions[peerId];
      if (existing?.handshakeState != null &&
          existing?.handshakeStartTime != null) {
        final elapsed =
            DateTime.now().difference(existing!.handshakeStartTime!);
        if (elapsed < const Duration(seconds: 15)) return null;
      }

      try {
        final handshake = NoiseHandshakeState(role: NoiseRole.initiator);
        await handshake.initialize();
        final message1 = await handshake.writeMessage();
        final session = _sessions.putIfAbsent(peerId, () => _SessionState());
        session.handshakeState = handshake;
        session.handshakeStartTime = DateTime.now();
        return message1;
      } catch (_) {
        return null;
      }
    });
  }

  /// 수신된 핸드셰이크 메시지 처리. 응답 데이터 반환 (완료 시 null).
  ///
  /// Returns null when there is nothing to send: the handshake completed, the
  /// message was rejected, or it was ignored. A rejected message never
  /// disturbs an in-progress handshake or an established transport.
  Future<Uint8List?> processKeyExchange(Uint8List data, String fromPeerId) {
    return _serialized(fromPeerId, () async {
      try {
        return await _processKeyExchange(data, fromPeerId);
      } catch (_) {
        return null;
      }
    });
  }

  Future<Uint8List?> _processKeyExchange(Uint8List data, String peerId) async {
    final session = _sessions[peerId];
    final pending = session?.handshakeState;

    if (session != null && pending != null) {
      try {
        await pending.readMessage(data);
        return _advanceHandshake(peerId, session, pending);
      } on NoiseHandshakeException {
        // Not the message this handshake expects. It may be a fresh message 1
        // (the initiator retried, or both sides initiated at once). The
        // lower peer ID is the designated initiator, so an initiator only
        // yields to a remote initiator when its own ID is the higher one.
        if (pending.role == NoiseRole.initiator &&
            IdentityService.instance.myPeerId.compareTo(peerId) < 0) {
          return null;
        }
      }
    }

    // New session, empty session from registerPeer(), or re-handshake of a
    // completed session (peer restarted) → respond to message 1. The new
    // handshake is only installed once message 1 has been read successfully.
    //
    // Message 1 never carries a payload in this protocol, so it is exactly
    // one ephemeral key. Without this check a stray message 2 (which also
    // starts with 32 key bytes) would be answered as a message 1, and two
    // peers could keep answering each other's responses.
    if (data.length != _message1Length) return null;
    final handshake = NoiseHandshakeState(role: NoiseRole.responder);
    await handshake.initialize();
    await handshake.readMessage(data);
    final message2 = await handshake.writeMessage();
    final target = _sessions.putIfAbsent(peerId, () => _SessionState());
    target.handshakeState = handshake;
    target.handshakeStartTime = DateTime.now();
    target.lastActivity = DateTime.now();
    return message2;
  }

  /// Called after [handshake] successfully read message 2 (initiator) or
  /// message 3 (responder). The remote static key is known at this point and
  /// must match the registered key before anything else is sent or trusted.
  Future<Uint8List?> _advanceHandshake(
      String peerId, _SessionState session, NoiseHandshakeState handshake) async {
    // Fix 3 / default-deny: reject unregistered peers and key mismatches
    if (!_matchesRegisteredKey(peerId, handshake.remoteStaticPublicKey)) {
      _abandonHandshake(peerId, session);
      return null;
    }

    Uint8List? message3;
    if (handshake.role == NoiseRole.initiator) {
      message3 = await handshake.writeMessage();
    }

    session.transportState = await handshake.createTransportState();
    session.isHandshakeComplete = true;
    session.handshakeState = null;
    session.handshakeStartTime = null;
    session.lastActivity = DateTime.now();
    return message3;
  }

  bool _matchesRegisteredKey(String peerId, SimplePublicKey? remoteKey) {
    final expectedKey = _peerPublicKeys[peerId];
    if (expectedKey == null || remoteKey == null) return false;
    return _constantTimeEqual(Uint8List.fromList(remoteKey.bytes), expectedKey);
  }

  /// Drop the in-progress handshake; keep an established transport if any.
  void _abandonHandshake(String peerId, _SessionState session) {
    session.handshakeState = null;
    session.handshakeStartTime = null;
    if (!session.isHandshakeComplete && identical(_sessions[peerId], session)) {
      _sessions.remove(peerId);
    }
  }

  /// Runs [body] after all previously queued handshake work for [peerId].
  /// Returns null without running [body] if the per-peer queue is full.
  Future<T?> _serialized<T>(String peerId, Future<T?> Function() body) {
    final depth = _peerQueueDepth[peerId] ?? 0;
    if (depth >= _maxQueuedHandshakeOps) return Future.value(null);
    _peerQueueDepth[peerId] = depth + 1;

    final previous = _peerQueues[peerId] ?? Future<void>.value();
    final done = Completer<void>();
    _peerQueues[peerId] = done.future;

    return previous.then((_) => body()).whenComplete(() {
      done.complete();
      final remaining = (_peerQueueDepth[peerId] ?? 1) - 1;
      if (remaining <= 0) {
        _peerQueueDepth.remove(peerId);
        _peerQueues.remove(peerId);
      } else {
        _peerQueueDepth[peerId] = remaining;
      }
    });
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

    final saltHash = hash_lib.sha256.convert(utf8.encode(channelId));
    final passwordBytes = utf8.encode(password);
    final salt = saltHash.bytes;

    // 100k PBKDF2 rounds in pure Dart take hundreds of ms; run them off the
    // UI isolate so joining a protected channel does not freeze the app.
    final keyBytes = await Isolate.run(() async {
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 100000,
        bits: 256,
      );
      final derived = await pbkdf2.deriveKey(
        secretKey: SecretKey(passwordBytes),
        nonce: salt,
      );
      return derived.extractBytes();
    });

    _channelKeys[channelId] = SecretKey(keyBytes);
    return true;
  }

  /// Whether a key is held for [channelId], i.e. the channel was joined
  /// with a password.
  bool hasChannelKey(String channelId) => _channelKeys.containsKey(channelId);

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
    // Snapshot: keys may be added or removed while a decrypt is awaited.
    for (final entry in _channelKeys.entries.toList()) {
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
    _peerPublicKeys.remove(peerId);
  }

  /// Forgets every Noise session and pinned peer key ("delete all data").
  /// Peers still in range are pinned again by their next announce and a new
  /// handshake follows.
  void clearSessions() {
    _sessions.clear();
    _peerPublicKeys.clear();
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
