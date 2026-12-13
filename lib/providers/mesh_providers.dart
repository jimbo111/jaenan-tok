import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/message.dart';
import '../models/peer.dart';
import '../models/bluetooth_state.dart';
import '../core/mesh/mesh_manager.dart';
import '../core/crypto/identity_service.dart';
import '../core/safety/dm_consent_service.dart';

// ---------------------------------------------------------------------------
// 온보딩 완료 상태
// ---------------------------------------------------------------------------

/// 온보딩 완료 여부.
///
/// 앱 시작 시 SharedPreferences 'onboarding_complete' 키를 읽어 초기화.
/// OnboardingScreen 완료 시 [markComplete] 호출로 true 전환.
final onboardingCompleteProvider =
    AsyncNotifierProvider<OnboardingCompleteNotifier, bool>(
  OnboardingCompleteNotifier.new,
);

class OnboardingCompleteNotifier extends AsyncNotifier<bool> {
  static const _key = 'onboarding_complete';

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  void markComplete() {
    state = const AsyncData(true);
  }
}

// ---------------------------------------------------------------------------
// BLE 권한 상태
// ---------------------------------------------------------------------------

/// BLE 권한 부여 여부.
///
/// 앱 시작 시 false. PermissionScreen 에서 권한이 허용되면 true 로 전환됨.
/// meshInitProvider 는 이 값이 true 일 때만 MeshManager 를 기동한다.
final blePermissionProvider =
    StateNotifierProvider<_BlePermissionNotifier, bool>(
  (ref) => _BlePermissionNotifier(),
);

class _BlePermissionNotifier extends StateNotifier<bool> {
  _BlePermissionNotifier() : super(false);

  void markGranted() => state = true;
}

// ---------------------------------------------------------------------------
// MeshManager
// ---------------------------------------------------------------------------

/// MeshManager 인스턴스 프로바이더
final meshManagerProvider = Provider<MeshManager>((ref) {
  return MeshManager.instance;
});

/// 메시 초기화 상태.
///
/// blePermissionProvider 가 true 일 때만 MeshManager.start() 를 호출한다.
/// 권한이 아직 없으면 loading 상태로 대기하여 BLE 스택이 미리 초기화되지 않도록 한다.
final meshInitProvider = FutureProvider<void>((ref) async {
  final permissionGranted = ref.watch(blePermissionProvider);
  if (!permissionGranted) {
    // 권한이 없는 동안은 완료되지 않음 — _AppShell 은 이 상태를 무시하고
    // PermissionScreen 을 표시한다.
    return;
  }
  final manager = ref.read(meshManagerProvider);
  await manager.start();
});

/// Emits [current] on subscription, then follows [source].
///
/// The service streams are broadcast streams without replay, and most of
/// their first events fire inside `MeshManager.start()` — before any screen
/// subscribes. Without the seed a provider stays in `loading` (restored
/// history hidden, status pill stuck on "idle", peers tab stuck on shimmer)
/// until the next unrelated event. Subscribing before seeding leaves no gap
/// in which an event could be missed.
Stream<T> _seeded<T>(T Function() current, Stream<T> source) {
  late final StreamController<T> controller;
  StreamSubscription<T>? sub;
  controller = StreamController<T>(
    onListen: () {
      sub = source.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.add(current());
    },
    onCancel: () => sub?.cancel(),
  );
  return controller.stream;
}

/// 블루투스 상태 스트림
final bluetoothStateProvider =
    StreamProvider<BleMeshBluetoothState>((ref) {
  final manager = ref.read(meshManagerProvider);
  return _seeded(() => manager.bluetoothState, manager.bluetoothStateStream);
});

/// 연결된 피어 목록 스트림
final connectedPeersProvider = StreamProvider<List<MeshPeer>>((ref) {
  final manager = ref.read(meshManagerProvider);
  return _seeded(() => manager.connectedPeers, manager.peersStream);
});

/// 전체 메시지 스트림
final messagesProvider = StreamProvider<List<MeshMessage>>((ref) {
  final manager = ref.read(meshManagerProvider);
  return _seeded(() => manager.messages, manager.messagesStream);
});

/// 참여 중인 채널 목록 스트림
final joinedChannelsProvider = StreamProvider<Set<String>>((ref) {
  final manager = ref.read(meshManagerProvider);
  return _seeded(() => manager.joinedChannels, manager.channelsStream);
});

/// 발견된 채널 (아직 참여하지 않은 채널) — channelId → isPasswordProtected
final discoveredChannelsProvider = Provider<Map<String, bool>>((ref) {
  ref.watch(joinedChannelsProvider);
  return ref.read(meshManagerProvider).discoveredChannels;
});

/// Joined channels that peers announce as password-protected while we hold
/// no key for them (see MeshManager.protectedHintChannels).
final protectedHintProvider = Provider<Set<String>>((ref) {
  ref.watch(joinedChannelsProvider);
  return ref.read(meshManagerProvider).protectedHintChannels;
});

/// Channels whose protected-channel banner the user closed. Any peer can
/// trigger that banner, so it must be dismissible; kept in memory only, so
/// it comes back on the next launch if the announcement is still seen.
final dismissedProtectedHintsProvider =
    StateProvider<Set<String>>((ref) => const {});

/// 현재 채널 메시지 필터
final channelMessagesProvider =
    Provider.family<List<MeshMessage>, String>((ref, channelId) {
  final allMessages = ref.watch(messagesProvider).valueOrNull ?? [];
  return allMessages.where((m) => m.channelId == channelId).toList();
});

/// The newest message in a channel, or null when it has none.
///
/// The channel list only needs this one message per row. Watching
/// [channelMessagesProvider] there rebuilt the whole list on every message
/// in any channel, because that provider returns a fresh list each time.
final channelLastMessageProvider =
    Provider.family<MeshMessage?, String>((ref, channelId) {
  final allMessages = ref.watch(messagesProvider).valueOrNull ?? const [];
  for (var i = allMessages.length - 1; i >= 0; i--) {
    if (allMessages[i].channelId == channelId) return allMessages[i];
  }
  return null;
});

/// 내 피어 ID
final myPeerIdProvider = Provider<String>((ref) {
  return IdentityService.instance.myPeerId;
});

/// 내 닉네임
final myNicknameProvider = StateProvider<String>((ref) {
  return IdentityService.instance.myNickname;
});

/// DM 동의 목록 스트림 — 홈 화면에서 DM 채널 표시에 사용
final dmConversationsProvider =
    StreamProvider<Map<String, DmConsentEntry>>((ref) {
  final service = DmConsentService.instance;
  return _seeded(() => service.consents, service.stream);
});

/// 특정 피어의 DM 동의 상태
final dmConsentStateProvider =
    Provider.family<DmConsentState, String>((ref, peerId) {
  ref.watch(dmConversationsProvider);
  return DmConsentService.instance.getConsent(peerId);
});

/// 타인의 SOS 메시지 수신 스트림
///
/// MeshManager.sosAlertStream 을 Riverpod StreamProvider 로 노출합니다.
/// _AppShell 에서 구독하여 MaterialBanner 를 표시합니다.
final sosAlertProvider = StreamProvider<MeshMessage>((ref) {
  final manager = ref.read(meshManagerProvider);
  return manager.sosAlertStream;
});

