import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:convert/convert.dart';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 로컬 ID 및 키 관리 서비스
///
/// 기기별 고유 피어 ID, Ed25519 서명 키, X25519 DH 키를 관리합니다.
class IdentityService {
  static IdentityService? _instance;
  static IdentityService get instance => _instance ??= IdentityService._();

  IdentityService._();

  final _ed25519 = Ed25519();
  final _x25519 = X25519();

  // Fix 7: Completer guard to prevent double-init race condition
  Completer<void>? _initCompleter;

  String? _myPeerId;
  /// Nickname used until the user sets one.
  static const String defaultNickname = '재난톡 사용자';

  String _myNickname = defaultNickname;

  // X25519 정적 DH 키 (Noise XX 핸드셰이크용)
  SimpleKeyPair? _staticKeyPair;
  Uint8List? _staticPublicKeyBytes;

  // Ed25519 서명 키
  SimpleKeyPair? _signingKeyPair;
  Uint8List? _signingPublicKeyBytes;

  String get myPeerId => _myPeerId ?? '';
  String get myNickname => _myNickname;
  Uint8List get staticPublicKey => _staticPublicKeyBytes ?? Uint8List(32);
  Uint8List get signingPublicKey => _signingPublicKeyBytes ?? Uint8List(32);

  Uint8List get myPeerIdBytes {
    if (_myPeerId == null || _myPeerId!.length != 16) {
      return Uint8List(8);
    }
    return Uint8List.fromList(hex.decode(_myPeerId!));
  }

  /// 초기화 — SharedPreferences에서 기존 키 로드 또는 새로 생성
  Future<void> initialize() async {
    // Fix 7: if already initializing, wait for the in-flight call to finish
    if (_initCompleter != null) {
      await _initCompleter!.future;
      return;
    }
    _initCompleter = Completer<void>();

    try {
      final prefs = await SharedPreferences.getInstance();

      // 피어 ID
      _myPeerId = prefs.getString('mesh_peer_id');
      if (_myPeerId == null) {
        _myPeerId = _generatePeerId();
        await prefs.setString('mesh_peer_id', _myPeerId!);
      }

      // 닉네임
      _myNickname = prefs.getString('mesh_nickname') ?? defaultNickname;

      // X25519 정적 DH 키
      final storedStaticSeed = prefs.getString('mesh_x25519_seed');
      if (storedStaticSeed != null) {
        final seed = Uint8List.fromList(hex.decode(storedStaticSeed));
        _staticKeyPair =
            await _x25519.newKeyPairFromSeed(seed);
      } else {
        final seed = _generateRandomBytes(32);
        await prefs.setString('mesh_x25519_seed', hex.encode(seed));
        _staticKeyPair =
            await _x25519.newKeyPairFromSeed(seed);
      }
      final staticPubKey = await _staticKeyPair!.extractPublicKey();
      _staticPublicKeyBytes = Uint8List.fromList(staticPubKey.bytes);

      // Ed25519 서명 키
      final storedSignSeed = prefs.getString('mesh_ed25519_seed');
      if (storedSignSeed != null) {
        final seed = Uint8List.fromList(hex.decode(storedSignSeed));
        _signingKeyPair =
            await _ed25519.newKeyPairFromSeed(seed);
      } else {
        final seed = _generateRandomBytes(32);
        await prefs.setString('mesh_ed25519_seed', hex.encode(seed));
        _signingKeyPair =
            await _ed25519.newKeyPairFromSeed(seed);
      }
      final signPubKey = await _signingKeyPair!.extractPublicKey();
      _signingPublicKeyBytes = Uint8List.fromList(signPubKey.bytes);

      // Fix 7: signal completion so any waiting callers can proceed
      _initCompleter!.complete();
    } catch (e, st) {
      // Propagate the error to all waiting callers, then reset so a retry is possible.
      // ignore() keeps the error from also being reported as unhandled when
      // nobody else is waiting; this caller rethrows it below.
      _initCompleter!.future.ignore();
      _initCompleter!.completeError(e, st);
      _initCompleter = null;
      rethrow;
    }
  }

  /// 닉네임 변경
  Future<void> setNickname(String nickname) async {
    _myNickname = nickname;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mesh_nickname', nickname);
  }

  /// Call after the stored identity was wiped ("delete all data").
  ///
  /// The nickname goes back to the default right away. The peer ID and keys
  /// stay in memory for the rest of this run on purpose: the radio is
  /// advertising under this peer ID and peers have pinned these keys, so
  /// swapping them needs a full mesh restart. Their stored seeds are gone,
  /// so the next launch generates a new identity.
  void reset() {
    _myNickname = defaultNickname;
  }

  /// Ed25519 서명 생성
  Future<Uint8List> sign(Uint8List data) async {
    if (_signingKeyPair == null) {
      throw StateError('IdentityService not initialized — call initialize() first');
    }

    final signature = await _ed25519.sign(
      data,
      keyPair: _signingKeyPair!,
    );
    return Uint8List.fromList(signature.bytes);
  }

  /// Ed25519 서명 검증
  Future<bool> verifySignature({
    required Uint8List signature,
    required Uint8List data,
    required Uint8List publicKey,
  }) async {
    if (signature.length != 64 || publicKey.length != 32) return false;

    final sig = Signature(
      signature,
      publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
    );

    // Default-deny: a malformed key or signature must never surface as an
    // exception in the packet path.
    try {
      return await _ed25519.verify(data, signature: sig);
    } catch (_) {
      return false;
    }
  }

  /// X25519 키 교환용 키 쌍 접근
  SimpleKeyPair? get staticKeyPair => _staticKeyPair;

  String _generatePeerId() {
    final bytes = _generateRandomBytes(8);
    return hex.encode(bytes);
  }

  Uint8List _generateRandomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
        List.generate(length, (_) => random.nextInt(256)));
  }
}
