import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:convert/convert.dart';

import '../../models/message.dart';
import '../../models/peer.dart';
import '../../models/channel.dart';
import '../../models/bluetooth_state.dart';
import '../constants.dart';
import '../protocol/fragmentation.dart';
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
/// - 메시 릴레이 (TTL + 중복 검출)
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

  /// Counts stop() calls. Receive work notes it before awaiting a signature
  /// check and gives up if it has changed afterwards, so nothing is
  /// delivered, relayed, tracked or put on a timer after a stop. A counter
  /// and not [_isRunning]: a stop followed by a start must not revive work
  /// from the session before.
  int _session = 0;

  /// signedIds already relayed. Separate from [_dedup] because that mark
  /// can be cleared again (a packet pushed out of the unverified hold may be
  /// held anew for delivery), while this one never is: a packet goes out on
  /// the air at most once, however often it comes back.
  final DeduplicationService _relayed = DeduplicationService();

  /// Receives every relayed packet and stands in for a connected link, so
  /// relaying can be tested without a radio.
  @visibleForTesting
  void Function(MeshPacket relayed)? debugRelaySink;

  /// Receives every frame this node originates through [_broadcast] and
  /// stands in for a link on the send side: it returns whether that link
  /// took the frame.
  @visibleForTesting
  bool Function(Uint8List frame)? debugSendSink;
  final EncryptionService _encryption = EncryptionService.instance;
  final RateLimiter _rateLimiter = RateLimiter.instance;
  final Map<String, List<StreamSubscription>> _deviceSubscriptions = {};

  /// FIX 1: 동시 연결 시도 중인 피어 집합 (중복 연결 경쟁 방지)
  final Set<String> _connectingPeers = {};

  /// FIX 2: 재연결 타이머 맵 (stop() 시 일괄 취소용)
  final Map<String, Timer> _reconnectTimers = {};

  /// Full peer ID -> link key (advertised name) of the direct GATT link.
  /// The advertised local name can be a truncated prefix of the peer ID
  /// (advertising payload limit), so the link maps are keyed by the name and
  /// this map resolves a peer ID to its link.
  final Map<String, String> _peerLinkKeys = {};

  /// Consecutive failed connect attempts per link key, and the earliest time
  /// the scan path may try that link again.
  final Map<String, int> _connectFailures = {};
  final Map<String, DateTime> _connectRetryAt = {};

  DateTime? _scanStartedAt;

  /// Signed packets whose signature could not be checked on arrival (the
  /// sender's key is not known yet, or the signature-check budget was used
  /// up), held until that sender's next announce arrives (then verified and
  /// delivered) or they age out. Bounded in total and per claimed sender
  /// (see _holdUnverified for who is dropped when it is full).
  final List<({MeshPacket packet, String senderId, DateTime receivedAt})>
      _unverifiedHold = [];
  static const int maxUnverifiedHold = 32;
  static const int maxHeldPerSender = 4;
  static const int _unverifiedHoldSeconds = 120;

  /// Fragment sets still being collected (see fragmentation.dart). Swept by
  /// the cleanup timer and emptied on stop().
  final Reassembler _reassembler = Reassembler();

  @visibleForTesting
  int get debugPendingFragmentSets => _reassembler.pendingSets;

  /// Fragment sets (sender ID + set id) whose packet is already here,
  /// received whole or reassembled. Their fragments are relayed but not
  /// collected again.
  final DeduplicationService _doneSets = DeduplicationService();

  /// Pending fallback handshake per peer whose ID sorts below ours (see
  /// _handleNewPeer). Cancelled when the peer is removed and on stop().
  final Map<String, Timer> _handshakeFallbackTimers = {};

  /// How long the higher-ID side waits for the lower-ID side to complete a
  /// DM handshake before initiating one itself.
  @visibleForTesting
  static Duration handshakeFallbackDelay = const Duration(seconds: 20);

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
      (_) {
        try {
          _cleanupStaleConnections();
        } catch (e) {
          _log('cleanup failed: $e');
        }
      },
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
    // With the adapter off there is nothing to restart, and asking the
    // platform to advertise makes Android pop its "turn on Bluetooth" dialog
    // on every resume. The adapter-on handler restarts both.
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      _log('restartScanning() skipped — adapter not on');
      return;
    }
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
    // Invalidates receive work that is waiting on a signature check; see
    // [_session]. Before the early return so it holds for any stop() call.
    _session++;
    _reassembler.clear();
    if (!_isRunning) return;
    _isRunning = false;
    _isScanning = false;
    _scanStartedAt = null;

    _cleanupTimer?.cancel();
    _cleanupTimer = null;

    // FIX 5: 대기 중인 재연결 타이머 취소 및 연결 진행 중 상태 초기화
    for (final t in _reconnectTimers.values) {
      t.cancel();
    }
    _reconnectTimers.clear();
    for (final t in _handshakeFallbackTimers.values) {
      t.cancel();
    }
    _handshakeFallbackTimers.clear();
    _connectFailures.clear();
    _connectRetryAt.clear();

    await _scanSubscription?.cancel();
    _scanSubscription = null;

    await _adapterStateSubscription?.cancel();
    _adapterStateSubscription = null;

    // Each step is isolated: a platform error (e.g. adapter already off) must
    // not leave the remaining links and subscriptions alive.
    try {
      await FlutterBluePlus.stopScan();
    } catch (e) {
      _log('stopScan failed: $e');
    }
    try {
      await _peripheral.stopAdvertising();
    } catch (e) {
      _log('stopAdvertising failed: $e');
    }

    final subs = _deviceSubscriptions.values.expand((s) => s).toList();
    _deviceSubscriptions.clear();
    for (final sub in subs) {
      await sub.cancel();
    }

    final devices = _connectedDevices.values.toSet();
    _connectedDevices.clear();
    _deviceCharacteristics.clear();
    _peerLinkKeys.clear();
    _unverifiedHold.clear();
    for (final device in devices) {
      try {
        await device.disconnect();
      } catch (e) {
        _log('disconnect failed: $e');
      }
    }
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

    // 어떤 링크로도 나가지 못했으면 전송 실패 (연결 없음, 또는 MTU 초과 등으로
    // 모든 write 가 거부된 경우)
    return _broadcast(packet);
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
    if (!hasAnyConnectedPeer) return; // nobody to hear it — skip the signing work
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
    if (!_isRunning) return;
    if (_isScanning) { _log('_startScanning() skipped — already scanning'); return; }

    final serviceGuid = Guid(MeshConstants.serviceUuid);

    if (_scanSubscription == null) {
      _log('creating scan subscription');
      _scanSubscription = FlutterBluePlus.onScanResults.listen((results) {
        for (final result in results) {
          _handleDiscoveredDevice(result);
        }
      }, onError: (Object e) {
        // The plugin stops the scan itself when the platform reports a scan
        // failure; the next heartbeat notices and restarts it.
        _log('scan error: $e');
      });
    }

    final mode = _connectedDevices.isEmpty
        ? AndroidScanMode.lowLatency
        : AndroidScanMode.lowPower;

    try {
      _isScanning = true;
      _scanStartedAt = DateTime.now();
      _log('startScan (mode: ${_connectedDevices.isEmpty ? "lowLatency" : "lowPower"})');
      await FlutterBluePlus.startScan(
        withServices: [serviceGuid],
        androidScanMode: mode,
        continuousUpdates: true,
      );
      _log('scan started successfully');
    } catch (e) {
      _isScanning = false;
      _scanStartedAt = null;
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

  /// Heartbeat scan check. Restarts the scan when it died underneath us
  /// (platform scan failure makes the plugin stop it without telling us) and,
  /// on Android, before the OS downgrades a scan running for 30 minutes to
  /// opportunistic mode, which silently ends discovery.
  void _ensureScanning() {
    if (!_isRunning) return;
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) return;
    final startedAt = _scanStartedAt;
    if (_isScanning && startedAt != null) {
      final age = DateTime.now().difference(startedAt);
      if (!FlutterBluePlus.isScanningNow && age.inSeconds >= 5) {
        _log('scan stopped unexpectedly — restarting');
        _isScanning = false;
      } else if (Platform.isAndroid &&
          age.inSeconds >= MeshConstants.androidScanRefreshSeconds) {
        _log('refreshing long-running scan');
        _forceRestartScanning();
        return;
      }
    }
    _startScanning();
  }

  /// 최대 동시 연결 수 (BLE 하드웨어 한계 고려)
  static const int _maxConnections = 7;

  void _handleDiscoveredDevice(ScanResult result) {
    // onScanResults delivers every device seen since the scan started, not
    // just the one that advertised. Ignore entries that have not advertised
    // recently, otherwise peers that left get a connect attempt per update.
    if (DateTime.now().difference(result.timeStamp).inSeconds >
        MeshConstants.scanResultFreshSeconds) {
      return;
    }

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
    final retryAt = _connectRetryAt[localName];
    if (retryAt != null && DateTime.now().isBefore(retryAt)) return;
    if (_connectedDevices.length + _connectingPeers.length >= _maxConnections) {
      return;
    }

    _log('discovered peer: ${localName.substring(0, localName.length.clamp(0, 8))} rssi=$rssi — connecting');
    _connectToDevice(device, localName, rssi);
  }

  /// Delay before retry number [attempt] (0-based) of a failed connection:
  /// 2s, 5s, 10s, 30s, then 60s. Shared by the reconnect timer and the scan
  /// path so a peer that advertises but refuses connections (e.g. it is at
  /// its own connection limit) is not hammered on every advertisement.
  static int connectBackoffSeconds(int attempt) {
    const delays = [2, 5, 10, 30];
    if (attempt < 0) return delays.first;
    return attempt < delays.length ? delays[attempt] : 60;
  }

  /// Connects and sets up the mesh characteristic. Returns true once the link
  /// is registered. [advertisedPeerId] is the link key (advertised name).
  Future<bool> _connectToDevice(
      BluetoothDevice device, String advertisedPeerId, int rssi) async {
    // One attempt per link at a time: the scan path and the reconnect timer
    // can both target the same peer, and a second concurrent setup would
    // subscribe twice and leak the first set of subscriptions.
    if (!_isRunning ||
        advertisedPeerId.isEmpty ||
        _connectedDevices.containsKey(advertisedPeerId) ||
        !_connectingPeers.add(advertisedPeerId)) {
      return false;
    }

    final shortId = advertisedPeerId.substring(0, advertisedPeerId.length.clamp(0, 8));
    _log('connecting to $shortId...');
    final subs = <StreamSubscription>[];

    try {
      // MTU: connect() already negotiates up to 512 on Android and iOS
      // negotiates on its own, so no separate requestMtu round is needed.
      await device.connect(autoConnect: false, timeout: const Duration(seconds: 10));
      _log('connected to $shortId');
      if (!_isRunning) throw StateError('service stopped');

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

      // stop() or a disconnect may have happened while we were awaiting;
      // registering now would leave a dead link in the maps forever.
      if (!_isRunning) throw StateError('service stopped');
      if (device.isDisconnected) throw StateError('disconnected during setup');

      subs.add(characteristic.onValueReceived.listen((data) {
        _handleReceivedData(Uint8List.fromList(data), advertisedPeerId);
      }));

      _connectedDevices[advertisedPeerId] = device;
      _deviceCharacteristics[advertisedPeerId] = characteristic;
      _peerRssi[advertisedPeerId] = rssi;
      _deviceSubscriptions[advertisedPeerId] = subs;
      _connectFailures.remove(advertisedPeerId);
      _connectRetryAt.remove(advertisedPeerId);
      _reconnectTimers.remove(advertisedPeerId)?.cancel();
      _log('$shortId fully connected — sending announce');
      await _sendAnnounce(characteristic);
      return true;
    } catch (e) {
      _log('connect to $shortId failed: $e');
      for (final sub in subs) {
        sub.cancel();
      }
      _connectedDevices.remove(advertisedPeerId);
      _deviceCharacteristics.remove(advertisedPeerId);
      _peerRssi.remove(advertisedPeerId);
      _deviceSubscriptions.remove(advertisedPeerId);
      final failures = (_connectFailures[advertisedPeerId] ?? 0) + 1;
      _connectFailures[advertisedPeerId] = failures;
      _connectRetryAt[advertisedPeerId] = DateTime.now()
          .add(Duration(seconds: connectBackoffSeconds(failures - 1)));
      try {
        await device.disconnect();
      } catch (_) {}
      return false;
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

    try {
      final signed = await _signPacket(packet);
      final data = signed.toBinaryData();
      if (data == null) return;
      // Our own announce can be relayed back to us by this neighbor.
      _dedup.markProcessed(signed.messageId);
      await characteristic.write(data, withoutResponse: true);
    } catch (e) {
      // The link may have dropped between setup and this write.
      _log('initial announce failed: $e');
    }
  }

  // -- 패킷 처리 --

  void _handleReceivedData(Uint8List data, String viaLink) {
    _handleIncoming(data, viaLink, 'c:$viaLink');
  }

  /// Entry point for bytes from either role. [viaLink] is the link key of the
  /// Central connection the packet arrived on, or null for the Peripheral
  /// path. [arrival] names the physical link in either role ('c:' + link key
  /// or 'p:' + device id); unlike the sender ID inside the packet it cannot
  /// be forged, so the signature-check budget is charged to it.
  /// Input is untrusted: nothing in here may throw to the caller.
  void _handleIncoming(Uint8List data, String? viaLink, String arrival) {
    if (!_isRunning) return;
    try {
      final packet = MeshPacket.fromBinaryData(data);
      if (packet == null) return;
      final sourcePeerId = hex.encode(packet.senderId);
      _processReceivedPacket(packet, sourcePeerId, viaLink, arrival)
          .catchError((Object e) {
        _log('packet processing failed: $e');
      });
    } catch (e) {
      _log('malformed packet dropped: $e');
    }
  }

  /// Runs one packet through the receive pipeline as if it had arrived on
  /// [viaLink] (null = Peripheral path). Test hook; needs no radio.
  @visibleForTesting
  Future<void> debugProcessPacket(MeshPacket packet, {String? viaLink}) =>
      _processReceivedPacket(packet, hex.encode(packet.senderId), viaLink,
          viaLink == null ? 'p:test' : 'c:$viaLink');

  Future<void> _processReceivedPacket(MeshPacket packet, String sourcePeerId,
      String? viaLink, String arrival) async {
    // Our own packets come back when a neighbor relays them (the Peripheral
    // path cannot exclude the origin). Never process or re-relay them; a
    // looped-back announce would otherwise list this device as its own peer.
    if (sourcePeerId == IdentityService.instance.myPeerId) return;
    final session = _session;

    // Step 1: replay window. Dedup forgets ids after its retention time, so
    // a signed packet older than that could be replayed and delivered again.
    // Relays keep the original (signed) timestamp, so the sender's clock is
    // what is compared here. Announces apply their own, tighter window.
    // A fragment carries the timestamp of the packet it is a piece of.
    final isFragment = Fragmentation.isFragment(packet.type);
    if (isFragment || _isRateLimited(packet.type)) {
      final ageMs = DateTime.now().millisecondsSinceEpoch - packet.timestamp;
      if (ageMs > MeshConstants.messageExpirySeconds * 1000 ||
          ageMs < -MeshConstants.timestampFutureTolerance * 1000) {
        return;
      }
    }

    // Step 2: duplicate check on two ids.
    // - signedId names these exact signed bytes. It is marked right here,
    //   synchronously before any await, so the same packet arriving on the
    //   Central and Peripheral paths at once is processed (and relayed) once.
    // - messageId does not cover the signature, so anyone can produce a
    //   packet with a given messageId. It is marked only once a signature
    //   has verified (_claimVerified); an unverified or forged copy can
    //   therefore never make the genuine packet look like a duplicate.
    if (_dedup.isProcessed(packet.signedId) ||
        _dedup.isProcessed(packet.messageId)) {
      return;
    }
    _dedup.markProcessed(packet.signedId);
    if (!isFragment) {
      final setKey = Fragmentation.setKeyOf(packet);
      if (setKey != null) _doneSets.markProcessed(setKey);
    }

    // Step 3: drop content from a sender that is blacklisted for flooding.
    // Only verified packets are counted toward that limit (_claimVerified):
    // the sender ID here is still unauthenticated, and counting it would let
    // anyone silence a real peer by forging its ID. Handshake, announce and
    // leave packets are exempt.
    if ((isFragment || _isRateLimited(packet.type)) &&
        _rateLimiter.isBlacklisted(sourcePeerId)) {
      return;
    }

    switch (packet.type) {
      case MessageType.announce:
        // Self-verifying (carries its own key). Rejected announces are not
        // relayed.
        if (!await _handleAnnounce(packet, sourcePeerId, viaLink, arrival)) {
          return;
        }
      case MessageType.keyExchange:
        // Authenticated by the Noise handshake itself.
        await _handleKeyExchange(packet, sourcePeerId);
      case MessageType.fragmentStart:
      case MessageType.fragmentContinue:
      case MessageType.fragmentEnd:
        // Rejected fragments are not relayed.
        if (!await _handleFragment(packet, sourcePeerId, viaLink, arrival)) {
          return;
        }
      default:
        // Everything else must be signed by a key we learned from the
        // sender's announce.
        if (packet.signature == null) return; // 서명 없는 패킷 거부

        final signingKey = _activePeers[sourcePeerId]?.signingPublicKey;
        if (signingKey == null || !_rateLimiter.allowVerification(arrival)) {
          // The signature cannot be checked right now: either the sender's
          // key is not known yet, or the signature-check budget of the link
          // it arrived on is used up (forged packets cost a check each, so
          // the checks run on a budget). Never deliver unverified
          // content, and do not drop it either: hold it until the sender's
          // next announce, which verifies and delivers it. It is still
          // relayed below so multi-hop delivery keeps working (other peers
          // verify it themselves).
          _holdUnverified(packet, sourcePeerId);
        } else {
          final valid = await IdentityService.instance.verifySignature(
            signature: packet.signature!,
            data: packet.dataToSign,
            publicKey: signingKey,
          );
          if (session != _session) return;
          if (!valid || !_claimVerified(packet, sourcePeerId)) return;
          await _deliverVerified(packet, sourcePeerId);
        }
    }

    if (session != _session) return;
    await _relay(packet, sourcePeerId, viaLink);
  }

  /// Handles one fragment. Returns true when it is well-formed and may be
  /// relayed, whether or not it completed a set here.
  ///
  /// Every fragment is signed by the origin (v1.0.1 relays drop unsigned
  /// packets), so one without a signature is never genuine. The signature
  /// is not checked on arrival: a long message is some twenty fragments, and
  /// a check for each would drain the arrival link's budget and get that
  /// neighbor's other traffic held. It is checked only when the fragment
  /// differs from one already stored for the same index, which happens only
  /// under forgery, to settle which is genuine (see fragmentation.dart).
  /// Nothing is delivered on the strength of a fragment: the reassembled
  /// packet carries its own signature and goes through the whole pipeline
  /// (dedup, verification or the hold, delivery).
  Future<bool> _handleFragment(MeshPacket packet, String sourcePeerId,
      String? viaLink, String arrival) async {
    final fragment = Fragment.parse(packet);
    if (fragment == null || packet.signature == null) return false;
    final setKey = '$sourcePeerId:${fragment.setId}';
    if (_doneSets.isProcessed(setKey)) return true;
    final session = _session;

    var verified = false;
    final signingKey = _activePeers[sourcePeerId]?.signingPublicKey;
    if (signingKey != null &&
        _reassembler.conflicts(fragment, sourcePeerId) &&
        _rateLimiter.allowVerification(arrival)) {
      final valid = await IdentityService.instance.verifySignature(
        signature: packet.signature!,
        data: packet.dataToSign,
        publicKey: signingKey,
      );
      if (session != _session || !valid) return false;
      if (_doneSets.isProcessed(setKey)) return true; // completed meanwhile
      verified = true;
    }

    final bytes = _reassembler.add(fragment, sourcePeerId, arrival,
        verified: verified);
    if (bytes == null) return true;
    _doneSets.markProcessed(setKey);
    // A set carries one packet of its own sender, and never a fragment.
    final inner = MeshPacket.fromBinaryData(bytes);
    if (inner != null &&
        !Fragmentation.isFragment(inner.type) &&
        _bytesEqual(inner.senderId, packet.senderId)) {
      // The pipeline also relays it whole, once. Links that cannot carry
      // it refuse the write (it is over their MTU) and peers behind them
      // rely on the fragments, but a v1.0.1 peer on a large-MTU link can
      // only read this form, and a whole copy arriving here later would be
      // dropped as a duplicate instead of being passed on. The inner bytes
      // still carry the origin's TTL; the hops the fragments used count.
      await _processReceivedPacket(inner.withTtl(min(inner.ttl, packet.ttl)),
          sourcePeerId, viaLink, arrival);
    }
    return session == _session;
  }

  static bool _isRateLimited(MessageType type) =>
      type == MessageType.message || type == MessageType.channelAnnounce;

  /// Records that [packet] from [senderId] passed signature verification.
  /// Returns false, and the caller must not deliver or relay it, if
  /// - another verified packet with the same message id was already handled
  ///   (the same content under a second valid signature), or
  /// - the sender is over its rate limit (battery-drain DoS).
  /// No await between the checks and the mark.
  bool _claimVerified(MeshPacket packet, String senderId) {
    if (_dedup.isProcessed(packet.messageId)) return false;
    if (_isRateLimited(packet.type) && !_rateLimiter.allowMessage(senderId)) {
      return false;
    }
    _dedup.markProcessed(packet.messageId);
    return true;
  }

  /// Local handling of a packet whose signature has been verified against
  /// the sender's known key.
  Future<void> _deliverVerified(MeshPacket packet, String sourcePeerId) async {
    if (_activePeers.containsKey(sourcePeerId)) {
      _peerLastSeen[sourcePeerId] = DateTime.now();
    }
    switch (packet.type) {
      case MessageType.message:
        await _handleMessage(packet, sourcePeerId);
      case MessageType.leave:
        _handlePeerDisconnected(sourcePeerId);
      case MessageType.channelAnnounce:
        _handleChannelAnnounce(packet, sourcePeerId);
      default:
        break;
    }
  }

  void _holdUnverified(MeshPacket packet, String senderId) {
    // Only content worth delivering later; a leave from an unknown peer is
    // meaningless.
    if (packet.type != MessageType.message &&
        packet.type != MessageType.channelAnnounce) {
      return;
    }
    // Make room. The list is oldest first. A sender at its own cap loses
    // its oldest entry; otherwise, when the hold is full, the sender holding
    // the most loses its oldest (ties go to the oldest entry). Either way a
    // sender flooding the hold pushes out its own packets first, not the
    // single packet of a quiet one.
    final perSender = <String, int>{};
    for (final h in _unverifiedHold) {
      perSender[h.senderId] = (perSender[h.senderId] ?? 0) + 1;
    }
    String? evictFrom;
    if ((perSender[senderId] ?? 0) >= maxHeldPerSender) {
      evictFrom = senderId;
    } else if (_unverifiedHold.length >= maxUnverifiedHold) {
      final most = perSender.values.reduce(max);
      evictFrom =
          _unverifiedHold.firstWhere((h) => perSender[h.senderId] == most).senderId;
    }
    if (evictFrom != null) {
      final index =
          _unverifiedHold.indexWhere((h) => h.senderId == evictFrom);
      _forgetHeld(_unverifiedHold.removeAt(index).packet);
    }
    _unverifiedHold.add(
        (packet: packet, senderId: senderId, receivedAt: DateTime.now()));
  }

  /// A held packet is given up on without ever being verified. Clear its
  /// dedup mark so the same bytes arriving again (another relay's copy) get
  /// a new chance; otherwise a flood that fills the hold would make every
  /// packet it pushes out undeliverable for the whole dedup retention.
  /// A re-received copy is not relayed again (see [_relayed]).
  void _forgetHeld(MeshPacket packet) {
    _dedup.unmarkProcessed(packet.signedId);
    final setKey = Fragmentation.setKeyOf(packet);
    if (setKey != null) _doneSets.unmarkProcessed(setKey);
  }

  /// Verifies and delivers held packets from [peerId] once its key is known.
  Future<void> _releaseHeld(String peerId, Uint8List signingKey) async {
    if (_unverifiedHold.isEmpty) return;
    final held =
        _unverifiedHold.where((h) => h.senderId == peerId).toList();
    if (held.isEmpty) return;
    _unverifiedHold.removeWhere((h) => h.senderId == peerId);
    final session = _session;
    for (final h in held) {
      try {
        final valid = await IdentityService.instance.verifySignature(
          signature: h.packet.signature!,
          data: h.packet.dataToSign,
          publicKey: signingKey,
        );
        if (session != _session) return;
        if (valid && _claimVerified(h.packet, peerId)) {
          await _deliverVerified(h.packet, peerId);
        }
      } catch (e) {
        _log('held packet from ${peerId.substring(0, peerId.length.clamp(0, 8))} dropped: $e');
      }
    }
  }

  /// Returns true when the announce was accepted (and may be relayed).
  Future<bool> _handleAnnounce(MeshPacket packet, String peerId,
      String? viaLink, String arrival) async {
    final announce = PayloadCodec.decodeAnnounce(packet.payload);
    if (announce == null) return false;
    final session = _session;

    // 타임스탬프 검증
    final packetTime = packet.timestamp / 1000.0;
    final age =
        DateTime.now().millisecondsSinceEpoch / 1000.0 - packetTime;
    if (age < -MeshConstants.timestampFutureTolerance ||
        age >= MeshConstants.timestampMaxAge) {
      return false;
    }

    // announce 패킷 서명 검증 (공개키가 페이로드에 포함됨).
    // An unsigned announce is rejected: every shipped build signs it, and
    // accepting one lets anyone replace a peer's keys.
    if (packet.signature == null) return false;

    // Key pinning: a self-signed announce only proves possession of the key
    // it carries. While a peer is tracked, an announce for the same ID with
    // a different signing key is an impersonation attempt (or an ID
    // collision) and must not replace the keys we verify against.
    // Checked before the signature (it is free, so such announces cost no
    // signature check) and again after it, because the peer may have been
    // registered while the check was awaited.
    bool keyMismatch() {
      final pinnedKey = _activePeers[peerId]?.signingPublicKey;
      return pinnedKey != null &&
          !_bytesEqual(pinnedKey, announce.signingPublicKey);
    }

    if (keyMismatch()) {
      _log('announce for ${peerId.substring(0, peerId.length.clamp(0, 8))} with a different key — dropped');
      return false;
    }
    // Announce signature checks count against the arrival link's budget
    // like content, or an announce flood would get around the CPU bound.
    // A known peer's announce gets no exemption: its key is public, so a
    // forgery can carry it too and nothing tells them apart before the
    // check. There is nowhere to hold an announce, so one over budget is
    // dropped; its dedup mark is cleared so a copy received later (or over
    // another link) is looked at again.
    if (!_rateLimiter.allowVerification(arrival)) {
      _forgetHeld(packet);
      return false;
    }
    final valid = await IdentityService.instance.verifySignature(
      signature: packet.signature!,
      data: packet.dataToSign,
      publicKey: announce.signingPublicKey,
    );
    if (session != _session) return false; // stopped while verifying
    if (!valid || keyMismatch()) return false; // 서명 검증 실패 — announce 드롭

    // The static (Noise) key is pinned by the crypto layer the same way.
    // Check it before anything is updated, so the key shown on the peer and
    // the key the handshake is checked against cannot drift apart.
    if (!_encryption.registerPeer(peerId, announce.publicKey)) {
      _log('announce for ${peerId.substring(0, peerId.length.clamp(0, 8))} with a different static key — dropped');
      return false;
    }
    if (!_claimVerified(packet, peerId)) return false;

    // Bind the peer ID to the link it arrived on only for the neighbor's own
    // announce. Relayed announces arrive on the same link but describe peers
    // further away; binding those made every mesh peer count as a direct
    // connection (exhausting the connection limit) and blocked connecting to
    // them directly later.
    if (viaLink != null &&
        viaLink.isNotEmpty &&
        peerId.startsWith(viaLink) &&
        _connectedDevices.containsKey(viaLink)) {
      _peerLinkKeys[peerId] = viaLink;
    }

    _handleNewPeer(
      peerId,
      nickname: announce.nickname,
      publicKey: announce.publicKey,
      signingPublicKey: announce.signingPublicKey,
      rssi: _peerRssi[_peerLinkKeys[peerId] ?? peerId],
    );
    await _releaseHeld(peerId, announce.signingPublicKey);
    return true;
  }

  Future<void> _handleMessage(MeshPacket packet, String peerId) async {
    final myPeerIdBytes = IdentityService.instance.myPeerIdBytes;
    if (packet.recipientId != null) {
      if (!_bytesEqual(packet.recipientId!, myPeerIdBytes)) return;
    }

    var decryptedPayload = packet.payload;
    String? keyChannelId;
    if (packet.recipientId != null) {
      // DM: always Noise-encrypted by the sender. Never fall back to treating
      // the payload as plaintext or channel ciphertext.
      final plain = await _encryption.decrypt(packet.payload, peerId);
      if (plain == null) return;
      decryptedPayload = plain;
    } else {
      // Channel message: AES-GCM if we hold the channel key, else plaintext.
      final channelResult =
          await _encryption.decryptFromAnyChannel(packet.payload);
      if (channelResult != null) {
        decryptedPayload = channelResult.plaintext;
        keyChannelId = channelResult.channelId;
      }
    }

    final decoded = PayloadCodec.decodeTextMessage(decryptedPayload);
    if (decoded == null) return;
    // A DM channel ID on a packet with no recipient is a plaintext broadcast
    // posing as a DM; MeshManager files messages by channel ID.
    if (packet.recipientId == null && decoded.channelId.startsWith('@')) return;
    if (packet.recipientId == null) {
      // The channel named inside the payload must be the one whose key
      // decrypted it. Otherwise a member of one protected channel could post
      // into any other channel, and a plaintext packet could post into a
      // protected channel without knowing its password.
      if (keyChannelId != null
          ? decoded.channelId != keyChannelId
          : _encryption.hasChannelKey(decoded.channelId)) {
        return;
      }
    }

    // No nickname (none announced, or the peer is gone by now): label the
    // sender by its short peer ID, which needs no translation.
    final nickname = _activePeers[peerId]?.nickname ?? '';
    final message = MeshMessage(
      channelId: decoded.channelId,
      senderId: peerId,
      senderNickname: nickname.isNotEmpty
          ? nickname
          : peerId.substring(0, peerId.length.clamp(0, 8)),
      content: decoded.text,
      deliveryStatus: DeliveryStatus.delivered,
    );
    delegate?.onMessageReceived(message);
  }

  Future<void> _handleKeyExchange(MeshPacket packet, String peerId) async {
    // Handshake messages are broadcast/relayed across the mesh, so every
    // neighbor sees the ones meant for other peers. Feeding those into our own
    // Noise state for the sender corrupts the real handshake with that sender.
    final recipient = packet.recipientId;
    if (recipient == null ||
        !_bytesEqual(recipient, IdentityService.instance.myPeerIdBytes)) {
      return;
    }

    Uint8List? response;
    try {
      response = await _encryption.processKeyExchange(packet.payload, peerId);
    } catch (e) {
      // Malformed or out-of-order handshake message from the peer.
      _log('key exchange with ${peerId.substring(0, peerId.length.clamp(0, 8))} failed: $e');
      return;
    }
    if (response != null) {
      final responsePacket = MeshPacket(
        type: MessageType.keyExchange,
        senderId: IdentityService.instance.myPeerIdBytes,
        recipientId: Uint8List.fromList(hex.decode(peerId)),
        payload: response,
      );
      // 핸드셰이크 응답은 해당 피어에만 전송 (브로드캐스트 불필요)
      final characteristic =
          _deviceCharacteristics[_peerLinkKeys[peerId] ?? peerId];
      if (characteristic != null) {
        final signed = await _signPacket(responsePacket);
        final data = signed.toBinaryData();
        if (data == null) return;
        _dedup.markProcessed(signed.messageId);
        try {
          await characteristic.write(data, withoutResponse: true);
          return;
        } catch (e) {
          _log('direct key exchange write failed: $e — broadcasting');
        }
      }
      // Central 경로가 없거나 실패하면 전체 경로로 전송
      await _broadcast(responsePacket);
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

    // Noise XX handshake initiation (for DM encryption). The lower peer ID
    // initiates right away. The higher one waits: it steps in only if no
    // session has completed after handshakeFallbackDelay, which covers a
    // lost message 3 and a restart on this side (the lower side still holds
    // its old session and has no reason to initiate again). If both sides
    // end up initiating, EncryptionService lets the lower ID win.
    if (!_encryption.isHandshakeComplete(peerId)) {
      if (IdentityService.instance.myPeerId.compareTo(peerId) < 0) {
        _initiateHandshake(peerId);
      } else {
        _handshakeFallbackTimers[peerId] ??=
            Timer(handshakeFallbackDelay, () {
          _handshakeFallbackTimers.remove(peerId);
          if (_activePeers[peerId]?.isConnected == true &&
              !_encryption.isHandshakeComplete(peerId)) {
            _initiateHandshake(peerId);
          }
        });
      }
    }

    delegate?.onPeerConnected(peer);
    delegate?.onPeerListUpdated(_activePeers.values.toList());
  }

  Future<void> _initiateHandshake(String peerId) async {
    try {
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
    } catch (e) {
      _log('handshake initiation failed: $e');
    }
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

  void _handleDeviceDisconnected(BluetoothDevice device, String linkKey) {
    _log('device disconnected: ${linkKey.substring(0, linkKey.length.clamp(0, 8))} — cleaning up');
    // 스트림 구독 정리
    for (final sub in _deviceSubscriptions[linkKey] ?? const <StreamSubscription>[]) {
      sub.cancel();
    }
    _deviceSubscriptions.remove(linkKey);
    _connectedDevices.remove(linkKey);
    _deviceCharacteristics.remove(linkKey);
    // _peerRssi는 재연결 시 필요하므로 유지 (session cleanup에서 최종 정리)

    // Resolve the peers bound to this link; the link key itself is only the
    // advertised name and may be a prefix of the real peer ID.
    final peerIds = <String>{
      for (final e in _peerLinkKeys.entries)
        if (e.value == linkKey) e.key,
    };
    _peerLinkKeys.removeWhere((_, link) => link == linkKey);
    if (peerIds.isEmpty && _activePeers.containsKey(linkKey)) {
      peerIds.add(linkKey);
    }
    for (final peerId in peerIds) {
      if (_activePeers[peerId]?.isConnected == true) {
        _handlePeerDisconnected(peerId);
      }
    }

    // 지수 백오프 재연결 (2s → 5s → 10s → 30s, 최대 4회)
    if (_isRunning) {
      _reconnectWithBackoff(device, linkKey, attempt: 0);
    }
  }

  void _reconnectWithBackoff(BluetoothDevice device, String peerId,
      {required int attempt}) {
    const maxAttempts = 4;
    if (attempt >= maxAttempts || !_isRunning) return;
    if (_connectedDevices.containsKey(peerId)) return; // 이미 재연결됨
    // The adapter is off: every link drops at once and no attempt can succeed.
    // Scanning rediscovers the peers once the adapter is back.
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) return;

    // FIX 2: 동시 재연결 수 제한 — thundering herd 방지
    if (_connectingPeers.length >= 2) return;

    // FIX 2: 기존 타이머가 있으면 먼저 취소
    _reconnectTimers[peerId]?.cancel();

    final jitter = Random().nextInt(3); // 0-2초 지터로 동시 폭풍 분산
    final delay = connectBackoffSeconds(attempt) + jitter;

    // FIX 2: 타이머를 맵에 저장하여 stop() 시 일괄 취소 가능
    _reconnectTimers[peerId] = Timer(Duration(seconds: delay), () async {
      _reconnectTimers.remove(peerId);
      if (!_isRunning || _connectedDevices.containsKey(peerId)) return;
      // _connectToDevice가 connect + discoverServices + setup 전체 수행.
      // It reports failure by return value (it never throws), so the next
      // backoff step has to be scheduled from the result.
      final connected =
          await _connectToDevice(device, peerId, _peerRssi[peerId] ?? -80);
      if (!connected) {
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
      _handshakeFallbackTimers.remove(peerId)?.cancel();
      _rateLimiter.removePeer(peerId);
      _activePeers.remove(peerId);
      _peerLastSeen.remove(peerId);
      _peerDisconnectedAt.remove(peerId);
      // The GATT link, if it is still up, stays registered: a silent peer
      // (e.g. an iOS app suspended in the background) is still writable, and
      // dropping only the map entries would leave the OS-level connection
      // open with no way to use or re-establish it. Link maps are released
      // on the actual disconnect.
      final linkKey = _peerLinkKeys[peerId] ?? peerId;
      if (!_connectedDevices.containsKey(linkKey)) {
        _peerLinkKeys.remove(peerId);
        _peerRssi.remove(linkKey);
        _peerRssi.remove(peerId);
      }
    }

    _reassembler.sweep();

    _unverifiedHold.removeWhere((h) {
      final expired =
          now.difference(h.receivedAt).inSeconds > _unverifiedHoldSeconds;
      if (expired) _forgetHeld(h.packet);
      return expired;
    });

    // Expired connect backoff entries (peers that went away for good).
    _connectRetryAt.removeWhere((linkKey, retryAt) {
      final expired = now.difference(retryAt).inSeconds >
          MeshConstants.sessionCleanupTimeoutSeconds;
      if (expired) _connectFailures.remove(linkKey);
      return expired;
    });

    _encryption.cleanupStaleHandshakes();

    // 스캔이 죽었을 수 있으면 재시작 시도 (stopScan 루프 방지: _isScanning 체크됨)
    _ensureScanning();

    // 주기적 존재 알림 (피어 타임아웃 방지 — 30초마다 heartbeat)
    announcePresence().catchError((Object e) {
      _log('heartbeat announce failed: $e');
    });
  }

  // -- 브로드캐스트 & 릴레이 --

  Future<MeshPacket> _signPacket(MeshPacket packet) async {
    final signature = await IdentityService.instance.sign(packet.dataToSign);
    return packet.withSignature(signature);
  }

  /// Signs and sends [packet] on every link. Returns false when it could not
  /// be handed to any link (no links, or every write was rejected).
  ///
  /// A packet of up to [Fragmentation.maxFrameSize] bytes goes out in one
  /// write, as it always has. A larger one is still offered whole to every
  /// link, since a link with a large MTU carries it and that is the only
  /// form a v1.0.1 peer can read; it is then also sent as fragments, which
  /// fit every link and so get past small-MTU links further along the path.
  /// A peer that receives both delivers once (same signedId).
  Future<bool> _broadcast(MeshPacket packet) async {
    if (!hasAnyConnectedPeer && debugSendSink == null) return false;

    final signed = await _signPacket(packet);
    final data = signed.toBinaryData();
    if (data == null) return false;

    _dedup.markProcessed(signed.messageId);

    // FIX 4: 스냅샷 후 순회 — 반복 중 맵 변경으로 인한 ConcurrentModificationError 방지
    // Central 경로: 연결된 Peripheral에 write
    var delivered = debugSendSink?.call(data) ?? false;
    final centralEntries = _deviceCharacteristics.entries.toList();
    for (final entry in centralEntries) {
      if (await _writeToLink(entry.key, entry.value, data)) delivered = true;
    }

    // Peripheral 경로: 구독 중인 Central에 notify
    if (_peripheral.subscribedDevices.isNotEmpty) {
      // Counts as delivered only if some subscriber's MTU can carry it.
      if (_peripheral.canNotify(data.length)) delivered = true;
      _peripheral.notifyAll(data);
    }
    if (data.length > Fragmentation.maxFrameSize &&
        await _sendFragments(signed, data)) {
      delivered = true;
    }
    if (!delivered) {
      _log('packet (${data.length}B) not sent on any link — too large for every negotiated MTU or all writes failed');
    }
    return delivered;
  }

  /// Sends [data], the serialized [signed] packet, as fragments on every
  /// link. Returns true only when every fragment was accepted by at least
  /// one link; it stops at the first fragment that no link takes, since the
  /// set can no longer complete anywhere.
  ///
  /// Fragments go out one at a time and each is awaited on all links before
  /// the next, so a long message never has more than one write per link in
  /// flight. A Central link that fails a fragment is left out for the rest
  /// of the set instead of waiting on its timeout again. Consecutive
  /// fragments are also kept [fragmentGap] apart.
  Future<bool> _sendFragments(MeshPacket signed, Uint8List data) async {
    final pieces = Fragmentation.split(data,
        senderId: signed.senderId, timestamp: signed.timestamp);
    if (pieces == null) return false; // over the fragmentation cap
    final session = _session;

    final frames = <Uint8List>[];
    for (final piece in pieces) {
      final frame = (await _signPacket(piece)).toBinaryData();
      if (frame == null) return false;
      frames.add(frame);
    }

    final failedLinks = <String>{};
    for (final frame in frames) {
      if (!identical(frame, frames.first)) await Future.delayed(fragmentGap);
      if (session != _session) return false; // stopped meanwhile
      var accepted = debugSendSink?.call(frame) ?? false;
      final links = _deviceCharacteristics.entries
          .where((e) => !failedLinks.contains(e.key))
          .toList();
      final results = await Future.wait([
        for (final link in links)
          _writeToLink(link.key, link.value, frame, acknowledged: true),
      ]);
      for (var i = 0; i < links.length; i++) {
        if (results[i]) {
          accepted = true;
        } else {
          failedLinks.add(links[i].key);
        }
      }
      if (await _peripheral.notifyAll(frame)) accepted = true;
      if (!accepted) {
        _log('fragment not accepted by any link — giving up on the set');
        return false;
      }
    }
    return true;
  }

  /// Pause between two fragments of one set at the origin.
  ///
  /// A v1.0.1 node relays over its Peripheral role with notifications that
  /// are not queued: on Android the plugin stores the value on the
  /// characteristic and posts the notification, so two relayed
  /// back to back can both go out carrying the second value. One fragment
  /// is then lost and the set never completes behind that node. A relay
  /// forwards at the pace it receives, so spacing the fragments here spaces
  /// them on every hop. 30 ms is a few connection intervals; a full
  /// 24-fragment message takes about 0.7 s longer.
  @visibleForTesting
  static const Duration fragmentGap = Duration(milliseconds: 30);

  /// How a write is issued. [acknowledged] asks for a write with response
  /// where the peer's characteristic offers it ([canAcknowledge]; every
  /// shipped build does). Used for fragments: the peer's stack confirms each
  /// one, so none is dropped silently from a full buffer. The confirmation
  /// gets 3 seconds instead of the plugin's 15: a healthy link answers
  /// within a connection interval or two, and a half-dead one must not
  /// stall the whole send. Every other write goes out as it always has.
  @visibleForTesting
  static ({bool withoutResponse, int timeout}) writeMode(
          {required bool acknowledged, required bool canAcknowledge}) =>
      acknowledged && canAcknowledge
          ? (withoutResponse: false, timeout: 3)
          : (withoutResponse: true, timeout: 15);

  Future<bool> _writeToLink(
      String linkKey, BluetoothCharacteristic characteristic, Uint8List data,
      {bool acknowledged = false}) async {
    try {
      final mode = writeMode(
          acknowledged: acknowledged,
          canAcknowledge: characteristic.properties.write);
      await characteristic.write(data,
          withoutResponse: mode.withoutResponse, timeout: mode.timeout);
      return true;
    } catch (e) {
      // 스테일 특성 (피어가 연결 해제됐을 수 있음) 또는 MTU 초과
      _log('write to ${linkKey.substring(0, linkKey.length.clamp(0, 8))} failed (${data.length}B): $e');
      return false;
    }
  }

  /// Relays [packet]. [viaLink] is the Central link it arrived on (null when
  /// it arrived on the Peripheral path).
  Future<void> _relay(MeshPacket packet, String sourcePeerId, String? viaLink) async {
    if (packet.ttl <= 0) return;
    if (!relayEnabled) return; // 릴레이 동의 확인
    // Addressed to us: nobody further away needs it.
    final recipient = packet.recipientId;
    if (recipient != null &&
        _bytesEqual(recipient, IdentityService.instance.myPeerIdBytes)) {
      return;
    }
    if (!hasAnyConnectedPeer && debugRelaySink == null) return;
    if (_relayed.isProcessed(packet.signedId)) return;
    if (!_rateLimiter.allowRelay(emergency: _isEmergency(packet))) return;
    _relayed.markProcessed(packet.signedId);

    final relayed = packet.decrementTtl();
    final data = relayed.toBinaryData();
    if (data == null) return;
    debugRelaySink?.call(relayed);

    // Skip the link the packet came in on and the origin's own link. The
    // origin differs from the previous hop for anything already relayed once.
    final originLink = _peerLinkKeys[sourcePeerId] ?? sourcePeerId;

    // FIX 4: 스냅샷 후 순회 — 반복 중 맵 변경으로 인한 ConcurrentModificationError 방지
    // Central 경로
    final relayEntries = _deviceCharacteristics.entries.toList();
    for (final entry in relayEntries) {
      if (entry.key == viaLink || entry.key == originLink) continue;
      await _writeToLink(entry.key, entry.value, data);
    }

    // Peripheral 경로 (발신자 제외 불가 — deviceId ≠ peerId)
    _peripheral.notifyAll(data);
  }

  /// Whether [packet] is a message on the emergency channel. That channel
  /// is always plaintext, so its packets can be told apart without a key.
  /// A fragment does not show its channel and is never one.
  static bool _isEmergency(MeshPacket packet) =>
      packet.type == MessageType.message &&
      packet.recipientId == null &&
      PayloadCodec.decodeTextMessage(packet.payload)?.channelId ==
          MeshConstants.emergencyChannel;

  // -- 어댑터 상태 --

  void _handleAdapterState(BluetoothAdapterState state) {
    _log('adapter state changed: $state');
    switch (state) {
      case BluetoothAdapterState.on:
        delegate?.onBluetoothStateChanged(BleMeshBluetoothState.authorized);
        if (_isRunning) {
          _log('BLE powered on — starting scan + advertising');
          _startScanning();
          _peripheral.startAdvertising().catchError((Object e) {
            _log('advertising on adapter-on failed: $e');
          });
        }
      case BluetoothAdapterState.off:
        _log('BLE powered off');
        _isScanning = false;
        _scanStartedAt = null;
        // Every link is gone with the adapter. Drop pending reconnects (they
        // cannot succeed) and the Peripheral-side state that the platform
        // does not report as lost.
        for (final t in _reconnectTimers.values) {
          t.cancel();
        }
        _reconnectTimers.clear();
        _peripheral.handleAdapterOff();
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
    _handleIncoming(data, null, 'p:$deviceId');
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
