import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

import 'identity_service.dart';

/// Noise Protocol XX 핸드셰이크 역할
enum NoiseRole { initiator, responder }

/// Raised when a handshake message cannot be written or read.
///
/// The handshake state is left exactly as it was before the failed call, so a
/// forged or out-of-order message cannot corrupt an in-progress handshake.
class NoiseHandshakeException implements Exception {
  final String message;
  const NoiseHandshakeException(this.message);

  @override
  String toString() => 'NoiseHandshakeException: $message';
}

/// Noise Protocol XX 핸드셰이크 상태 머신
///
/// 패턴: XX (상호 인증, 양측 정적 키 전송)
///   Message 1: → e
///   Message 2: ← e, ee, s, es
///   Message 3: → s, se
///
/// Wire format (kept compatible with v1.0.1): handshake ciphertexts are
/// `nonce(12) || ciphertext || tag(16)` with a random nonce, and every
/// encrypted blob is prefixed with a 2-byte big-endian length.
class NoiseHandshakeState {
  final NoiseRole role;
  final _x25519 = X25519();
  final _sha256 = Sha256();

  /// Local static key override (tests). Defaults to the IdentityService key.
  final SimpleKeyPair? _localStaticOverride;
  SimpleKeyPair? _localStaticKeyPair;
  Uint8List? _localStaticPublicKey;
  bool _initialized = false;

  late SimpleKeyPair _ephemeralKeyPair;
  SimplePublicKey? _remoteEphemeralPublicKey;
  SimplePublicKey? _remoteStaticPublicKey;

  Uint8List _chainingKey = Uint8List(32);
  Uint8List _hash = Uint8List(32);
  SecretKey? _encryptionKey;
  int _mixKeyCallCount = 0;

  int messageCount = 0;
  bool get isComplete => messageCount >= 3;

  /// Fix 3: expose remote static key for post-handshake verification
  SimplePublicKey? get remoteStaticPublicKey => _remoteStaticPublicKey;

  NoiseHandshakeState({required this.role, SimpleKeyPair? localStaticKeyPair})
      : _localStaticOverride = localStaticKeyPair;

  /// 초기화 (비동기 — 임시 키 생성 필요)
  ///
  /// Throws [StateError] if no local static key is available (identity not
  /// initialized) instead of silently handshaking with an all-zero key.
  Future<void> initialize() async {
    final staticKeyPair =
        _localStaticOverride ?? IdentityService.instance.staticKeyPair;
    if (staticKeyPair == null) {
      throw StateError('No static key — IdentityService not initialized');
    }
    _localStaticKeyPair = staticKeyPair;
    _localStaticPublicKey =
        Uint8List.fromList((await staticKeyPair.extractPublicKey()).bytes);

    _ephemeralKeyPair = await _x25519.newKeyPair();

    const protocolName = 'Noise_XX_25519_ChaChaPoly_SHA256';
    final nameBytes = Uint8List.fromList(protocolName.codeUnits);
    if (nameBytes.length <= 32) {
      _hash = _padTo32(nameBytes);
    } else {
      final h = await _sha256.hash(nameBytes);
      _hash = Uint8List.fromList(h.bytes);
    }
    _chainingKey = Uint8List.fromList(_hash);
    _initialized = true;
  }

  /// 메시지 작성 (송신)
  ///
  /// Throws [NoiseHandshakeException] if it is not this side's turn to write
  /// or any step fails; the state is then rolled back.
  Future<Uint8List> writeMessage({Uint8List? payload}) async {
    _requireInitialized();
    final nextCount = messageCount + 1;
    final snapshot = _snapshot();
    try {
      final message = BytesBuilder();

      switch ((role, nextCount)) {
        case (NoiseRole.initiator, 1):
          // → e
          final ephPubBytes = await _ephemeralPublicBytes();
          message.add(ephPubBytes);
          await _mixHash(ephPubBytes);

        case (NoiseRole.responder, 2):
          // ← e, ee, s, es
          final ephPubBytes = await _ephemeralPublicBytes();
          message.add(ephPubBytes);
          await _mixHash(ephPubBytes);
          await _mixDh(_ephemeralKeyPair, _requireRemoteEphemeral()); // ee
          await _encryptAndAppend(_localStaticPublicKey!, message); // s
          await _mixDh(_localStaticKeyPair!, _requireRemoteEphemeral()); // es

        case (NoiseRole.initiator, 3):
          // → s, se
          await _encryptAndAppend(_localStaticPublicKey!, message); // s
          await _mixDh(_localStaticKeyPair!, _requireRemoteEphemeral()); // se

        default:
          throw NoiseHandshakeException(
              'unexpected write of message $nextCount as ${role.name}');
      }

      if (payload != null && payload.isNotEmpty) {
        await _encryptAndAppend(payload, message);
      }

      messageCount = nextCount;
      return message.toBytes();
    } catch (e) {
      _restore(snapshot);
      if (e is NoiseHandshakeException) rethrow;
      throw NoiseHandshakeException('write failed: $e');
    }
  }

