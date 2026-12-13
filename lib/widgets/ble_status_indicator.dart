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

        final pill = _StatusPill(
          icon: icon,
          color: color,
          text: text,
          semanticLabel: l.bleStatusSemantic(text),
        );

        // When BLE is off, wrap the pill in a GestureDetector that opens
        // system settings so the user can enable Bluetooth directly.
        if (isPoweredOff) {
          return Tooltip(
            message: l.enableBluetooth,
            child: Semantics(
              button: true,
              onTapHint: l.enableBluetooth,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openAppSettings(),
                // Pad the short pill up to a 48dp tap target.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(widthFactor: 1, child: pill),
                ),
              ),
            ),
          );
        }

        return isScanning ? _PulsingWidget(child: pill) : pill;
      },
      loading: () => _StatusPill(
        icon: Icons.bluetooth,
        color: JColors.disconnected,
        text: l.bleStatusIdle,
      ),
      // Keep the pill shape in error state to prevent layout shift.
      error: (_, _) => _StatusPill(
        icon: Icons.bluetooth_disabled,
        color: Theme.of(context).colorScheme.error,
        text: l.bleStatusErrorShort,
        semanticLabel: l.bleStatusError,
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

/// Status pill: icon + text so the state never depends on color alone.
///
/// The pill paints an opaque surface-based background, so it stays legible
/// on colored app bars (the emergency channel uses a red one), and the
/// foreground is adjusted to meet 4.5:1 against that background.
class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.color,
    required this.text,
    this.semanticLabel,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final background = Color.alphaBlend(
      color.withValues(alpha: JOpacity.faint),
      surface,
    );
    final foreground = JColors.legibleOn(color, background);

    // App bar actions get unbounded width, so without a cap the pill grows
    // with text scale and overflows the bar on narrow screens. Text scaling
    // is clamped and the width capped so long labels ellipsize; the full
    // label stays available to screen readers.
    return Semantics(
      label: semanticLabel ?? text,
      excludeSemantics: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 168),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: JSpacing.md,
              vertical: JSpacing.xsm,
            ),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(JRadius.lg),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: JIconSize.xs, color: foreground),
                const SizedBox(width: JSpacing.xsm),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JTextStyle.label.copyWith(color: foreground),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
      value: 1,
    );
    _opacity = Tween<double>(begin: 0.45, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // An endless pulse is exactly what "reduce motion" asks to avoid.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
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
