import 'dart:io';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 포그라운드 서비스 래퍼 — Android 백그라운드 BLE 유지용
///
/// Doze 모드에서 Android가 BLE 스캔을 강제 종료하는 것을 막기 위해
/// 포그라운드 서비스를 실행하여 프로세스를 살려 둡니다.
/// 실제 BLE 작업은 flutter_blue_plus / ble_peripheral이 담당하며,
/// 이 서비스는 프로세스 생존만 보장합니다.
///
/// iOS에서는 아무 작업도 하지 않습니다 (플랫폼 무관 안전 호출).
@pragma('vm:entry-point')
void _foregroundTaskCallback() {
  // 태스크 핸들러가 반드시 등록되어야 합니다.
  // 이 콜백은 격리된 Isolate에서 실행되므로 최소화합니다.
  FlutterForegroundTask.setTaskHandler(_BleKeepAliveHandler());
}

class _BleKeepAliveHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // BLE 작업은 메인 Isolate에서 수행 — 여기서는 아무것도 안 함
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // 반복 이벤트 불필요 — 서비스 생존이 목적
  }

  @override
  Future<void> onDestroy(DateTime timestamp) async {}
}

/// 포그라운드 서비스 시작/중지를 담당하는 싱글턴
class ForegroundTaskService {
  ForegroundTaskService._();
  static final ForegroundTaskService instance = ForegroundTaskService._();

  bool _initialized = false;

  /// 저장된 언어 코드를 읽어 반환합니다. 없으면 'ko'를 기본값으로 사용합니다.
  Future<String> _langCode() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('app_locale');
    if (stored != null) return stored;
    // 기기 언어가 저장된 설정이 없을 때 기본값으로 사용
    final deviceLang = Platform.localeName.split('_').first;
    const supported = {'ko', 'en', 'ja', 'zh'};
    return supported.contains(deviceLang) ? deviceLang : 'ko';
  }

  static String _notificationText(String lang) => switch (lang) {
        'en' => 'Bluetooth mesh network active',
        'ja' => 'Bluetoothメッシュネットワーク稼働中',
        'zh' => '蓝牙网状网络运行中',
        _ => '블루투스 메시 네트워크 활성 중',
      };

  static String _channelDescription(String lang) => switch (lang) {
        'en' => 'Maintains the Bluetooth mesh network',
        'ja' => 'Bluetoothメッシュネットワークを維持します',
        'zh' => '维持蓝牙网状网络',
        _ => '블루투스 메시 네트워크를 유지합니다',
      };

  /// FlutterForegroundTask 초기화 (앱 시작 시 한 번만 호출)
  Future<void> initialize() async {
    if (!Platform.isAndroid) return;
    if (_initialized) return;
    _initialized = true;

    final lang = await _langCode();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'jaenan_tok_ble',
        channelName: '재난톡 BLE',
        channelDescription: _channelDescription(lang),
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        allowWifiLock: false,
      ),
    );
  }

  /// 포그라운드 서비스 시작
  ///
  /// [MeshManager.start]에서 호출합니다.
  /// 이미 실행 중이면 알림 텍스트를 갱신합니다.
  Future<void> start() async {
    if (!Platform.isAndroid) return;
    await initialize();

    final lang = await _langCode();
    final notifText = _notificationText(lang);

    final isRunning = await FlutterForegroundTask.isRunningService;
    if (isRunning) {
      await FlutterForegroundTask.updateService(
        notificationTitle: '재난톡',
        notificationText: notifText,
        notificationIcon: const NotificationIcon(
          metaDataName: 'com.jaenantok.jaenan_tok.notification_icon',
        ),
      );
      return;
    }

    await FlutterForegroundTask.startService(
      serviceId: 1001,
      notificationTitle: '재난톡',
      notificationText: notifText,
      notificationIcon: const NotificationIcon(
        metaDataName: 'com.jaenantok.jaenan_tok.notification_icon',
      ),
      callback: _foregroundTaskCallback,
    );
  }

  /// 포그라운드 서비스 중지
  ///
  /// [MeshManager.stop]에서 호출합니다.
  Future<void> stop() async {
    if (!Platform.isAndroid) return;
    await FlutterForegroundTask.stopService();
  }
}
