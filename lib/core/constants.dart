import 'dart:typed_data';

/// 재난톡 BLE 메시 네트워크 상수
class MeshConstants {
  MeshConstants._();

  /// BLE 서비스 UUID (재난톡 전용)
  static const String serviceUuid = '4A45414E-414E-544F-4B00-000000000001';

  /// BLE 특성 UUID (메시 데이터 전송용)
  static const String characteristicUuid = '4A45414E-414E-544F-4B00-000000000002';

  /// 패킷 프로토콜 버전
  static const int protocolVersion = 0x01;

  /// 기본 TTL (홉 제한)
  static const int defaultTtl = 7;

  /// 기본 MTU
  static const int defaultMtu = 182;

  /// 최소 MTU
  static const int absoluteMinimumMtu = 20;

  /// 암호화 오버헤드 (바이트)
  static const int encryptionOverhead = 28;

  /// 패킷 헤더 크기 (바이트): version(1)+type(1)+ttl(1)+timestamp(8)+flags(1)+payloadLen(2) = 14
  static const int headerSize = 14;

  /// 최대 페이로드 크기
  static const int maxPayloadSize = 65535;

  /// 브로드캐스트 ID
  static final Uint8List broadcastId = Uint8List.fromList(List.filled(8, 0xFF));

  /// 메시지 만료 시간 (초)
  static const int messageExpirySeconds = 3600;

  /// 최대 처리된 메시지 수 (중복 방지)
  static const int maxProcessedMessages = 10000;

  /// 피어 연결 타임아웃 (초)
  static const int connectionTimeoutSeconds = 60;

  /// 세션 정리 타임아웃 (초)
  static const int sessionCleanupTimeoutSeconds = 300;

  /// 정리 주기 (초)
  static const int cleanupIntervalSeconds = 30;

  /// BLE 스캔 타임아웃 (초)
  static const int scanTimeoutSeconds = 30;

  /// Android downgrades a scan that has run for 30 minutes to opportunistic
  /// mode (no results of its own). Restart the scan before that (seconds).
  static const int androidScanRefreshSeconds = 25 * 60;

  /// A scan result is only acted on if the device advertised within this
  /// many seconds; older entries are leftovers from earlier in the scan.
  static const int scanResultFreshSeconds = 5;

  /// 피어 ID 길이 (바이트)
  static const int peerIdLength = 8;

  /// 서명 길이 (바이트, Ed25519)
  static const int signatureLength = 64;

  /// 공개키 길이 (바이트, X25519/Ed25519)
  static const int publicKeyLength = 32;

  /// 닉네임 최대 길이 (바이트)
  static const int maxNicknameLength = 255;

  /// 기본 채널
  static const String defaultChannel = 'lobby';

  /// 타임스탬프 허용 오차 (미래, 초)
  static const int timestampFutureTolerance = 60;

  /// 타임스탬프 최대 나이 (초)
  static const int timestampMaxAge = 300;

  /// 블룸 필터 예상 크기
  static const int bloomFilterExpectedSize = 10000;

  /// 블룸 필터 오탐율
  static const double bloomFilterFalsePositiveRate = 0.01;
}
