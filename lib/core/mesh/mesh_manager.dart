import 'dart:async';
import 'dart:developer' as dev;
import 'package:flutter/foundation.dart';
import '../../models/message.dart';
import '../../models/peer.dart';
import '../../models/channel.dart';
import '../../models/bluetooth_state.dart';
import '../constants.dart';
import '../crypto/identity_service.dart';
import '../crypto/encryption_service.dart';
import '../ble/ble_mesh_service.dart';
import '../ble/foreground_task_service.dart';
import '../safety/block_service.dart';
import '../safety/dm_consent_service.dart';
import '../safety/keyword_filter.dart';
import '../safety/report_service.dart';
import '../storage/message_db.dart';

/// Failures reported on [MeshManager.errorStream]. The UI maps each one to
/// a localized string.
enum MeshError { bleInitFailed, sendFailed, dmSessionNotReady }

/// 고수준 메시 네트워크 관리자
///
/// BleMeshService, EncryptionService, IdentityService를
/// 하나의 편리한 API로 래핑합니다.
class MeshManager implements BleMeshDelegate {
  static MeshManager? _instance;
  static MeshManager get instance => _instance ??= MeshManager._();

  MeshManager._() {
    _bleService.delegate = this;
  }

  final BleMeshService _bleService = BleMeshService.instance;
  final EncryptionService _encryption = EncryptionService.instance;
  MessageDb get _db => MessageDb.instance;
  IdentityService get identity => IdentityService.instance;

  // -- 스트림 컨트롤러 --
  final _messagesController =
      StreamController<List<MeshMessage>>.broadcast();
  final _peersController =
      StreamController<List<MeshPeer>>.broadcast();
  final _bluetoothStateController =
      StreamController<BleMeshBluetoothState>.broadcast();
  final _errorController = StreamController<MeshError?>.broadcast();
  final _channelsController =
      StreamController<Set<String>>.broadcast();
  final _currentChannelController =
      StreamController<String>.broadcast();

  /// SOS 메시지 수신 알림 스트림 (내 메시지 제외)
  final _sosController = StreamController<MeshMessage>.broadcast();

  Stream<List<MeshMessage>> get messagesStream => _messagesController.stream;
  Stream<List<MeshPeer>> get peersStream => _peersController.stream;
  Stream<BleMeshBluetoothState> get bluetoothStateStream =>
      _bluetoothStateController.stream;
  Stream<MeshError?> get errorStream => _errorController.stream;
  Stream<Set<String>> get channelsStream => _channelsController.stream;
  Stream<String> get currentChannelStream => _currentChannelController.stream;

  /// 타인의 SOS 메시지를 수신하면 이 스트림으로 방출됩니다.
  Stream<MeshMessage> get sosAlertStream => _sosController.stream;

  /// 긴급 채널 ID — 나가기 금지
  static const String emergencyChannelId = MeshConstants.emergencyChannel;

  // -- 상태 --
  static const int _maxInMemoryMessages = 2000;
  final List<MeshMessage> _messages = [];
  final List<MeshPeer> _connectedPeers = [];
  String _currentChannel = MeshConstants.defaultChannel;
  final Set<String> _joinedChannels = {
    MeshConstants.defaultChannel,
    emergencyChannelId,
  };
  /// 참여 중인 채널 중 비밀번호로 보호된 채널
  final Set<String> _protectedChannels = {};
  /// Protected channels restored from storage that are not joined yet: their
  /// keys are not stored, so the user has to enter the password again.
  final Set<String> _lockedChannels = {};

