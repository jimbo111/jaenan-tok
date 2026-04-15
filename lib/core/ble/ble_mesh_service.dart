import 'dart:async';
import 'dart:developer' as dev;
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:convert/convert.dart';

import '../../models/message.dart';
import '../../models/peer.dart';
import '../../models/channel.dart';
import '../../models/bluetooth_state.dart';
import '../constants.dart';
import '../protocol/packet.dart';
import '../protocol/message_type.dart';
import '../protocol/payload_codec.dart';
import '../crypto/identity_service.dart';
import '../crypto/encryption_service.dart';
import '../mesh/deduplication.dart';
import '../safety/rate_limiter.dart';
import 'ble_peripheral_service.dart';

/// BLE 메시 네트워크 이벤트 콜백
abstract class BleMeshDelegate {
  void onMessageReceived(MeshMessage message);
  void onPeerConnected(MeshPeer peer);
  void onPeerDisconnected(String peerId);
  void onPeerListUpdated(List<MeshPeer> peers);
  void onChannelAnnounced(MeshChannel channel);
  void onBluetoothStateChanged(BleMeshBluetoothState state);
}

/// BLE 메시 네트워킹 핵심 서비스
///
/// Central(스캐너) + Peripheral(광고자) 이중 역할로
/// 완전한 분산형 P2P 메시 네트워크를 구성합니다.
///
/// 기능:
/// - BLE 스캐닝 및 연결
/// - 메시 릴레이 (TTL + 블룸 필터 중복 검출)
/// - 피어 관리 및 생명주기
/// - 패킷 직렬화/역직렬화
class BleMeshService {
  static BleMeshService? _instance;
  static BleMeshService get instance => _instance ??= BleMeshService._();

  BleMeshService._();

  BleMeshDelegate? delegate;
  final BlePeripheralService _peripheral = BlePeripheralService.instance;

  // -- 상태 --
  bool _isRunning = false;
  bool get isRunning => _isRunning;

  /// 릴레이 동의 여부 — 설정 화면에서 변경 시 업데이트 (기본값 false = 옵트인)
  bool relayEnabled = false;

  final Map<String, BluetoothDevice> _connectedDevices = {};
  final Map<String, BluetoothCharacteristic> _deviceCharacteristics = {};
  final Map<String, MeshPeer> _activePeers = {};
  final Map<String, int> _peerRssi = {};
  final Map<String, DateTime> _peerLastSeen = {};
  final Map<String, DateTime> _peerDisconnectedAt = {};

  final DeduplicationService _dedup = DeduplicationService();
  final EncryptionService _encryption = EncryptionService.instance;
  final RateLimiter _rateLimiter = RateLimiter.instance;
  final Map<String, List<StreamSubscription>> _deviceSubscriptions = {};

  /// FIX 1: 동시 연결 시도 중인 피어 집합 (중복 연결 경쟁 방지)
  final Set<String> _connectingPeers = {};

  /// FIX 2: 재연결 타이머 맵 (stop() 시 일괄 취소용)
  final Map<String, Timer> _reconnectTimers = {};

  StreamSubscription? _scanSubscription;
  StreamSubscription? _adapterStateSubscription;
  Timer? _cleanupTimer;

  Map<String, MeshPeer> get activePeers => Map.unmodifiable(_activePeers);

  void _log(String msg) => dev.log('[BLE] $msg', name: 'mesh');

  /// 서비스 시작 (스캔 + 광고 + 정리 타이머)
  Future<void> start() async {
    if (_isRunning) { _log('start() skipped — already running'); return; }
    _isRunning = true;
    _log('start() — initializing BLE mesh service');

    _adapterStateSubscription =
        FlutterBluePlus.adapterState.listen(_handleAdapterState);

    _cleanupTimer = Timer.periodic(
      Duration(seconds: MeshConstants.cleanupIntervalSeconds),
      (_) => _cleanupStaleConnections(),
    );

    // Peripheral 초기화 (광고는 BLE powered on 이벤트에서 시작)
    _peripheral.onDataReceived = _handlePeripheralData;
    try {
      await _peripheral.initialize();
      _log('peripheral initialized');
    } catch (e) {
      _log('peripheral init failed: $e');
    }

    // BLE가 이미 켜져 있으면 바로 시작, 아니면 _handleAdapterState에서 시작
    final adapterState = FlutterBluePlus.adapterStateNow;
    _log('adapter state: $adapterState');
    if (adapterState == BluetoothAdapterState.on) {
      await _startScanning();
      try {
        await _peripheral.startAdvertising();
        _log('advertising started');
      } catch (e) {
        _log('advertising failed: $e');
      }
    } else {
      _log('BLE not powered on — waiting for adapter state change');
    }
  }