  /// 메시지 읽기 (수신)
  ///
  /// Returns the decrypted payload (empty if none). Throws
  /// [NoiseHandshakeException] if the message is not the one this side
  /// expects, is malformed, or fails authentication; the state is then rolled
  /// back so the handshake can still complete with the genuine message.
  Future<Uint8List> readMessage(Uint8List data) async {
    _requireInitialized();
    final nextCount = messageCount + 1;
    final snapshot = _snapshot();
    try {
      int offset = 0;

      switch ((role, nextCount)) {
        case (NoiseRole.responder, 1):
          // ← e
          _remoteEphemeralPublicKey = await _readEphemeral(data, offset);
          offset += 32;

        case (NoiseRole.initiator, 2):
          // ← e, ee, s, es
          _remoteEphemeralPublicKey = await _readEphemeral(data, offset);
          offset += 32;
          await _mixDh(_ephemeralKeyPair, _remoteEphemeralPublicKey!); // ee
          final (staticKey, used) = await _readAndDecrypt(data, offset); // s
          offset += used;
          _remoteStaticPublicKey = _x25519PublicKey(staticKey);
          await _mixDh(_ephemeralKeyPair, _remoteStaticPublicKey!); // es

        case (NoiseRole.responder, 3):
          // ← s, se
          final (staticKey, used) = await _readAndDecrypt(data, offset); // s
          offset += used;
          _remoteStaticPublicKey = _x25519PublicKey(staticKey);
          await _mixDh(_ephemeralKeyPair, _remoteStaticPublicKey!); // se

        default:
          throw NoiseHandshakeException(
              'unexpected read of message $nextCount as ${role.name}');
      }

      // Optional payload, which must consume the rest of the message exactly.
      var payload = Uint8List(0);
      if (offset < data.length) {
        final (decrypted, used) = await _readAndDecrypt(data, offset);
        offset += used;
        payload = decrypted;
      }
      if (offset != data.length) {
        throw const NoiseHandshakeException('trailing bytes');
      }

      messageCount = nextCount;
      return payload;
    } catch (e) {
      _restore(snapshot);
      if (e is NoiseHandshakeException) rethrow;
      throw NoiseHandshakeException('read failed: $e');
    }
  }

  /// 트랜스포트 상태 생성 (핸드셰이크 완료 후)
  Future<NoiseTransportState> createTransportState() async {
    if (!isComplete) {
      throw StateError('Handshake not complete');
    }
    final (k1, k2) = await _split(_chainingKey);
    final isInit = role == NoiseRole.initiator;
    return NoiseTransportState(
      sendKey: isInit ? k1 : k2,
      receiveKey: isInit ? k2 : k1,
      isInitiator: isInit,
    );
  }

  // -- 상태 스냅샷 (실패 시 롤백) --

  ({
    Uint8List ck,
    Uint8List h,
    SecretKey? k,
    int mixKeys,
    SimplePublicKey? re,
    SimplePublicKey? rs,
    int count,
  }) _snapshot() => (
        ck: _chainingKey,
        h: _hash,
        k: _encryptionKey,
        mixKeys: _mixKeyCallCount,
        re: _remoteEphemeralPublicKey,
        rs: _remoteStaticPublicKey,
        count: messageCount,
      );

  void _restore(
      ({
        Uint8List ck,
        Uint8List h,
        SecretKey? k,
        int mixKeys,
        SimplePublicKey? re,
        SimplePublicKey? rs,
        int count,
      }) s) {
    _chainingKey = s.ck;
    _hash = s.h;
    _encryptionKey = s.k;
    _mixKeyCallCount = s.mixKeys;
    _remoteEphemeralPublicKey = s.re;
    _remoteStaticPublicKey = s.rs;
    messageCount = s.count;
  }

  void _requireInitialized() {
    if (!_initialized) {
      throw StateError('NoiseHandshakeState.initialize() not called');
    }
  }

  SimplePublicKey _requireRemoteEphemeral() {
    final re = _remoteEphemeralPublicKey;
    if (re == null) {
      throw const NoiseHandshakeException('remote ephemeral key missing');
    }
    return re;
  }

