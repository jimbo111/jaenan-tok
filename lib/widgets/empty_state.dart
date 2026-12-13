import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// 공유 빈 상태 위젯
///
/// 4개 화면에서 중복된 빈 상태 패턴을 통합합니다.
class EmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState> {
  bool _visible = false;
  bool _settled = false;

  @override
  void initState() {
    super.initState();
    // Trigger entrance animation on the next frame so the initial
    // off-screen/transparent position is painted first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _visible = true;
          _settled = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
        ? Duration.zero
        : JDuration.slow;

    // Scrollable so the column does not overflow when the keyboard is open,
    // in landscape, or with large text; still centered when it fits.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: JSpacing.xxxl),
        child: AnimatedOpacity(
          opacity: _visible ? 1.0 : 0.0,
          duration: duration,
          curve: Curves.easeOut,
          child: AnimatedSlide(
            offset: _settled ? Offset.zero : const Offset(0, 0.08),
            duration: duration,
            curve: Curves.easeOut,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Circular background container makes the icon visible in dark mode
                Container(
                  width: JSpacing.massive,
                  height: JSpacing.massive,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    widget.icon,
                    size: JSpacing.massive * 0.55,
                    color: colors.onSurface.withValues(alpha: JOpacity.muted),
                  ),
                ),
                const SizedBox(height: JSpacing.lg),
                Text(
                  widget.title,
                  style: JTextStyle.titleMedium.copyWith(
                    color: colors.onSurface.withValues(alpha: JOpacity.secondary),
                  ),
                  textAlign: TextAlign.center,
                ),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: JSpacing.sm),
                  Text(
                    widget.subtitle!,
                    style: JTextStyle.bodySmall.copyWith(
                      color: colors.onSurface.withValues(alpha: JOpacity.hint),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (widget.action != null) ...[
                  const SizedBox(height: JSpacing.xxl),
                  widget.action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