  /// 서비스 중지
  /// BLE 스캔 재시작 (포그라운드 복귀 시)
  Future<void> restartScanning() async {
    if (!_isRunning) { _log('restartScanning() skipped — not running'); return; }
    _log('restartScanning() — force restart scan + advertising');
    await _forceRestartScanning();
    try {
      await _peripheral.startAdvertising(force: true);
      _log('advertising force-restarted');
    } catch (e) {
      _log('advertising force-restart failed: $e');
    }
  }

  Future<void> stop() async {
    if (!_isRunning) return;
    _isRunning = false;
    _isScanning = false;

    _cleanupTimer?.cancel();
    _cleanupTimer = null;

    await _scanSubscription?.cancel();
    _scanSubscription = null;

    await _adapterStateSubscription?.cancel();
    _adapterStateSubscription = null;

    await FlutterBluePlus.stopScan();
    await _peripheral.stopAdvertising();

    // FIX 5: 대기 중인 재연결 타이머 취소 및 연결 진행 중 상태 초기화
    _reconnectTimers.forEach((_, t) => t.cancel());
    _reconnectTimers.clear();
    _connectingPeers.clear();

    for (final subs in _deviceSubscriptions.values) {
      for (final sub in subs) {
        await sub.cancel();
      }
    }
    _deviceSubscriptions.clear();

    for (final device in _connectedDevices.values) {
      await device.disconnect();
    }
    _connectedDevices.clear();
    _deviceCharacteristics.clear();
  }

  /// DM 세션(Noise XX 핸드셰이크) 완료 여부 — UI에서 사전 전송 가능 여부 확인용
  bool hasDmSession(String peerId) => _encryption.isHandshakeComplete(peerId);

  /// 현재 GATT 로 연결된 피어가 한 명이라도 있는지 — SOS 전송 실패 사유를
  /// "블루투스 문제" 와 "주변 사용자 없음" 으로 구분하기 위한 판단.
  bool get hasAnyConnectedPeer =>
      _deviceCharacteristics.isNotEmpty ||
      _peripheral.subscribedDevices.isNotEmpty;

  /// 메시지 전송
  Future<bool> sendMessage(String text, {String? toPeerId, required String channelId}) async {
    final identity = IdentityService.instance;
    final payload = PayloadCodec.encodeTextMessage(text, channelId);

    Uint8List encryptedPayload;
    if (toPeerId != null) {
      // DM: 핸드셰이크 미완료 또는 암호화 실패 시 전송 거부 (평문 전송 금지)
      if (!_encryption.isHandshakeComplete(toPeerId)) return false;
      final encrypted = await _encryption.encrypt(payload, toPeerId);
      if (encrypted == null) return false;
      encryptedPayload = encrypted;
    } else {
      // 채널: 키가 없으면 평문 전송 (공개 채널 허용)
      encryptedPayload =
          await _encryption.encryptForChannel(payload, channelId) ?? payload;
    }

    Uint8List? recipientId;
    if (toPeerId != null) {
      recipientId = Uint8List.fromList(hex.decode(toPeerId));
    }

    final packet = MeshPacket(
      type: MessageType.message,
      senderId: identity.myPeerIdBytes,
      recipientId: recipientId,
      payload: encryptedPayload,
    );

    await _broadcast(packet);
    // 연결된 피어가 없으면 전송 실패 (메시지가 아무에게도 전달되지 않음)
    return _deviceCharacteristics.isNotEmpty ||
        _peripheral.subscribedDevices.isNotEmpty;
  }

  /// 채널 알림 브로드캐스트
  Future<void> announceChannel(String channelId, {bool isProtected = false}) async {
    _log('announceChannel: $channelId (protected: $isProtected)');
    final payload = PayloadCodec.encodeChannelAnnounce(
      channelId: channelId,
      isProtected: isProtected,
    );
    final packet = MeshPacket(
      type: MessageType.channelAnnounce,
      senderId: IdentityService.instance.myPeerIdBytes,
      payload: payload,
    );
    await _broadcast(packet);
  }