  Future<Uint8List> _ephemeralPublicBytes() async {
    final ephPub = await _ephemeralKeyPair.extractPublicKey();
    return Uint8List.fromList(ephPub.bytes);
  }

  Future<SimplePublicKey> _readEphemeral(Uint8List data, int offset) async {
    if (data.length < offset + 32) {
      throw const NoiseHandshakeException('message too short');
    }
    final ephKey = Uint8List.fromList(data.sublist(offset, offset + 32));
    await _mixHash(ephKey);
    return SimplePublicKey(ephKey, type: KeyPairType.x25519);
  }

  SimplePublicKey _x25519PublicKey(Uint8List bytes) {
    if (bytes.length != 32) {
      throw const NoiseHandshakeException('bad static key length');
    }
    return SimplePublicKey(bytes, type: KeyPairType.x25519);
  }

  Future<void> _mixDh(SimpleKeyPair local, SimplePublicKey remote) async {
    final shared =
        await _x25519.sharedSecretKey(keyPair: local, remotePublicKey: remote);
    await _mixKey(Uint8List.fromList(await shared.extractBytes()));
  }

  /// EncryptAndHash + length prefix.
  Future<void> _encryptAndAppend(Uint8List plaintext, BytesBuilder out) async {
    final encrypted = await _encrypt(plaintext);
    _appendWithLength(encrypted, out);
    await _mixHash(encrypted);
  }

  /// Length prefix + DecryptAndHash. Returns the plaintext and bytes consumed.
  Future<(Uint8List, int)> _readAndDecrypt(Uint8List data, int offset) async {
    final blob = _readWithLength(data, offset);
    if (blob == null) {
      throw const NoiseHandshakeException('truncated field');
    }
    final plaintext = await _decrypt(blob);
    if (plaintext == null) {
      throw const NoiseHandshakeException('decryption failed');
    }
    await _mixHash(blob);
    return (plaintext, 2 + blob.length);
  }

  // -- Noise 원시 연산 --

  Future<void> _mixHash(Uint8List data) async {
    final input = Uint8List.fromList([..._hash, ...data]);
    final h = await _sha256.hash(input);
    _hash = Uint8List.fromList(h.bytes);
  }

