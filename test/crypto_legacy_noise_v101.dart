// Verbatim copy of lib/core/crypto/noise_handshake.dart as shipped in v1.0.1
// (commit fa0e21a), with classes renamed. Used only by crypto_noise_test.dart
// to prove the current implementation is wire-compatible with old peers.
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

import 'package:jaenan_tok/core/crypto/identity_service.dart';

/// Noise Protocol XX 핸드셰이크 역할
enum LegacyNoiseRole { initiator, responder }

/// Noise Protocol XX 핸드셰이크 상태 머신
///
/// 패턴: XX (상호 인증, 양측 정적 키 전송)
///   Message 1: → e
///   Message 2: ← e, ee, s, es
///   Message 3: → s, se
class LegacyNoiseHandshakeState {
  final LegacyNoiseRole role;
  final _x25519 = X25519();
  final _sha256 = Sha256();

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

  LegacyNoiseHandshakeState({required this.role});

  /// 초기화 (비동기 — 임시 키 생성 필요)
  Future<void> initialize() async {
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
  }

  /// 메시지 작성 (송신)
  Future<Uint8List> writeMessage({Uint8List? payload}) async {
    // Fix 1: do NOT increment messageCount here; increment only on success below
    final nextCount = messageCount + 1;
    final message = BytesBuilder();
    final identity = IdentityService.instance;

    switch ((role, nextCount)) {
      case (LegacyNoiseRole.initiator, 1):
        // → e
        final ephPub = await _ephemeralKeyPair.extractPublicKey();
        final ephPubBytes = Uint8List.fromList(ephPub.bytes);
        message.add(ephPubBytes);
        await _mixHash(ephPubBytes);

      case (LegacyNoiseRole.responder, 2):
        // ← e, ee, s, es
        final ephPub = await _ephemeralKeyPair.extractPublicKey();
        final ephPubBytes = Uint8List.fromList(ephPub.bytes);
        message.add(ephPubBytes);
        await _mixHash(ephPubBytes);

        // ee
        if (_remoteEphemeralPublicKey != null) {
          final shared = await _x25519.sharedSecretKey(
            keyPair: _ephemeralKeyPair,
            remotePublicKey: _remoteEphemeralPublicKey!,
          );
          await _mixKey(Uint8List.fromList(await shared.extractBytes()));
        }

        // s (encrypt static key)
        final staticPubBytes = identity.staticPublicKey;
        final encryptedStatic = await _encrypt(staticPubBytes);
        if (encryptedStatic == null) return Uint8List(0); // do not increment
        _appendWithLength(encryptedStatic, message);
        await _mixHash(encryptedStatic);

        // es
        if (_remoteEphemeralPublicKey != null) {
          final staticKP = identity.staticKeyPair;
          if (staticKP != null) {
            final shared = await _x25519.sharedSecretKey(
              keyPair: staticKP,
              remotePublicKey: _remoteEphemeralPublicKey!,
            );
            await _mixKey(Uint8List.fromList(await shared.extractBytes()));
          }
        }

      case (LegacyNoiseRole.initiator, 3):
        // → s, se
        final staticPubBytes = identity.staticPublicKey;
        final encryptedStatic = await _encrypt(staticPubBytes);
        if (encryptedStatic == null) return Uint8List(0); // do not increment
        _appendWithLength(encryptedStatic, message);
        await _mixHash(encryptedStatic);

        // se
        if (_remoteEphemeralPublicKey != null) {
          final staticKP = identity.staticKeyPair;
          if (staticKP != null) {
            final shared = await _x25519.sharedSecretKey(
              keyPair: staticKP,
              remotePublicKey: _remoteEphemeralPublicKey!,
            );
            await _mixKey(Uint8List.fromList(await shared.extractBytes()));
          }
        }

      default:
        break;
    }

    // payload 암호화
    if (payload != null && payload.isNotEmpty) {
      final encrypted = await _encrypt(payload);
      if (encrypted == null) return Uint8List(0); // do not increment
      _appendWithLength(encrypted, message);
      await _mixHash(encrypted);
    }

    // Fix 1: increment only after all processing succeeds
    messageCount = nextCount;
    return message.toBytes();
  }