  /// 존재 알림 브로드캐스트
  Future<void> announcePresence() async {
    _log('announcePresence — central: ${_deviceCharacteristics.length}, peripheral subs: ${_peripheral.subscribedDevices.length}');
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

    await _broadcast(packet);
  }

  // -- 스캔 --

  bool _isScanning = false;

  Future<void> _startScanning() async {
    if (_isScanning) { _log('_startScanning() skipped — already scanning'); return; }

    final serviceGuid = Guid(MeshConstants.serviceUuid);

    if (_scanSubscription == null) {
      _log('creating scan subscription');
      _scanSubscription = FlutterBluePlus.onScanResults.listen((results) {
        for (final result in results) {
          _handleDiscoveredDevice(result);
        }
      });
    }

    final mode = _connectedDevices.isEmpty
        ? AndroidScanMode.lowLatency
        : AndroidScanMode.lowPower;

    try {
      _isScanning = true;
      _log('startScan (mode: ${_connectedDevices.isEmpty ? "lowLatency" : "lowPower"})');
      await FlutterBluePlus.startScan(
        withServices: [serviceGuid],
        androidScanMode: mode,
        continuousUpdates: true,
      );
      _log('scan started successfully');
    } catch (e) {
      _isScanning = false;
      _log('startScan failed: $e');
    }
  }

  /// 스캔 강제 재시작 (포그라운드 복귀 시에만 호출)
  Future<void> _forceRestartScanning() async {
    _log('_forceRestartScanning()');
    _isScanning = false;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    await _startScanning();
  }

  /// 최대 동시 연결 수 (BLE 하드웨어 한계 고려)
  static const int _maxConnections = 7;

  void _handleDiscoveredDevice(ScanResult result) {
    final device = result.device;
    final rssi = result.rssi;
    final localName = result.advertisementData.advName;

    final myPeerId = IdentityService.instance.myPeerId;
    if (localName == myPeerId) return;
    if (localName.isEmpty) return;

    if (_connectedDevices.containsKey(localName)) {
      _peerRssi[localName] = rssi;
      return;
    }

    if (device.isConnected) return;
    if (_connectingPeers.contains(localName)) return;
    if (_connectedDevices.length + _connectingPeers.length >= _maxConnections) {
      _log('discovered $localName but at max connections');
      return;
    }

    _log('discovered peer: ${localName.substring(0, localName.length.clamp(0, 8))} rssi=$rssi — connecting');
    _connectingPeers.add(localName);
    _connectToDevice(device, localName, rssi);
  }

