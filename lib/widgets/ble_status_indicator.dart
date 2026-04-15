import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/app_localizations.dart';
import '../models/bluetooth_state.dart';
import '../providers/mesh_providers.dart';
import '../theme/app_theme.dart';

/// 블루투스 상태 표시기
class BleStatusIndicator extends ConsumerWidget {
  const BleStatusIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateAsync = ref.watch(bluetoothStateProvider);
    final peersAsync = ref.watch(connectedPeersProvider);
    final l = AppLocalizations.of(context)!;

    return stateAsync.when(
      data: (state) {
        final peerCount = peersAsync.valueOrNull?.length ?? 0;
        final (icon, color, text) = _stateDisplay(state, peerCount, l);
        final isScanning =
            state == BleMeshBluetoothState.authorized && peerCount == 0;
        final isPoweredOff = state == BleMeshBluetoothState.poweredOff;

        final pill = Semantics(
          label: l.bleStatusSemantic(text),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: JSpacing.md,
              vertical: JSpacing.xsm,
            ),
            decoration: BoxDecoration(
              color: color.withValues(alpha: JOpacity.faint),
              borderRadius: BorderRadius.circular(JRadius.lg),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: JIconSize.xs, color: color),
                const SizedBox(width: JSpacing.xsm),
                Text(
                  text,
                  style: JTextStyle.label.copyWith(color: color),
                ),
              ],
            ),
          ),
        );

        // When BLE is off, wrap the pill in a GestureDetector that opens
        // system settings so the user can enable Bluetooth directly.
        if (isPoweredOff) {
          return Tooltip(
            message: l.enableBluetooth,
            child: GestureDetector(
              onTap: () => openAppSettings(),
              child: pill,
            ),
          );
        }

        return isScanning ? _PulsingWidget(child: pill) : pill;
      },
      loading: () => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: JSpacing.md,
          vertical: JSpacing.xsm,
        ),
        decoration: BoxDecoration(
          color: JColors.disconnected.withValues(alpha: JOpacity.faint),
          borderRadius: BorderRadius.circular(JRadius.lg),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bluetooth, size: JIconSize.xs, color: JColors.disconnected),
            const SizedBox(width: JSpacing.xsm),
            Text(l.bleStatusIdle, style: JTextStyle.label.copyWith(
              color: JColors.disconnected,
            )),
          ],
        ),
      ),
      // Keep the pill shape in error state to prevent layout shift.
      error: (_, _) => Semantics(
        label: l.bleStatusError,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: JSpacing.md,
            vertical: JSpacing.xsm,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.error.withValues(alpha: JOpacity.faint),
            borderRadius: BorderRadius.circular(JRadius.lg),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bluetooth_disabled,
                size: JIconSize.xs,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(width: JSpacing.xsm),
              Text(
                l.bleStatusErrorShort,
                style: JTextStyle.label.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (IconData, Color, String) _stateDisplay(
      BleMeshBluetoothState state, int peerCount, AppLocalizations l) {
    switch (state) {
      case BleMeshBluetoothState.authorized:
        if (peerCount > 0) {
          return (
            Icons.bluetooth_connected,
            JColors.connected,
            l.peersConnectedCount(peerCount),
          );
        }
        return (Icons.bluetooth_searching, JColors.searching, l.bleStatusSearching);
      case BleMeshBluetoothState.poweredOff:
        return (Icons.bluetooth_disabled, JColors.emergency, l.bleStatusOff);
      case BleMeshBluetoothState.denied:
        return (Icons.bluetooth_disabled, JColors.warning, l.bleStatusPermRequired);
      case BleMeshBluetoothState.unsupported:
        return (Icons.error_outline, JColors.emergency, l.bleStatusUnsupported);
      case BleMeshBluetoothState.notDetermined:
        return (Icons.bluetooth, JColors.disconnected, l.bleStatusInitializing);
    }
  }
}

/// 부드러운 펄스 애니메이션 — 검색 중 상태 표시
class _PulsingWidget extends StatefulWidget {
  final Widget child;
  const _PulsingWidget({required this.child});

  @override
  State<_PulsingWidget> createState() => _PulsingWidgetState();
}

class _PulsingWidgetState extends State<_PulsingWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.45, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}
