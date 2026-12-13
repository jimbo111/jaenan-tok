import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Spring-animated floating bottom tray with drag-to-dismiss.
///
/// Flutter port of reactiive.io "action-tray" — a playful alternative to
/// [showModalBottomSheet]. Floats above the bottom edge (inset 16dp each side),
/// uses a spring for the slide-in, and interpolates its border radius while
/// the user drags so the card visually "opens up" as it's pulled down.
///
/// Drag past 100px or release with velocity > 500px/s to dismiss.
Future<T?> showJaenanActionTray<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxHeightFraction = 0.75,
  bool barrierDismissible = true,
}) {
  final barrierLabel = AppLocalizations.of(context)!.closeBarrierLabel;
  return Navigator.of(context, rootNavigator: true).push<T>(
    _JaenanActionTrayRoute<T>(
      builder: builder,
      maxHeightFraction: maxHeightFraction,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
    ),
  );
}

class _JaenanActionTrayRoute<T> extends PopupRoute<T> {
  _JaenanActionTrayRoute({
    required this.builder,
    required this.maxHeightFraction,
    this.barrierDismissible = true,
    required String barrierLabel,
  }) : _barrierLabel = barrierLabel;

  final WidgetBuilder builder;
  final double maxHeightFraction;
  final String _barrierLabel;
  @override
  final bool barrierDismissible;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.25);

  @override
  String? get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _ActionTrayScaffold(
      animation: animation,
      maxHeightFraction: maxHeightFraction,
      onClose: () {
        if (isCurrent) Navigator.of(context).pop();
      },
      child: Builder(builder: builder),
    );
  }
}

class _ActionTrayScaffold extends StatefulWidget {
  const _ActionTrayScaffold({
    required this.animation,
    required this.child,
    required this.onClose,
    required this.maxHeightFraction,
  });

  final Animation<double> animation;
  final Widget child;
  final VoidCallback onClose;
  final double maxHeightFraction;

  @override
  State<_ActionTrayScaffold> createState() => _ActionTrayScaffoldState();
}

class _ActionTrayScaffoldState extends State<_ActionTrayScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dragController;

  static const double _dismissDistance = 100;
  static const double _dismissVelocity = 500;

  @override
  void initState() {
    super.initState();
    _dragController = AnimationController.unbounded(vsync: this)
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _dragController.dispose();
    super.dispose();
  }

  double get _dragOffset => _dragController.value;

  void _onDragStart(DragStartDetails _) {
    _dragController.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    // Rubber-band upward, free downward (dismissal direction).
    final next = (_dragOffset + details.delta.dy).clamp(-20.0, double.infinity);
    _dragController.value = next;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond.dy;
    if (_dragOffset > _dismissDistance || velocity > _dismissVelocity) {
      widget.onClose();
      return;
    }
    _dragController.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 180, damping: 18),
        _dragOffset,
        0,
        -velocity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * widget.maxHeightFraction;

    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final t = Curves.easeOutBack.transform(widget.animation.value);
        // Slide in from 500px below resting position.
        final entryOffset = (1 - t) * 500;
        final translateY = entryOffset + _dragOffset;

        // Radius "opens up" slightly as the user drags down — 20 → 28.
        final dragProgress = (_dragOffset / _dismissDistance).clamp(0.0, 1.0);
        final radius = JRadius.xl + dragProgress * 8;

        return Stack(
          children: [
            // Extra tap layer so the drag gesture doesn't steal taps from
            // PopupRoute's own barrier detector in all platforms.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.onClose,
              ),
            ),
            Positioned(
              left: JSpacing.lg,
              right: JSpacing.lg,
              // 키보드가 올라와 있으면 viewInsets.bottom(키보드 높이)만큼 띄운다.
              // padding.bottom(홈 인디케이터 등)과 비교해 더 큰 값 사용.
              bottom: JSpacing.xl +
                  (media.viewInsets.bottom > media.padding.bottom
                      ? media.viewInsets.bottom
                      : media.padding.bottom),
              child: Transform.translate(
                offset: Offset(0, translateY),
                child: GestureDetector(
                  onVerticalDragStart: _onDragStart,
                  onVerticalDragUpdate: _onDragUpdate,
                  onVerticalDragEnd: _onDragEnd,
                  child: _TrayCard(
                    radius: radius,
                    maxHeight: maxHeight,
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TrayCard extends StatelessWidget {
  const _TrayCard({
    required this.radius,
    required this.child,
    required this.maxHeight,
  });

  final double radius;
  final Widget child;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(radius),
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: JOpacity.faint),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              JSpacing.xxl,
              JSpacing.md,
              JSpacing.xxl,
              JSpacing.xxl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface
                        .withValues(alpha: JOpacity.faint),
                    borderRadius: BorderRadius.circular(JRadius.xs),
                  ),
                ),
                const SizedBox(height: JSpacing.lg),
                // Scroll instead of overflowing with large text. Clamping
                // physics only claims the drag when content actually
                // overflows, so drag-to-dismiss keeps working otherwise.
                Flexible(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: child,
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