  /// 메시지 읽기 (수신)
  Future<Uint8List?> readMessage(Uint8List data) async {
    // Fix 1: do NOT increment messageCount at the top; only increment on success
    final nextCount = messageCount + 1;
    int offset = 0;
    Uint8List? result;

    try {
      switch ((role, nextCount)) {
        case (LegacyNoiseRole.responder, 1):
          // ← e (read remote ephemeral)
          if (data.length < offset + 32) return null;
          final ephKey = Uint8List.fromList(data.sublist(offset, offset + 32));
          _remoteEphemeralPublicKey =
              SimplePublicKey(ephKey, type: KeyPairType.x25519);
          await _mixHash(ephKey);
          offset += 32;

        case (LegacyNoiseRole.initiator, 2):
          // ← e
          if (data.length < offset + 32) return null;
          final ephKey = Uint8List.fromList(data.sublist(offset, offset + 32));
          _remoteEphemeralPublicKey =
              SimplePublicKey(ephKey, type: KeyPairType.x25519);
          await _mixHash(ephKey);
          offset += 32;

          // ee
          if (_remoteEphemeralPublicKey != null) {
            final shared = await _x25519.sharedSecretKey(
              keyPair: _ephemeralKeyPair,
              remotePublicKey: _remoteEphemeralPublicKey!,
            );
            await _mixKey(Uint8List.fromList(await shared.extractBytes()));
          }

          // s (decrypt remote static)
          final encryptedStatic = _readWithLength(data, offset);
          if (encryptedStatic == null) return null;
          offset += 2 + encryptedStatic.length;
          final staticKey = await _decrypt(encryptedStatic);
          if (staticKey != null) {
            _remoteStaticPublicKey =
                SimplePublicKey(staticKey, type: KeyPairType.x25519);
          }
          await _mixHash(encryptedStatic);

          // es
          if (_remoteStaticPublicKey != null) {
            final shared = await _x25519.sharedSecretKey(
              keyPair: _ephemeralKeyPair,
              remotePublicKey: _remoteStaticPublicKey!,
            );
            await _mixKey(Uint8List.fromList(await shared.extractBytes()));
          }

        case (LegacyNoiseRole.responder, 3):
          // ← s (decrypt remote static)
          final encryptedStatic = _readWithLength(data, offset);
          if (encryptedStatic == null) return null;
          offset += 2 + encryptedStatic.length;
          final staticKey = await _decrypt(encryptedStatic);
          if (staticKey != null) {
            _remoteStaticPublicKey =
                SimplePublicKey(staticKey, type: KeyPairType.x25519);
          }
          await _mixHash(encryptedStatic);

          // se
          if (_remoteStaticPublicKey != null) {
            final shared = await _x25519.sharedSecretKey(
              keyPair: _ephemeralKeyPair,
              remotePublicKey: _remoteStaticPublicKey!,
            );
            await _mixKey(Uint8List.fromList(await shared.extractBytes()));
          }

        default:
          break;
      }

      // payload 복호화
      if (offset < data.length) {
        final encryptedPayload = _readWithLength(data, offset);
        if (encryptedPayload == null) return null;
        final decrypted = await _decrypt(encryptedPayload);
        if (decrypted != null) {
          await _mixHash(encryptedPayload);
        }
        result = decrypted;
      }

      // Fix 1: increment only after all processing succeeds
      messageCount = nextCount;
      return result;
    } catch (_) {
      // Do not increment messageCount on failure
      return null;
    }
  }

  /// 트랜스포트 상태 생성 (핸드셰이크 완료 후)
  Future<LegacyNoiseTransportState> createTransportState() async {
    final (k1, k2) = await _split(_chainingKey);
    final isInit = role == LegacyNoiseRole.initiator;
    return LegacyNoiseTransportState(
      sendKey: isInit ? k1 : k2,
      receiveKey: isInit ? k2 : k1,
      isInitiator: isInit,
    );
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

  Future<Uint8List?> _encrypt(Uint8List plaintext) async {
    if (_encryptionKey == null) return null;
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
class LegacyNoiseTransportState {
  final SecretKey sendKey;
  final SecretKey receiveKey;
  final bool isInitiator;

  int _sendNonce = 0;
  int _highestReceivedNonce = 0;
  static const _maxNonceWindow = 1000;

  LegacyNoiseTransportState({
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
    if (receivedNonce + _maxNonceWindow < _highestReceivedNonce) {
      return null;
    }

    final algo = Chacha20.poly1305Aead();
    try {
      final box = SecretBox(ct, nonce: nonce, mac: Mac(mac));
      final plaintext = await algo.decrypt(box, secretKey: receiveKey);

      if (receivedNonce > _highestReceivedNonce) {
        _highestReceivedNonce = receivedNonce;
      }
      return Uint8List.fromList(plaintext);
    } catch (_) {
      return null;
    }
  }
}