  Future<void> _connectToDevice(
      BluetoothDevice device, String advertisedPeerId, int rssi) async {
    final shortId = advertisedPeerId.substring(0, advertisedPeerId.length.clamp(0, 8));
    _log('connecting to $shortId...');
    final subs = <StreamSubscription>[];

    try {
      await device.connect(autoConnect: false, timeout: const Duration(seconds: 10));
      _log('connected to $shortId');

      try {
        await device.requestMtu(185);
      } catch (_) {}

      // 연결 상태 리스너를 서비스 탐색 전에 등록 (탐색 중 끊김 감지)
      subs.add(device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _handleDeviceDisconnected(device, advertisedPeerId);
        }
      }));

      final services = await device.discoverServices()
          .timeout(const Duration(seconds: 10));
      final meshService = services.firstWhere(
        (s) => s.uuid == Guid(MeshConstants.serviceUuid),
        orElse: () => throw Exception('메시 서비스를 찾을 수 없음'),
      );

      final characteristic = meshService.characteristics.firstWhere(
        (c) => c.uuid == Guid(MeshConstants.characteristicUuid),
        orElse: () => throw Exception('메시 특성을 찾을 수 없음'),
      );

      await characteristic.setNotifyValue(true)
          .timeout(const Duration(seconds: 5));

      subs.add(characteristic.onValueReceived.listen((data) {
        _handleReceivedData(Uint8List.fromList(data), device);
      }));

      if (advertisedPeerId.isNotEmpty) {
        _connectedDevices[advertisedPeerId] = device;
        _deviceCharacteristics[advertisedPeerId] = characteristic;
        _peerRssi[advertisedPeerId] = rssi;
      }

      _deviceSubscriptions[advertisedPeerId] = subs;
      _log('$shortId fully connected — sending announce');
      _sendAnnounce(characteristic);
    } catch (e) {
      _log('connect to $shortId failed: $e');
      for (final sub in subs) {
        sub.cancel();
      }
      _connectedDevices.remove(advertisedPeerId);
      _deviceCharacteristics.remove(advertisedPeerId);
      _peerRssi.remove(advertisedPeerId);
      _deviceSubscriptions.remove(advertisedPeerId);
      await device.disconnect().catchError((_) {});
    } finally {
      // FIX 1: 성공/실패 모두 연결 진행 중 상태 해제
      _connectingPeers.remove(advertisedPeerId);
    }
  }

  Future<void> _sendAnnounce(BluetoothCharacteristic characteristic) async {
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

    final signed = await _signPacket(packet);
    final data = signed.toBinaryData();
    if (data != null) {
      characteristic.write(data, withoutResponse: true);
    }
  }

  // -- 패킷 처리 --

  void _handleReceivedData(Uint8List data, BluetoothDevice device) {
    final packet = MeshPacket.fromBinaryData(data);
    if (packet == null) return;

    final sourcePeerId = hex.encode(packet.senderId);
    _processReceivedPacket(packet, sourcePeerId, device);
  }

  Future<void> _processReceivedPacket(
      MeshPacket packet, String sourcePeerId, BluetoothDevice? device) async {
    // 1단계: 블룸 필터로 빠른 중복 검사 (O(1))
    if (_dedup.isProcessed(packet.messageId)) return;
    // 즉시 등록 — Central/Peripheral 양쪽 경로로 동시 수신 시 중복 방지
    _dedup.markProcessed(packet.messageId);

    // 2단계: 속도 제한 (배터리 드레인 DoS 방지, 프로토콜 패킷 제외)
    if (packet.type == MessageType.message &&
        !_rateLimiter.allowMessage(sourcePeerId)) {
      return;
    }

    // 3단계: 서명 검증 (announce/keyExchange는 별도 처리)
    if (packet.type != MessageType.announce && packet.type != MessageType.keyExchange) {
      if (packet.signature == null) return; // 서명 없는 패킷 거부

      final peer = _activePeers[sourcePeerId];
      if (peer?.signingPublicKey != null) {
        final valid = await IdentityService.instance.verifySignature(
          signature: packet.signature!,
          data: packet.dataToSign,
          publicKey: peer!.signingPublicKey!,
        );
        if (!valid) return; // 서명 실패 — 패킷 드롭 (dedup 미등록)
      }
    }

    // announce 외 패킷은 서명 검증 통과 → lastSeen 갱신 안전
    if (packet.type != MessageType.announce) {
      _peerLastSeen[sourcePeerId] = DateTime.now();
    }

    switch (packet.type) {
      case MessageType.announce:
        _handleAnnounce(packet, sourcePeerId, device); // 내부에서 검증 후 lastSeen 갱신
      case MessageType.message:
        await _handleMessage(packet, sourcePeerId);
      case MessageType.keyExchange:
        await _handleKeyExchange(packet, sourcePeerId);
      case MessageType.leave:
        _handlePeerDisconnected(sourcePeerId);
      case MessageType.channelAnnounce:
        _handleChannelAnnounce(packet, sourcePeerId);
      default:
        break;
    }

    await _relay(packet, sourcePeerId);
  }

  Future<void> _handleAnnounce(
      MeshPacket packet, String peerId, BluetoothDevice? device) async {
    final announce = PayloadCodec.decodeAnnounce(packet.payload);
    if (announce == null) return;

    // announce 패킷 서명 검증 (공개키가 페이로드에 포함됨)
    if (packet.signature != null && announce.signingPublicKey.isNotEmpty) {
      final valid = await IdentityService.instance.verifySignature(
        signature: packet.signature!,
        data: packet.dataToSign,
        publicKey: announce.signingPublicKey,
      );
      if (!valid) return; // 서명 검증 실패 — announce 드롭
    }

    // 타임스탬프 검증
    final packetTime = packet.timestamp / 1000.0;
    final age =
        DateTime.now().millisecondsSinceEpoch / 1000.0 - packetTime;
    if (age < -MeshConstants.timestampFutureTolerance ||
        age >= MeshConstants.timestampMaxAge) {
      return;
    }

    // 검증 통과 후에만 lastSeen 갱신 (좀비 피어 방지)
    _peerLastSeen[peerId] = DateTime.now();

    if (device != null) {
      _connectedDevices[peerId] = device;
    }

    _handleNewPeer(
      peerId,
      nickname: announce.nickname,
      publicKey: announce.publicKey,
      signingPublicKey: announce.signingPublicKey,
      rssi: _peerRssi[peerId],
    );
  }

  Future<void> _handleMessage(MeshPacket packet, String peerId) async {
    final myPeerIdBytes = IdentityService.instance.myPeerIdBytes;
    if (packet.recipientId != null) {
      if (!_bytesEqual(packet.recipientId!, myPeerIdBytes)) return;
    }

    var decryptedPayload = packet.payload;
    if (_encryption.isHandshakeComplete(peerId)) {
      final plain = await _encryption.decrypt(packet.payload, peerId);
      if (plain != null) {
        decryptedPayload = plain;
      } else {
        // Noise decrypt failed — try channel decryption as fallback
        // (peer may have sent a channel message, not a DM)
        final channelResult =
            await _encryption.decryptFromAnyChannel(packet.payload);
        if (channelResult != null) {
          decryptedPayload = channelResult.plaintext;
        }
      }
    } else {
      final channelResult =
          await _encryption.decryptFromAnyChannel(packet.payload);
      if (channelResult != null) {
        decryptedPayload = channelResult.plaintext;
      }
    }

    final decoded = PayloadCodec.decodeTextMessage(decryptedPayload);
    if (decoded == null) return;

    final peer = _activePeers[peerId];
    final message = MeshMessage(
      channelId: decoded.channelId,
      senderId: peerId,
      senderNickname: peer?.nickname ?? '알 수 없음',
      content: decoded.text,
      deliveryStatus: DeliveryStatus.delivered,
    );
    delegate?.onMessageReceived(message);
  }

  Future<void> _handleKeyExchange(MeshPacket packet, String peerId) async {
    final response = await _encryption.processKeyExchange(packet.payload, peerId);
    if (response != null) {
      final responsePacket = MeshPacket(
        type: MessageType.keyExchange,
        senderId: IdentityService.instance.myPeerIdBytes,
        recipientId: Uint8List.fromList(hex.decode(peerId)),
        payload: response,
      );
      // 핸드셰이크 응답은 해당 피어에만 전송 (브로드캐스트 불필요)
      final signed = await _signPacket(responsePacket);
      final data = signed.toBinaryData();
      if (data != null) {
        final characteristic = _deviceCharacteristics[peerId];
        if (characteristic != null) {
          await characteristic.write(data, withoutResponse: true);
        } else {
          // Central 경로가 없으면 Peripheral 경로로 전송
          await _broadcast(signed);
        }
      }
    }
  }

  void _handleChannelAnnounce(MeshPacket packet, String peerId) {
    final decoded = PayloadCodec.decodeChannelAnnounce(packet.payload);
    if (decoded == null) return;
    _log('received channelAnnounce: ${decoded.channelId} from ${peerId.substring(0, peerId.length.clamp(0, 8))}');
    final channel = MeshChannel(
      id: decoded.channelId,
      type: ChannelType.userCreated,
      isPasswordProtected: decoded.isProtected,
      creatorId: peerId,
    );
    delegate?.onChannelAnnounced(channel);
  }

  // -- 피어 관리 --

  void _handleNewPeer(
    String peerId, {
    required String nickname,
    required Uint8List publicKey,
    required Uint8List signingPublicKey,
    int? rssi,
  }) {
    _log('new peer: $nickname (${peerId.substring(0, peerId.length.clamp(0, 8))}) rssi=$rssi');
    final peer = MeshPeer(
      id: peerId,
      nickname: nickname,
      publicKey: publicKey,
      signingPublicKey: signingPublicKey,
      rssi: rssi,
      lastSeen: DateTime.now(),
      isConnected: true,
    );

    _activePeers[peerId] = peer;
    _peerLastSeen[peerId] = DateTime.now();
    _peerDisconnectedAt.remove(peerId);

    _encryption.registerPeer(peerId, publicKey);

    // Noise XX handshake initiation (for DM encryption) — only one side
    // initiates, determined by lexicographic peer ID comparison.
    final myPeerId = IdentityService.instance.myPeerId;
    if (myPeerId.compareTo(peerId) < 0 &&
        !_encryption.isHandshakeComplete(peerId)) {
      () async {
        final handshakeMsg = await _encryption.initiateHandshake(peerId);
        if (handshakeMsg != null) {
          final packet = MeshPacket(
            type: MessageType.keyExchange,
            senderId: IdentityService.instance.myPeerIdBytes,
            recipientId: Uint8List.fromList(hex.decode(peerId)),
            payload: handshakeMsg,
          );
          await _broadcast(packet);
        }
      }();
    }

    delegate?.onPeerConnected(peer);
    delegate?.onPeerListUpdated(_activePeers.values.toList());
  }

  void _handlePeerDisconnected(String peerId) {
    _log('peer disconnected: ${peerId.substring(0, peerId.length.clamp(0, 8))}');
    final peer = _activePeers[peerId];
    if (peer != null) {
      peer.isConnected = false;
    }
    _peerDisconnectedAt[peerId] = DateTime.now();

    delegate?.onPeerDisconnected(peerId);
    delegate?.onPeerListUpdated(_activePeers.values.toList());
  }

  void _handleDeviceDisconnected(BluetoothDevice device, String peerId) {
    _log('device disconnected: ${peerId.substring(0, peerId.length.clamp(0, 8))} — cleaning up');
    // 스트림 구독 정리
    for (final sub in _deviceSubscriptions[peerId] ?? []) {
      sub.cancel();
    }
    _deviceSubscriptions.remove(peerId);
    _connectedDevices.remove(peerId);
    _deviceCharacteristics.remove(peerId);
    // _peerRssi는 재연결 시 필요하므로 유지 (session cleanup에서 최종 정리)
    if (peerId.isNotEmpty) {
      _handlePeerDisconnected(peerId);
    }

    // 지수 백오프 재연결 (2s → 5s → 10s → 30s, 최대 4회)
    if (_isRunning) {
      _reconnectWithBackoff(device, peerId, attempt: 0);
    }
  }

  void _reconnectWithBackoff(BluetoothDevice device, String peerId,
      {required int attempt}) {
    const delays = [2, 5, 10, 30];
    if (attempt >= delays.length || !_isRunning) return;
    if (_connectedDevices.containsKey(peerId)) return; // 이미 재연결됨

    // FIX 2: 동시 재연결 수 제한 — thundering herd 방지
    if (_connectingPeers.length >= 2) return;

    // FIX 2: 기존 타이머가 있으면 먼저 취소
    _reconnectTimers[peerId]?.cancel();

    final jitter = Random().nextInt(3); // 0-2초 지터로 동시 폭풍 분산
    final delay = delays[attempt] + jitter;

    // FIX 2: 타이머를 맵에 저장하여 stop() 시 일괄 취소 가능
    _reconnectTimers[peerId] = Timer(Duration(seconds: delay), () async {
      _reconnectTimers.remove(peerId);
      if (!_isRunning || _connectedDevices.containsKey(peerId)) return;
      try {
        // _connectToDevice가 connect + discoverServices + setup 전체 수행
        await _connectToDevice(device, peerId, _peerRssi[peerId] ?? -80);
      } catch (_) {
        _reconnectWithBackoff(device, peerId, attempt: attempt + 1);
      }
    });
  }

  void _cleanupStaleConnections() {
    final now = DateTime.now();
    _log('cleanup — peers: ${_activePeers.length}, connected: ${_connectedDevices.length}, scanning: $_isScanning');

    // 타임아웃된 피어 연결 해제
    final peersToDisconnect = <String>[];
    for (final entry in _peerLastSeen.entries) {
      if (_activePeers[entry.key]?.isConnected == true &&
          now.difference(entry.value).inSeconds >
              MeshConstants.connectionTimeoutSeconds) {
        peersToDisconnect.add(entry.key);
      }
    }
    for (final peerId in peersToDisconnect) {
      _log('evicting stale peer: ${peerId.substring(0, peerId.length.clamp(0, 8))}');
      _handlePeerDisconnected(peerId);
    }

    // 오래된 세션 정리
    final sessionsToCleanup = <String>[];
    for (final entry in _peerDisconnectedAt.entries) {
      if (now.difference(entry.value).inSeconds >
          MeshConstants.sessionCleanupTimeoutSeconds) {
        sessionsToCleanup.add(entry.key);
      }
    }
    for (final peerId in sessionsToCleanup) {
      _encryption.removeSession(peerId);
      _rateLimiter.removePeer(peerId);
      _activePeers.remove(peerId);
      _peerLastSeen.remove(peerId);
      _peerDisconnectedAt.remove(peerId);
      _peerRssi.remove(peerId);
      _deviceCharacteristics.remove(peerId);
      _connectedDevices.remove(peerId);
    }

    _encryption.cleanupStaleHandshakes();

    // 스캔이 죽었을 수 있으면 재시작 시도 (stopScan 루프 방지: _isScanning 체크됨)
    _startScanning();

    // 주기적 존재 알림 (피어 타임아웃 방지 — 30초마다 heartbeat)
    announcePresence();
  }

  // -- 브로드캐스트 & 릴레이 --

  Future<MeshPacket> _signPacket(MeshPacket packet) async {
    final signature = await IdentityService.instance.sign(packet.dataToSign);
    return packet.withSignature(signature);
  }

  Future<void> _broadcast(MeshPacket packet) async {
    final signed = await _signPacket(packet);
    final data = signed.toBinaryData();
    if (data == null) return;

    _dedup.markProcessed(signed.messageId);

    // FIX 4: 스냅샷 후 순회 — 반복 중 맵 변경으로 인한 ConcurrentModificationError 방지
    // Central 경로: 연결된 Peripheral에 write
    final centralEntries = _deviceCharacteristics.entries.toList();
    for (final entry in centralEntries) {
      try {
        await entry.value.write(data, withoutResponse: true);
      } catch (_) {
        // 스테일 특성 — 피어가 연결 해제됐을 수 있음
      }
    }

    // Peripheral 경로: 구독 중인 Central에 notify
    _peripheral.notifyAll(data);
  }

  Future<void> _relay(MeshPacket packet, String sourcePeerId) async {
    if (packet.ttl <= 0) return;
    if (!relayEnabled) return; // 릴레이 동의 확인
    if (!_rateLimiter.allowRelay()) return;

    final relayed = packet.decrementTtl();
    final data = relayed.toBinaryData();
    if (data == null) return;

    // FIX 4: 스냅샷 후 순회 — 반복 중 맵 변경으로 인한 ConcurrentModificationError 방지
    // Central 경로
    final relayEntries = _deviceCharacteristics.entries.toList();
    for (final entry in relayEntries) {
      if (entry.key != sourcePeerId) {
        try {
          await entry.value.write(data, withoutResponse: true);
        } catch (_) {
          // 스테일 특성 — 피어가 연결 해제됐을 수 있음
        }
      }
    }

    // Peripheral 경로 (발신자 제외 불가 — deviceId ≠ peerId)
    _peripheral.notifyAll(data);
  }

  // -- 어댑터 상태 --

  void _handleAdapterState(BluetoothAdapterState state) {
    _log('adapter state changed: $state');
    switch (state) {
      case BluetoothAdapterState.on:
        delegate?.onBluetoothStateChanged(BleMeshBluetoothState.authorized);
        if (_isRunning) {
          _isScanning = false;
          _log('BLE powered on — starting scan + advertising');
          _startScanning();
          try {
            _peripheral.startAdvertising();
          } catch (e) {
            _log('advertising on adapter-on failed: $e');
          }
        }
      case BluetoothAdapterState.off:
        _log('BLE powered off');
        _isScanning = false;
        delegate?.onBluetoothStateChanged(BleMeshBluetoothState.poweredOff);
      case BluetoothAdapterState.unauthorized:
        delegate?.onBluetoothStateChanged(BleMeshBluetoothState.denied);
      case BluetoothAdapterState.unavailable:
        delegate?.onBluetoothStateChanged(BleMeshBluetoothState.unsupported);
      default:
        delegate?.onBluetoothStateChanged(
            BleMeshBluetoothState.notDetermined);
    }
  }

  // -- Peripheral 데이터 수신 --

  void _handlePeripheralData(Uint8List data, String deviceId) {
    final packet = MeshPacket.fromBinaryData(data);
    if (packet == null) return;
    final sourcePeerId = hex.encode(packet.senderId);
    _processReceivedPacket(packet, sourcePeerId, null);
  }

  // -- 유틸리티 --

  bool _bytesEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
