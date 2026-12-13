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

  /// Most ids the duplicate check remembers. Every packet takes up to two
  /// (signed id and message id), and an id has to outlive the replay window
  /// (about 70 minutes) to do its job, so this is room for roughly 15000
  /// packets in that time. At ~100 bytes per entry it is a few MB at most.
  static const int maxProcessedMessages = 30000;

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

  /// Emergency (SOS) channel. Always plaintext, so a relay can recognize
  /// its packets and give them their own relay budget.
  static const String emergencyChannel = '#긴급';

  /// How far ahead of our clock a packet's timestamp may be (seconds).
  ///
  /// Phones in a disaster have no network time and their clocks drift or are
  /// set by hand. With a tight bound, everything from a phone whose clock
  /// runs fast was dropped, its SOS included. Ten minutes covers ordinary
  /// drift; the cost is that a captured packet stays replayable to peers
  /// that have not seen it for that much longer, and dedup keeps ids for
  /// this long on top of the expiry (see DeduplicationService).
  static const int timestampFutureTolerance = 600;

  /// Oldest announce accepted (seconds). The same allowance as above for a
  /// clock that runs slow: without the announce, nothing from that sender
  /// can be verified.
  static const int timestampMaxAge = 600;
}