  /// Joined channels we hold no key for that peers announce as
  /// password-protected, e.g. a protected channel restored from a database
  /// that did not record the flag. Only a hint for the UI: announces are
  /// unauthenticated, so this never locks or leaves the channel.
  final Set<String> _protectedHints = {};
  Set<String> get protectedHintChannels => Set.unmodifiable(_protectedHints);
  /// 다른 피어가 알려준 채널 (아직 참여하지 않은 채널 포함)
  final Map<String, bool> _discoveredChannels = {}; // channelId → isPasswordProtected
  /// Upper bound on discovered channels. Announces are not rate limited, so
  /// without a cap one peer could grow this map (and the home list) forever.
  static const int _maxDiscoveredChannels = 100;
  BleMeshBluetoothState _bluetoothState = BleMeshBluetoothState.notDetermined;
  bool _isRunning = false;
  Future<void>? _startFuture;
  bool _restoredFromDb = false;

  List<MeshMessage> get messages => List.unmodifiable(_messages);
  List<MeshPeer> get connectedPeers => List.unmodifiable(_connectedPeers);
  String get currentChannel => _currentChannel;
  Set<String> get joinedChannels => Set.unmodifiable(_joinedChannels);
  Map<String, bool> get discoveredChannels => Map.unmodifiable(_discoveredChannels);
  BleMeshBluetoothState get bluetoothState => _bluetoothState;
  bool get isRunning => _isRunning;

  /// 메시 시작
  ///
  /// Concurrent callers share one start. Without this, a second call made
  /// while the first is still awaiting would restore saved messages twice.
  Future<void> start() {
    return _startFuture ??= _start().catchError((Object e, StackTrace st) {
      _startFuture = null; // allow a retry after a failed start
      Error.throwWithStackTrace(e, st);
    });
  }

  Future<void> _start() async {
    if (_isRunning) return;
    await identity.initialize();
    await BlockService.instance.initialize();
    await ReportService.instance.initialize();
    await DmConsentService.instance.initialize();

    await restoreSavedState();

    // BLE 시작 — 시뮬레이터/미지원 기기에서는 실패해도 앱 계속 동작
    try {
      await _bleService.start();
    } catch (e) {
      dev.log('BLE init failed: $e', name: 'mesh');
      _errorController.add(MeshError.bleInitFailed);
      _clearError();
    }
    _isRunning = true;

    // Android: 포그라운드 서비스 시작
    try {
      await ForegroundTaskService.instance.start();
    } catch (_) {}

    Future.delayed(const Duration(seconds: 1), () {
      _bleService.announcePresence();
    });
  }

  /// Loads saved messages and channels. Applied once per process.
  ///
  /// Both reads finish before anything is applied and before the flag is
  /// set. A read that throws therefore leaves the manager untouched and the
  /// next start() (Retry) tries again, and a second call that overlapped the
  /// first finds the flag set and applies nothing twice.
  @visibleForTesting
  Future<void> restoreSavedState() async {
    if (_restoredFromDb) return;
    final savedMessages = await _db.loadAllMessages();
    final savedChannels = await _db.loadJoinedChannels();
    if (_restoredFromDb) return;
    _restoredFromDb = true;

    // 저장된 메시지 복원 (차단된 피어 메시지 제외)
    if (savedMessages.isNotEmpty) {
      final block = BlockService.instance;
      _messages.insertAll(
          0, savedMessages.where((m) => !block.isBlocked(m.senderId)));
      _trimMessages();
      _emitMessages();
    }

    if (savedChannels.isNotEmpty) {
      savedChannels.forEach((channelId, isProtected) {
        if (isProtected) {
          // Channel keys live only in memory. Rejoining a protected channel
          // without its key would send plaintext into it, so offer it as a
          // discovered channel and let the user re-enter the password.
          _discoveredChannels[channelId] = true;
          _lockedChannels.add(channelId);
        } else {
          _joinedChannels.add(channelId);
        }
      });
      _emitChannels();
    }
  }

