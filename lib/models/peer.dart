import 'dart:typed_data';
import 'dart:math';

/// 신호 강도
enum SignalStrength {
  excellent('매우 강함'),
  good('강함'),
  fair('보통'),
  weak('약함'),
  veryWeak('매우 약함');

  final String label;
  const SignalStrength(this.label);
}

/// 메시 네트워크 피어 모델
class MeshPeer {
  final String id;
  String nickname;
  Uint8List? publicKey;
  Uint8List? signingPublicKey;
  int? rssi;
  DateTime lastSeen;
  bool isConnected;
  Set<String> channels;

  MeshPeer({
    required this.id,
    required this.nickname,
    this.publicKey,
    this.signingPublicKey,
    this.rssi,
    DateTime? lastSeen,
    this.isConnected = false,
    Set<String>? channels,
  })  : lastSeen = lastSeen ?? DateTime.now(),
        channels = channels ?? {};

  /// RSSI 기반 추정 거리 (미터)
  double? get estimatedDistance {
    if (rssi == null) return null;
    const txPower = -59;
    const pathLossExponent = 2.0;
    return pow(10, (txPower - rssi!) / (10 * pathLossExponent)).toDouble();
  }

  /// 신호 강도
  SignalStrength? get signalStrength {
    if (rssi == null) return null;
    if (rssi! >= -50) return SignalStrength.excellent;
    if (rssi! >= -70) return SignalStrength.good;
    if (rssi! >= -80) return SignalStrength.fair;
    if (rssi! >= -90) return SignalStrength.weak;
    return SignalStrength.veryWeak;
  }

  MeshPeer copyWith({
    String? nickname,
    int? rssi,
    DateTime? lastSeen,
    bool? isConnected,
  }) {
    return MeshPeer(
      id: id,
      nickname: nickname ?? this.nickname,
      publicKey: publicKey,
      signingPublicKey: signingPublicKey,
      rssi: rssi ?? this.rssi,
      lastSeen: lastSeen ?? this.lastSeen,
      isConnected: isConnected ?? this.isConnected,
      channels: channels,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is MeshPeer && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
