import 'dart:async';
import 'dart:typed_data';
import 'package:ble_peripheral/ble_peripheral.dart';

import '../constants.dart';
import '../protocol/packet.dart';
import '../protocol/payload_codec.dart';
import '../protocol/message_type.dart';
import '../crypto/identity_service.dart';

/// BLE Peripheral (GATT 서버 + 광고) 서비스
///
/// 다른 기기가 이 기기에 연결하여 데이터를 쓰고 알림을 구독할 수 있게 합니다.
/// BleMeshService (Central)와 함께 이중 역할 메시 노드를 구성합니다.
class BlePeripheralService {
  static BlePeripheralService? _instance;
  static BlePeripheralService get instance =>
      _instance ??= BlePeripheralService._();

  BlePeripheralService._();

  bool _isInitialized = false;
  bool _isAdvertising = false;
  bool get isAdvertising => _isAdvertising;

  /// 수신 패킷 콜백
  void Function(Uint8List data, String deviceId)? onDataReceived;

  /// 구독 중인 디바이스 목록 (알림 전송 대상)
  final Set<String> _subscribedDevices = {};
  Set<String> get subscribedDevices => Set.unmodifiable(_subscribedDevices);

  /// FIX 6: 연속 전송 실패 횟수 추적 (3회 실패 시 구독 목록에서 제거)
  final Map<String, int> _failCount = {};

  /// FIX 7: sendAnnounce 디바운스 타이머 (bulk 구독 시 announce 폭탄 방지)
  Timer? _announceDebounce;

  /// 초기화 — GATT 서비스 및 특성 등록
  Future<void> initialize() async {
    if (_isInitialized) return;

    await BlePeripheral.initialize();

    // 콜백 등록
    BlePeripheral.setWriteRequestCallback(_handleWriteRequest);
    BlePeripheral.setReadRequestCallback(_handleReadRequest);
    BlePeripheral.setCharacteristicSubscriptionChangeCallback(
        _handleSubscriptionChange);
    BlePeripheral.setAdvertisingStatusUpdateCallback(
        _handleAdvertisingStatusUpdate);

    // GATT 서비스 추가
    final meshCharacteristic = BleCharacteristic(
      uuid: MeshConstants.characteristicUuid,
      properties: [
        CharacteristicProperties.read.index,
        CharacteristicProperties.write.index,
        CharacteristicProperties.writeWithoutResponse.index,
        CharacteristicProperties.notify.index,
      ],
      permissions: [
        AttributePermissions.readable.index,
        AttributePermissions.writeable.index,
      ],
      value: null,
    );

    final meshService = BleService(
      uuid: MeshConstants.serviceUuid,
      primary: true,
      characteristics: [meshCharacteristic],
    );

    await BlePeripheral.addService(meshService);
    _isInitialized = true;
  }

  /// 광고 시작
  Future<void> startAdvertising({bool force = false}) async {
    if (!_isInitialized) await initialize();
    if (_isAdvertising && !force) return;

    // iOS가 백그라운드에서 광고를 종료할 수 있으므로 force=true 시 재시작
    if (_isAdvertising && force) {
      try {
        await BlePeripheral.stopAdvertising();
      } catch (_) {}
      _isAdvertising = false;
    }

    final peerId = IdentityService.instance.myPeerId;

    await BlePeripheral.startAdvertising(
      services: [MeshConstants.serviceUuid],
      localName: peerId,
    );
  }

  /// 광고 중지
  Future<void> stopAdvertising() async {
    if (!_isAdvertising) return;
    await BlePeripheral.stopAdvertising();
    _isAdvertising = false;
  }

  /// 구독 중인 모든 디바이스에 데이터 알림 전송
  Future<void> notifyAll(Uint8List data, {String? excludeDeviceId}) async {
    // FIX 6: 반복 중 Set 변경을 막기 위해 스냅샷 사용
    final devices = _subscribedDevices.toList();
    final failedDevices = <String>[];

    for (final deviceId in devices) {
      if (deviceId == excludeDeviceId) continue;
      try {
        await BlePeripheral.updateCharacteristic(
          characteristicId: MeshConstants.characteristicUuid,
          value: data,
          deviceId: deviceId,
        );
        // 성공 시 실패 카운터 리셋
        _failCount.remove(deviceId);
      } catch (_) {
        // FIX 6: 연속 실패 횟수 누적 — 3회 초과 시 구독 해제
        final count = (_failCount[deviceId] ?? 0) + 1;
        _failCount[deviceId] = count;
        if (count >= 3) {
          failedDevices.add(deviceId);
        }
      }
    }

    // 반복 완료 후 일괄 제거 (ConcurrentModificationError 방지)
    for (final deviceId in failedDevices) {
      _subscribedDevices.remove(deviceId);
      _failCount.remove(deviceId);
    }
  }

  /// 특정 디바이스에 데이터 알림 전송
  Future<void> notifyDevice(String deviceId, Uint8List data) async {
    if (!_subscribedDevices.contains(deviceId)) return;
    await BlePeripheral.updateCharacteristic(
      characteristicId: MeshConstants.characteristicUuid,
      value: data,
      deviceId: deviceId,
    );
  }

  /// 존재 알림 패킷 전송 (새 구독자에게)
  Future<void> sendAnnounce() async {
    final identity = IdentityService.instance;
    final payload = PayloadCodec.encodeAnnounce(
      nickname: identity.myNickname,
      publicKey: identity.staticPublicKey,
      signingPublicKey: identity.signingPublicKey,
    );

    final packet = MeshPacket(
      type: MessageType.announce,
      senderId: identity.myPeerIdBytes,
      payload: payload,
    );

    final signature = await identity.sign(packet.dataToSign);
    final signed = packet.withSignature(signature);
    final data = signed.toBinaryData();
    if (data != null) {
      await notifyAll(data);
    }
  }

  // -- 콜백 핸들러 --

  WriteRequestResult? _handleWriteRequest(
    String deviceId,
    String characteristicId,
    int offset,
    Uint8List? value,
  ) {
    if (characteristicId.toLowerCase() !=
        MeshConstants.characteristicUuid.toLowerCase()) {
      return WriteRequestResult(status: 1); // 잘못된 특성
    }

    if (value != null && value.isNotEmpty) {
      onDataReceived?.call(value, deviceId);
    }

    return WriteRequestResult(status: 0); // 성공
  }

  ReadRequestResult? _handleReadRequest(
    String deviceId,
    String characteristicId,
    int offset,
    Uint8List? value,
  ) {
    return ReadRequestResult(value: Uint8List(0));
  }

  void _handleSubscriptionChange(
    String deviceId,
    String characteristicId,
    bool isSubscribed,
    String? name,
  ) {
    if (isSubscribed) {
      _subscribedDevices.add(deviceId);
      // FIX 7: 디바운스 — bulk 구독 시 announce 폭탄 방지 (1초 후 1회만 전송)
      _announceDebounce?.cancel();
      _announceDebounce = Timer(const Duration(seconds: 1), () {
        _announceDebounce = null;
        sendAnnounce();
      });
    } else {
      _subscribedDevices.remove(deviceId);
    }
  }

  void _handleAdvertisingStatusUpdate(bool advertising, String? error) {
    _isAdvertising = advertising;
  }

  /// 리소스 정리
  Future<void> dispose() async {
    // FIX 7: 대기 중인 announce 디바운스 타이머 취소
    _announceDebounce?.cancel();
    _announceDebounce = null;

    await stopAdvertising();
    await BlePeripheral.clearServices();
    _subscribedDevices.clear();
    _failCount.clear();
    _isInitialized = false;
  }
}