  /// 앱이 포그라운드로 복귀할 때 메시 네트워크 갱신
  ///
  /// 백그라운드 동안 BLE 광고/스캔이 중단되었을 수 있으므로
  /// 존재 알림을 재전송하고, BLE 스캔을 재시작합니다.
  Future<void> resumeFromBackground() async {
    if (!_isRunning) return;

    // BLE 스캔 재시작 (iOS 백그라운드에서 중단되었을 수 있음)
    try {
      await _bleService.restartScanning();
    } catch (_) {}

    // 존재 알림 재전송 (피어들에게 생존 신호)
    Future.delayed(const Duration(milliseconds: 500), () {
      if (_isRunning) {
        _bleService.announcePresence();
        _announceAllChannels();
      }
    });
  }

  /// 참여 중인 모든 채널을 주변 피어에게 알림
  void _announceAllChannels() {
    for (final channelId in _joinedChannels) {
      if (channelId == MeshConstants.defaultChannel ||
          channelId == emergencyChannelId) {
        continue;
      }
      // Pass the real flag: the default (false) re-announced protected
      // channels as open on every resume, and peers then dropped the lock.
      _bleService.announceChannel(channelId,
          isProtected: _protectedChannels.contains(channelId));
    }
  }

  /// 메시 중지
  Future<void> stop() async {
    await _bleService.stop();
    // Android: 포그라운드 서비스 중지
    await ForegroundTaskService.instance.stop();
    _isRunning = false;
    _startFuture = null;
  }

  /// 채널에 브로드캐스트 메시지 전송
  Future<bool> sendBroadcast(String text, {String? channelId}) async {
    final channel = channelId ?? _currentChannel;
    // '@' channels are DMs. Broadcasting one would send the text unencrypted
    // to every peer; DMs must go through sendDirectMessage.
    if (channel.startsWith('@')) return false;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    // 발신 시 키워드 필터 적용 (Google Play 요구사항)
    final filterResult = KeywordFilter.instance.check(trimmed);
    final filteredText = filterResult.maskedText;

    final message = MeshMessage(
      channelId: channel,
      senderId: identity.myPeerId,
      senderNickname: identity.myNickname,
      content: filteredText,
      deliveryStatus: DeliveryStatus.sending,
    );
    _messages.add(message);
    _trimMessages();
    _emitMessages();
    _persist(_db.saveMessage(message));

    final success =
        await _bleService.sendMessage(filteredText, channelId: channel);
    _setDeliveryStatus(
        message.id, success ? DeliveryStatus.sent : DeliveryStatus.failed);
    if (!success) {
      _errorController.add(MeshError.sendFailed);
      _clearError();
    }
    return success;
  }

  /// DM 세션(Noise XX 핸드셰이크) 완료 여부 — UI 에서 전송 버튼 가드에 사용.
  bool hasDmSession(String toPeerId) => _bleService.hasDmSession(toPeerId);

  /// 현재 BLE 로 연결된 피어가 한 명이라도 있는지 — SOS 실패 사유를
  /// "주변 사용자 없음" 과 "실제 전송 에러" 로 구분하기 위해 UI 에서 사용.
  bool get hasAnyConnectedPeer => _bleService.hasAnyConnectedPeer;

  Future<bool> sendDirectMessage(String text, String toPeerId) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    if (BlockService.instance.isBlocked(toPeerId)) return false;

    // 사전 핸드셰이크 체크 — 암호화 세션이 없으면 'sending' 상태로 잠깐
    // 보였다가 즉시 실패로 뒤집히는 플리커를 막는다.
    if (!_bleService.hasDmSession(toPeerId)) {
      _errorController.add(MeshError.dmSessionNotReady);
      _clearError();
      return false;
    }

