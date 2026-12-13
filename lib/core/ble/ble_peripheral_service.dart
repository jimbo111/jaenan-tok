import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io' show Platform;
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

  /// Largest notification payload each subscriber accepts, once the platform
  /// has reported its MTU. A longer value is truncated on air and arrives as
  /// an unparseable packet, so it is not sent at all.
  final Map<String, int> _maxNotifyLength = {};

  /// FIX 7: sendAnnounce 디바운스 타이머 (bulk 구독 시 announce 폭탄 방지)
  Timer? _announceDebounce;

  /// In-flight initialize(), shared by concurrent callers.
  Future<void>? _initializing;

  /// Tail of the notification send queue and its current depth.
  Future<void> _notifyTail = Future<void>.value();
  int _pendingNotifies = 0;

  /// Upper bound on queued notifications. Beyond this the radio is not
  /// keeping up and newer packets are dropped instead of growing the queue.
  static const int maxPendingNotifies = 64;

  void _log(String msg) => dev.log('[BLE] $msg', name: 'peripheral');

  /// 초기화 — GATT 서비스 및 특성 등록
  ///
  /// Concurrent callers share one run: start() and the adapter-on handler
  /// both get here during startup, and running the body twice registers the
  /// mesh GATT service twice.
  Future<void> initialize() {
    if (_isInitialized) return Future<void>.value();
    return _initializing ??= _initialize().whenComplete(() {
      _initializing = null;
    });
  }

  Future<void> _initialize() async {
    await BlePeripheral.initialize();

    // 콜백 등록
    BlePeripheral.setWriteRequestCallback(_handleWriteRequest);
    BlePeripheral.setReadRequestCallback(_handleReadRequest);
    BlePeripheral.setCharacteristicSubscriptionChangeCallback(
        _handleSubscriptionChange);
    BlePeripheral.setAdvertisingStatusUpdateCallback(
        _handleAdvertisingStatusUpdate);
    BlePeripheral.setMtuChangeCallback(_handleMtuChange);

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
    }

    final peerId = IdentityService.instance.myPeerId;

    // Set before the await: the platform confirms asynchronously through the
    // status callback, and a second caller arriving in between would start
    // advertising again (Android answers that with an "already started"
    // failure). The callback clears the flag if the start really failed.
    _isAdvertising = true;
    try {
      await BlePeripheral.startAdvertising(
        services: [MeshConstants.serviceUuid],
        localName: peerId,
      );
    } catch (_) {
      _isAdvertising = false;
      rethrow;
    }
  }

  /// 광고 중지
  Future<void> stopAdvertising() async {
    if (!_isAdvertising) return;
    _isAdvertising = false;
    await BlePeripheral.stopAdvertising();
  }

  /// The Bluetooth adapter was switched off. Advertising and every
  /// subscription are gone, but the platform does not report either.
  void handleAdapterOff() {
    _isAdvertising = false;
    _subscribedDevices.clear();
    _failCount.clear();
    _maxNotifyLength.clear();
    _announceDebounce?.cancel();
    _announceDebounce = null;
    // Android tears the GATT server down with the adapter; it has to be
    // reopened and the service re-added once Bluetooth is back. iOS keeps
    // the service database across a power cycle.
    if (Platform.isAndroid) _isInitialized = false;
  }

  /// Whether at least one subscriber can receive a notification of [length]
  /// bytes. A subscriber whose MTU has not been reported is assumed able.
  bool canNotify(int length) => _subscribedDevices
      .any((d) => length <= (_maxNotifyLength[d] ?? length));

  /// 구독 중인 모든 디바이스에 데이터 알림 전송
  ///
  /// Sends are queued and run one at a time. The Android plugin stores the
  /// value on the characteristic and posts the actual notification, so two
  /// overlapping updates both go out carrying the second value: one packet
  /// is lost and the other duplicated.
  ///
  /// Completes with whether at least one subscriber took the packet (false
  /// when there is none, the queue is full, or every send was skipped or
  /// failed).
  Future<bool> notifyAll(Uint8List data, {String? excludeDeviceId}) {
    if (_subscribedDevices.isEmpty) return Future.value(false);
    if (_pendingNotifies >= maxPendingNotifies) {
      _log('notify queue full — dropping ${data.length}B packet');
      return Future.value(false);
    }
    _pendingNotifies++;
    final done = _notifyTail.then((_) => _notifyAllNow(data, excludeDeviceId));
    _notifyTail =
        done.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      _pendingNotifies--;
    });
    return done;
  }

  Future<bool> _notifyAllNow(Uint8List data, String? excludeDeviceId) async {
    // FIX 6: 반복 중 Set 변경을 막기 위해 스냅샷 사용
    final devices = _subscribedDevices.toList();
    final failedDevices = <String>[];
    var sent = false;

    for (final deviceId in devices) {
      if (deviceId == excludeDeviceId) continue;
      // Unsubscribed while an earlier device was being notified.
      if (!_subscribedDevices.contains(deviceId)) continue;
      final maxLength = _maxNotifyLength[deviceId];
      if (maxLength != null && data.length > maxLength) {
        _log('skipping ${data.length}B notify: subscriber limit is ${maxLength}B');
        continue;
      }
      try {
        await BlePeripheral.updateCharacteristic(
          characteristicId: MeshConstants.characteristicUuid,
          value: data,
          deviceId: deviceId,
        );
        // 성공 시 실패 카운터 리셋
        _failCount.remove(deviceId);
        sent = true;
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
    return sent;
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
      try {
        onDataReceived?.call(value, deviceId);
      } catch (e) {
        // Untrusted input: a handler failure must still answer the write.
        _log('write handler failed: $e');
      }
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
        sendAnnounce().catchError((Object e) {
          _log('announce to new subscriber failed: $e');
        });
      });
    } else {
      _subscribedDevices.remove(deviceId);
      _failCount.remove(deviceId);
      _maxNotifyLength.remove(deviceId);
    }
  }

  /// Android reports the ATT MTU (3 bytes of header per notification); iOS
  /// reports the usable notification length directly.
  void _handleMtuChange(String deviceId, int mtu) {
    _maxNotifyLength[deviceId] = Platform.isAndroid ? mtu - 3 : mtu;
  }

  void _handleAdvertisingStatusUpdate(bool advertising, String? error) {
    // Android reports a redundant start as a failure although the existing
    // advertisement keeps running.
    _isAdvertising = advertising || error == 'Already started';
    if (error != null) _log('advertising status: $advertising, error: $error');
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
    _maxNotifyLength.clear();
    _isInitialized = false;
  }
}