  Future<void> _mixKey(Uint8List dhOutput) async {
    _mixKeyCallCount++; // Fix 2: track how many times key material has been mixed
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 64);
    final derived = await hkdf.deriveKey(
      secretKey: SecretKey(dhOutput),
      nonce: _chainingKey,
    );
    final bytes = await derived.extractBytes();
    _chainingKey = Uint8List.fromList(bytes.sublist(0, 32));
    _encryptionKey = SecretKey(bytes.sublist(32, 64));
  }

  Future<Uint8List> _encrypt(Uint8List plaintext) async {
    if (_encryptionKey == null) {
      // Noise EncryptAndHash before any key: plaintext (message 1 payload only).
      if (_mixKeyCallCount > 0) {
        throw const NoiseHandshakeException('missing handshake key');
      }
      return Uint8List.fromList(plaintext);
    }
    final algo = Chacha20.poly1305Aead();
    final box = await algo.encrypt(
      plaintext,
      secretKey: _encryptionKey!,
      aad: _hash,
    );
    // combined = nonce + ciphertext + mac
    return Uint8List.fromList([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  Future<Uint8List?> _decrypt(Uint8List ciphertext) async {
    if (_encryptionKey == null) {
      // Fix 2: only pass through plaintext for Message 1 (before any _mixKey call).
      // If _mixKey has been called at least once, key derivation is in progress and
      // a missing key means something went wrong — return null instead of leaking data.
      if (_mixKeyCallCount > 0) return null;
      return Uint8List.fromList(ciphertext);
    }
    if (ciphertext.length < 12 + 16) return null;

    final algo = Chacha20.poly1305Aead();
    final nonce = ciphertext.sublist(0, 12);
    final ct = ciphertext.sublist(12, ciphertext.length - 16);
    final mac = ciphertext.sublist(ciphertext.length - 16);

    try {
      final box = SecretBox(ct, nonce: nonce, mac: Mac(mac));
      final plaintext = await algo.decrypt(
        box,
        secretKey: _encryptionKey!,
        aad: _hash,
      );
      return Uint8List.fromList(plaintext);
    } catch (_) {
      return null;
    }
  }

  Future<(SecretKey, SecretKey)> _split(Uint8List ck) async {
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 64);
    final derived = await hkdf.deriveKey(
      secretKey: SecretKey(Uint8List(0)),
      nonce: ck,
    );
    final bytes = await derived.extractBytes();
    return (
      SecretKey(bytes.sublist(0, 32)),
      SecretKey(bytes.sublist(32, 64)),
    );
  }

  Uint8List _padTo32(Uint8List data) {
    if (data.length >= 32) return Uint8List.fromList(data.sublist(0, 32));
    final padded = Uint8List(32);
    padded.setRange(0, data.length, data);
    return padded;
  }

  void _appendWithLength(Uint8List blob, BytesBuilder message) {
    final len = ByteData(2);
    len.setUint16(0, blob.length, Endian.big);
    message.add(len.buffer.asUint8List());
    message.add(blob);
  }

  Uint8List? _readWithLength(Uint8List data, int offset) {
    if (offset + 2 > data.length) return null;
    final bd = ByteData.sublistView(data, offset, offset + 2);
    final len = bd.getUint16(0, Endian.big);
    if (offset + 2 + len > data.length) return null;
    return Uint8List.fromList(data.sublist(offset + 2, offset + 2 + len));
  }
}

/// Noise 트랜스포트 상태 — 핸드셰이크 완료 후 암호화된 메시지 교환
///
/// ChaChaPoly + 카운터 기반 논스 + 리플레이 방지 슬라이딩 윈도우
///
/// Each nonce is accepted at most once; nonces more than [_maxNonceWindow]
/// behind the highest accepted nonce are rejected.
class NoiseTransportState {
  final SecretKey sendKey;
  final SecretKey receiveKey;
  final bool isInitiator;

  int _sendNonce = 0;
  int _highestReceivedNonce = -1;
  static const _maxNonceWindow = 1000;

  /// Nonces accepted within the window; a nonce is accepted at most once.
  final Set<int> _receivedNonces = {};

  NoiseTransportState({
    required this.sendKey,
    required this.receiveKey,
    required this.isInitiator,
  });

  /// 암호화 (송신)
  Future<Uint8List?> encrypt(Uint8List plaintext) async {
    final currentNonce = _sendNonce;
    _sendNonce++;

    final algo = Chacha20.poly1305Aead();
    // 논스: 4바이트 제로 패딩 + 8바이트 빅엔디안 카운터
    final nonceData = ByteData(12);
    final counterBd = ByteData(8);
    counterBd.setInt64(0, currentNonce, Endian.big);
    nonceData.buffer.asUint8List().setRange(4, 12, counterBd.buffer.asUint8List());

    try {
      final box = await algo.encrypt(
        plaintext,
        secretKey: sendKey,
        nonce: nonceData.buffer.asUint8List(),
      );
      return Uint8List.fromList(
          [...box.nonce, ...box.cipherText, ...box.mac.bytes]);
    } catch (_) {
      return null;
    }
  }

  /// 복호화 (수신)
  Future<Uint8List?> decrypt(Uint8List ciphertext) async {
    if (ciphertext.length < 12 + 16) return null;

    final nonce = ciphertext.sublist(0, 12);
    final ct = ciphertext.sublist(12, ciphertext.length - 16);
    final mac = ciphertext.sublist(ciphertext.length - 16);

    // 논스에서 카운터 추출
    final counterBytes = nonce.sublist(4, 12);
    final counterBd = ByteData.sublistView(Uint8List.fromList(counterBytes));
    final receivedNonce = counterBd.getInt64(0, Endian.big);

    // 리플레이 방지
    if (_isReplay(receivedNonce)) return null;

    final algo = Chacha20.poly1305Aead();
    final Uint8List plaintext;
    try {
      final box = SecretBox(ct, nonce: nonce, mac: Mac(mac));
      plaintext = Uint8List.fromList(
          await algo.decrypt(box, secretKey: receiveKey));
    } catch (_) {
      return null;
    }

    // Re-check after the await: a concurrent decrypt of the same packet may
    // have accepted this nonce in the meantime.
    if (_isReplay(receivedNonce)) return null;
    _receivedNonces.add(receivedNonce);
    if (receivedNonce > _highestReceivedNonce) {
      _highestReceivedNonce = receivedNonce;
      if (_receivedNonces.length > 2 * _maxNonceWindow) {
        _receivedNonces
            .removeWhere((n) => n + _maxNonceWindow < _highestReceivedNonce);
      }
    }
    return plaintext;
  }

  /// True if [n] is negative, older than the window, or already accepted.
  bool _isReplay(int n) =>
      n < 0 ||
      n + _maxNonceWindow < _highestReceivedNonce ||
      _receivedNonces.contains(n);
}