    final filterResult = KeywordFilter.instance.check(trimmed);
    final filteredText = filterResult.maskedText;
    final channelId = '@$toPeerId';
    final message = MeshMessage(
      channelId: channelId,
      senderId: identity.myPeerId,
      senderNickname: identity.myNickname,
      content: filteredText,
      recipientId: toPeerId,
      deliveryStatus: DeliveryStatus.sending,
    );
    _messages.add(message);
    _trimMessages();
    _emitMessages();
    _persist(_db.saveMessage(message));
    final success = await _bleService.sendMessage(
      filteredText,
      toPeerId: toPeerId,
      channelId: channelId,
    );
    _setDeliveryStatus(
        message.id, success ? DeliveryStatus.sent : DeliveryStatus.failed);
    if (!success) {
      _errorController.add(MeshError.sendFailed);
      _clearError();
    }
    return success;
  }

  /// 채널 참여
  Future<bool> joinChannel(String channelId, {String? password}) async {
    final normalizedId =
        channelId.startsWith('#') ? channelId : '#$channelId';

    // A channel that peers announce as protected can still be joined
    // without a password. The flag comes from unauthenticated announces, so
    // treating it as a rule would let anyone lock an open channel just by
    // announcing it. The UI warns before such a join instead.
    if (password != null) {
      final ok = await _encryption.deriveChannelKey(password, normalizedId);
      if (!ok) return false;
    }

    // Protected means we hold a key and our messages are encrypted. A
    // password-less join of a channel we already hold the key for keeps it.
    final isProtected =
        password != null || _protectedChannels.contains(normalizedId);
    if (isProtected) _protectedChannels.add(normalizedId);
    _joinedChannels.add(normalizedId);
    _lockedChannels.remove(normalizedId);
    if (isProtected) _protectedHints.remove(normalizedId);
    _discoveredChannels.remove(normalizedId);
    _currentChannel = normalizedId;
    _emitChannels();
    _currentChannelController.add(_currentChannel);
    _persistChannels();

    // 다른 피어들에게 채널 존재를 알림 (보호 상태 포함)
    _bleService.announceChannel(normalizedId, isProtected: isProtected);

    return true;
  }

  /// 채널 나가기 (lobby / 긴급 채널은 나갈 수 없음)
  void leaveChannel(String channelId) {
    final normalizedId =
        channelId.startsWith('#') ? channelId : '#$channelId';
    if (normalizedId == emergencyChannelId ||
        normalizedId == MeshConstants.defaultChannel ||
        channelId == MeshConstants.defaultChannel) {
      return;
    }
    _joinedChannels.remove(normalizedId);
    _lockedChannels.remove(normalizedId);
    _protectedHints.remove(normalizedId);
    _protectedChannels.remove(normalizedId);
    _encryption.removeChannelKey(normalizedId);
    if (_currentChannel == normalizedId) {
      _currentChannel = MeshConstants.defaultChannel;
    }
    _emitChannels();
    _currentChannelController.add(_currentChannel);
    _persistChannels();
  }

  /// 현재 채널 전환
  void switchChannel(String channelId) {
    if (_joinedChannels.contains(channelId)) {
      _currentChannel = channelId;
      _currentChannelController.add(_currentChannel);
    }
  }

  /// Forgets everything "delete all data" removes from storage, so nothing
  /// of it stays in effect until the app restarts: the message history,
  /// every channel except the two built-in ones (with its key), the
  /// discovered channels, and all DM sessions.
  void clearLocalData() {
    _messages.clear();
    _emitMessages();

    for (final channelId in _joinedChannels) {
      _encryption.removeChannelKey(channelId);
    }
    _joinedChannels
      ..clear()
      ..addAll({MeshConstants.defaultChannel, emergencyChannelId});
    _protectedChannels.clear();
    _lockedChannels.clear();
    _protectedHints.clear();
    _discoveredChannels.clear();
    _currentChannel = MeshConstants.defaultChannel;
    _emitChannels();
    _currentChannelController.add(_currentChannel);
    // Nothing on disk is worth restoring after this; let the write through
    // even if the restore never succeeded.
    _restoredFromDb = true;
    _persistChannels();

    _encryption.clearSessions();
  }

  /// 특정 채널의 메시지만 필터링
  List<MeshMessage> messagesForChannel(String channelId) {
    return _messages.where((m) => m.channelId == channelId).toList();
  }

  // -- BleMeshDelegate 구현 --

  @override
  void onMessageReceived(MeshMessage message) {
    // 차단된 피어의 메시지 드롭
    if (BlockService.instance.isBlocked(message.senderId)) return;

    final channelId = resolveIncomingChannel(
      channelId: message.channelId,
      senderId: message.senderId,
      myPeerId: identity.myPeerId,
      joinedChannels: _joinedChannels,
    );
    if (channelId == null) return;
    if (channelId != message.channelId) {
      message = message.copyWith(channelId: channelId);
    }
    if (channelId.startsWith('@') && message.senderId != identity.myPeerId) {
      DmConsentService.instance
          .registerPeer(message.senderId, message.senderNickname);
    }

    // 키워드 필터 적용 (유해 단어 마스킹)
    final filterResult = KeywordFilter.instance.check(message.content);
    final filteredMessage = filterResult.isClean
        ? message
        : message.copyWith(content: filterResult.maskedText);

    _messages.add(filteredMessage);
    _trimMessages();
    _emitMessages();
    _persist(_db.saveMessage(filteredMessage));

    // SOS 감지 — 타인의 메시지에만 알림 ([SOS] 태그 또는 🆘 이모지)
    final isSos = filteredMessage.content.contains('[SOS]') ||
        filteredMessage.content.contains('🆘');
    if (isSos && filteredMessage.senderId != identity.myPeerId) {
      _sosController.add(filteredMessage);
    }
  }

  @override
  void onPeerConnected(MeshPeer peer) {
    final idx = _connectedPeers.indexWhere((p) => p.id == peer.id);
    final isNewPeer = idx == -1;
    if (isNewPeer) {
      _connectedPeers.add(peer);
    } else {
      _connectedPeers[idx] = peer;
    }
    _peersController.add(List.unmodifiable(List.of(_connectedPeers)));
    if (isNewPeer) {
      _addSystemMessage(MeshMessage.systemJoinId, peer.nickname);
    }
  }

  @override
  void onPeerDisconnected(String peerId) {
    final idx = _connectedPeers.indexWhere((p) => p.id == peerId);
    if (idx == -1) return; // already removed — skip duplicate banner
    final peer = _connectedPeers[idx];
    _connectedPeers.removeAt(idx);
    _peersController.add(List.unmodifiable(List.of(_connectedPeers)));
    _addSystemMessage(MeshMessage.systemLeaveId, peer.nickname);
  }

  @override
  void onPeerListUpdated(List<MeshPeer> peers) {
    _connectedPeers
      ..clear()
      ..addAll(peers.where((p) => p.isConnected));
    _peersController.add(List.unmodifiable(List.of(_connectedPeers)));
  }

  @override
  void onChannelAnnounced(MeshChannel channel) {
    final id = channel.id;
    // Every legitimate announce carries a '#' channel id (joinChannel
    // normalizes it). Anything else, such as an '@peer' DM id, is dropped.
    if (id.length < 2 || !id.startsWith('#')) return;
    if (_joinedChannels.contains(id)) {
      // The emergency channel is open by design and never takes a password.
      if (channel.isPasswordProtected &&
          id != emergencyChannelId &&
          !_encryption.hasChannelKey(id) &&
          _protectedHints.add(id)) {
        _emitChannels();
      }
      return;
    }
    // Remove and re-insert so the map stays ordered by last announce and
    // the cap below evicts the stalest entry.
    final previous = _discoveredChannels.remove(id);
    // Sticky: a later announce that says "open" must not clear the lock.
    // Otherwise any peer (or a name collision) could make a protected
    // channel look open and invite users to join it without a password.
    final isProtected = previous == true || channel.isPasswordProtected;
    _discoveredChannels[id] = isProtected;
    while (_discoveredChannels.length > _maxDiscoveredChannels) {
      _discoveredChannels.remove(_discoveredChannels.keys.first);
    }
    // Only notify on a real change; repeat announces are frequent.
    if (previous != isProtected) _emitChannels();
  }

  @override
  void onBluetoothStateChanged(BleMeshBluetoothState state) {
    _bluetoothState = state;
    _bluetoothStateController.add(state);
  }

  /// 로컬 전용 시스템 메시지를 메시지 목록에 추가합니다 (BLE 전송 없음).
  ///
  /// [kind] is MeshMessage.systemJoinId or systemLeaveId and is stored as the
  /// sender ID; the content is only the nickname, so the UI can word the
  /// message in the current language.
  void _addSystemMessage(String kind, String nickname) {
    final message = MeshMessage(
      channelId: MeshConstants.defaultChannel,
      senderId: kind,
      senderNickname: 'system',
      content: nickname,
      messageType: ContentType.system,
      deliveryStatus: DeliveryStatus.delivered,
    );
    _messages.add(message);
    _trimMessages();
    _emitMessages();
    _persist(_db.saveMessage(message));
  }

  /// Decides which local channel an incoming message belongs to, or null to
  /// drop it.
  ///
  /// A DM always arrives on `@<myPeerId>` and is filed under `@<senderId>`.
  /// Any other '@' channel is rejected: accepting it would let a third peer
  /// inject messages into someone else's DM thread on this device.
  @visibleForTesting
  static String? resolveIncomingChannel({
    required String channelId,
    required String senderId,
    required String myPeerId,
    required Set<String> joinedChannels,
  }) {
    if (channelId.startsWith('@')) {
      return channelId == '@$myPeerId' ? '@$senderId' : null;
    }
    return joinedChannels.contains(channelId) ? channelId : null;
  }

  /// Replaces the message rather than mutating it, so snapshots already
  /// emitted to the UI stay unchanged, and persists the new status.
  void _setDeliveryStatus(String messageId, DeliveryStatus status) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      _messages[idx] = _messages[idx].copyWith(deliveryStatus: status);
      _emitMessages();
    }
    _persist(_db.updateDeliveryStatus(messageId, status));
  }

  void _emitMessages() => _messagesController.add(List.unmodifiable(_messages));

  /// Emits a copy: listeners must not hold the live, mutable set.
  void _emitChannels() => _channelsController.add(Set.unmodifiable(_joinedChannels));

  /// Saved protected channels that still wait for their password stay in
  /// storage, flagged protected, so the next start offers them again.
  ///
  /// Nothing is written until the saved channels have been restored: the
  /// write replaces the whole table, so writing earlier would erase channels
  /// that are still only on disk.
  void _persistChannels() {
    if (!_restoredFromDb) return;
    _persist(_db.saveJoinedChannels(
        {..._joinedChannels, ..._lockedChannels},
        protectedChannels: {..._protectedChannels, ..._lockedChannels}));
  }

  /// Runs a database write in the background. A failed write (disk full,
  /// database closed) is logged; the in-memory state stays the source of
  /// truth for this session.
  void _persist(Future<void> write) {
    unawaited(write.catchError((Object e) {
      dev.log('database write failed: $e', name: 'mesh');
    }));
  }

  void _clearError() {
    Future.delayed(const Duration(seconds: 3), () {
      if (_isRunning) _errorController.add(null);
    });
  }

  /// 인메모리 메시지 수 제한 (오래된 메시지 앞에서 제거)
  void _trimMessages() {
    if (_messages.length > _maxInMemoryMessages) {
      _messages.removeRange(0, _messages.length - _maxInMemoryMessages);
    }
  }

  /// 리소스 정리
  void dispose() {
    _messagesController.close();
    _peersController.close();
    _bluetoothStateController.close();
    _errorController.close();
    _channelsController.close();
    _currentChannelController.close();
    _sosController.close();
  }
}
