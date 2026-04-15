import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/app_localizations.dart';
import '../providers/mesh_providers.dart';
import '../theme/app_theme.dart';

/// 블루투스 권한 요청 화면
///
/// Android 12+ : BLUETOOTH_SCAN / BLUETOOTH_ADVERTISE / BLUETOOTH_CONNECT 런타임 요청.
/// iOS         : CoreBluetooth 초기화 시 시스템 다이얼로그가 자동으로 뜨므로,
///               사용자에게 왜 권한이 필요한지 먼저 안내하고 "계속하기" 버튼으로 진행.
class PermissionScreen extends ConsumerStatefulWidget {
  const PermissionScreen({super.key});

  @override
  ConsumerState<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends ConsumerState<PermissionScreen> {
  bool _requesting = false;
  bool _permanentlyDenied = false;

  Future<void> _requestPermissions() async {
    setState(() {
      _requesting = true;
      _permanentlyDenied = false;
    });

    bool granted;

    if (Platform.isAndroid) {
      // Android 12+ 런타임 권한 일괄 요청
      // POST_NOTIFICATIONS는 Android 13+(API 33)부터 런타임 요청 필요
      final results = await [
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
        Permission.notification,
      ].request();

      final anyPermanentlyDenied = results.values
          .any((s) => s == PermissionStatus.permanentlyDenied);

      // BLE 권한만 필수 — 알림 거부는 허용 (포그라운드 서비스는 여전히 작동)
      final blePermissions = [
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
      ];
      granted = blePermissions
          .every((p) => results[p] == PermissionStatus.granted);

      // BLE 권한이 영구 거부된 경우에만 설정 안내
      final bleAnyPermanentlyDenied = blePermissions
          .any((p) => results[p] == PermissionStatus.permanentlyDenied);

      if ((bleAnyPermanentlyDenied || anyPermanentlyDenied) && !granted) {
        setState(() {
          _permanentlyDenied = true;
          _requesting = false;
        });
        return;
      }
    } else {
      // iOS: 시스템 다이얼로그는 CoreBluetooth 첫 사용 시 자동으로 뜸.
      // 이 버튼은 단순히 메시 초기화로 진행시키는 역할.
      granted = true;
    }

    setState(() => _requesting = false);

    if (granted) {
      ref.read(blePermissionProvider.notifier).markGranted();
    }
  }

  Future<void> _openSettings() async {
    await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: JSpacing.xxxl, vertical: JSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 2),

              // 단계 안내 레이블
              Text(
                l.permissionHeader,
                style: JTextStyle.caption.copyWith(
                  color: colors.tertiary,
                  letterSpacing: 0.5,
                ),
                textAlign: TextAlign.center,
              )
                  .animate()
                  .fadeIn(duration: 400.ms),
              const SizedBox(height: JSpacing.xl),

              // 권한 아이콘 3개 수평 배열 — 온보딩과 차별화된 레이아웃
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _PermissionIconBadge(
                    icon: Icons.bluetooth_searching,
                    color: colors.tertiaryContainer,
                    iconColor: colors.onTertiaryContainer,
                  )
                      .animate()
                      .fadeIn(duration: 400.ms, delay: 100.ms)
                      .scale(
                        begin: const Offset(0.7, 0.7),
                        end: const Offset(1, 1),
                        duration: 400.ms,
                        delay: 100.ms,
                        curve: Curves.easeOutBack,
                      ),
                  const SizedBox(width: JSpacing.lg),
                  _PermissionIconBadge(
                    icon: Icons.cell_tower,
                    color: colors.tertiaryContainer,
                    iconColor: colors.onTertiaryContainer,
                    large: true,
                  )
                      .animate()
                      .fadeIn(duration: 400.ms, delay: 50.ms)
                      .scale(
                        begin: const Offset(0.7, 0.7),
                        end: const Offset(1, 1),
                        duration: 400.ms,
                        delay: 50.ms,
                        curve: Curves.easeOutBack,
                      ),
                  const SizedBox(width: JSpacing.lg),
                  _PermissionIconBadge(
                    icon: Icons.notifications_outlined,
                    color: colors.tertiaryContainer,
                    iconColor: colors.onTertiaryContainer,
                  )
                      .animate()
                      .fadeIn(duration: 400.ms, delay: 100.ms)
                      .scale(
                        begin: const Offset(0.7, 0.7),
                        end: const Offset(1, 1),
                        duration: 400.ms,
                        delay: 100.ms,
                        curve: Curves.easeOutBack,
                      ),
                ],
              ),
              const SizedBox(height: JSpacing.xxxl),

              // 앱 이름
              Text(
                l.appTitle,
                style: JTextStyle.displayLarge,
              )
                  .animate()
                  .fadeIn(duration: 400.ms, delay: 200.ms)
                  .slideY(begin: 0.08, end: 0, duration: 400.ms, delay: 200.ms),
              const SizedBox(height: JSpacing.lg),

              // 설명
              Text(
                l.permissionSubtitle,
                style: JTextStyle.titleMedium,
                textAlign: TextAlign.center,
              )
                  .animate()
                  .fadeIn(duration: 400.ms, delay: 280.ms)
                  .slideY(begin: 0.08, end: 0, duration: 400.ms, delay: 280.ms),
              const SizedBox(height: JSpacing.md),

              Text(
                l.permissionDescription,
                style: JTextStyle.bodyMediumLoose.copyWith(
                  color: colors.onSurface.withValues(alpha: JOpacity.elevated),
                ),
                textAlign: TextAlign.center,
              )
                  .animate()
                  .fadeIn(duration: 400.ms, delay: 360.ms)
                  .slideY(begin: 0.08, end: 0, duration: 400.ms, delay: 360.ms),
              const SizedBox(height: JSpacing.xxxl),

              // 권한 항목 목록 (Android에만 표시)
              if (Platform.isAndroid) ...[
                _PermissionItem(
                  icon: Icons.search,
                  label: l.permBtScan,
                  description: l.permBtScanDesc,
                  colors: colors,
                )
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 440.ms)
                    .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 440.ms),
                const SizedBox(height: JSpacing.sm),
                _PermissionItem(
                  icon: Icons.cell_tower,
                  label: l.permBtAdvertise,
                  description: l.permBtAdvertiseDesc,
                  colors: colors,
                )
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 510.ms)
                    .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 510.ms),
                const SizedBox(height: JSpacing.sm),
                _PermissionItem(
                  icon: Icons.link,
                  label: l.permBtConnect,
                  description: l.permBtConnectDesc,
                  colors: colors,
                )
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 580.ms)
                    .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 580.ms),
                const SizedBox(height: JSpacing.sm),
                _PermissionItem(
                  icon: Icons.notifications_outlined,
                  label: l.permNotification,
                  description: l.permNotificationDesc,
                  colors: colors,
                )
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 650.ms)
                    .slideY(begin: 0.1, end: 0, duration: 400.ms, delay: 650.ms),
                const SizedBox(height: JSpacing.xxxl),
              ],

              // 영구 거부 안내
              if (_permanentlyDenied) ...[
                Container(
                  padding: const EdgeInsets.all(JSpacing.lg),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(JRadius.md),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: colors.onErrorContainer),
                      const SizedBox(width: JSpacing.md),
                      Expanded(
                        child: Text(
                          l.permDeniedError,
                          style: JTextStyle.bodyMediumLoose.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: JSpacing.lg),
              ],

              const Spacer(flex: 3),

              // 주요 액션 버튼
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _requesting
                      ? null
                      : (_permanentlyDenied ? _openSettings : _requestPermissions),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: JSpacing.lg),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(JRadius.md),
                    ),
                  ),
                  child: _requesting
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: colors.onPrimary,
                          ),
                        )
                      : Text(
                          _permanentlyDenied ? l.openSettings : l.continue_,
                          style: JTextStyle.titleMedium,
                        ),
                ),
              ),
              const SizedBox(height: JSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}

/// 권한 화면 상단에 배치하는 원형 아이콘 뱃지
class _PermissionIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color iconColor;
  final bool large;

  const _PermissionIconBadge({
    required this.icon,
    required this.color,
    required this.iconColor,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = large ? 80.0 : 60.0;
    final iconSize = large ? 40.0 : 28.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: iconSize, color: iconColor),
    );
  }
}

class _PermissionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final ColorScheme colors;

  const _PermissionItem({
    required this.icon,
    required this.label,
    required this.description,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: JSpacing.lg, vertical: JSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(JRadius.sm),
      ),
      child: Row(
        children: [
          Icon(icon, size: JIconSize.md, color: colors.tertiary),
          const SizedBox(width: JSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: JTextStyle.bodySmallSemibold.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                Text(
                  description,
                  style: JTextStyle.caption.copyWith(
                    color: colors.onSurface.withValues(alpha: JOpacity.secondary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
