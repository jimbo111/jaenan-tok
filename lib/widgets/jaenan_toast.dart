import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Stacked toast system — Flutter port of reactiive.io "clerk-toast".
///
/// Toasts appear at the bottom of the screen. The newest is fully visible;
/// older ones peek above with reduced opacity + scale. Swipe any toast left
/// to dismiss it individually, or let them auto-dismiss after a timeout.
///
/// Wrap the app in [JaenanToastHost]. Show a toast with
/// [JaenanToast.show(context, ...)] or via the controller.
class JaenanToast {
  JaenanToast._();

  /// Shows a toast at the bottom of the screen. Returns the toast's id,
  /// which can be passed to [dismiss] to remove it programmatically.
  static int show(
    BuildContext context, {
    required String title,
    String? subtitle,
    IconData? icon,
    Color? accent,
    Duration? autoDismiss = const Duration(seconds: 4),
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final host = _JaenanToastHostState._of(context);
    return host.push(
      _ToastEntry(
        title: title,
        subtitle: subtitle,
        icon: icon,
        accent: accent,
        autoDismiss: autoDismiss,
        onTap: onTap,
        trailing: trailing,
      ),
    );
  }

  static void dismiss(BuildContext context, int id) {
    _JaenanToastHostState._of(context).dismissById(id);
  }

  static void dismissAll(BuildContext context) {
    _JaenanToastHostState._of(context).dismissAll();
  }
}

// ---------------------------------------------------------------------------
// Host
// ---------------------------------------------------------------------------

/// Root-level wrapper that renders toasts in an Overlay above the app.
class JaenanToastHost extends StatefulWidget {
  const JaenanToastHost({super.key, required this.child});
  final Widget child;

  @override
  State<JaenanToastHost> createState() => _JaenanToastHostState();
}

class _JaenanToastHostState extends State<JaenanToastHost> {
  /// Toasts are stored newest-first (index 0 = newest, top of stack).
  final List<_ActiveToast> _toasts = [];
  int _nextId = 0;

  static _JaenanToastHostState _of(BuildContext context) {
    final state = context.findAncestorStateOfType<_JaenanToastHostState>();
    assert(
      state != null,
      'JaenanToast.show requires a JaenanToastHost ancestor',
    );
    return state!;
  }

  int push(_ToastEntry entry) {
    final id = _nextId++;
    final active = _ActiveToast(id: id, entry: entry);
    setState(() => _toasts.insert(0, active));

    final auto = entry.autoDismiss;
    if (auto != null) {
      active.timer = Timer(auto, () => dismissById(id));
    }
    return id;
  }

  void dismissById(int id) {
    final idx = _toasts.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    _toasts[idx].timer?.cancel();
    setState(() => _toasts.removeAt(idx));
  }

  void dismissAll() {
    for (final t in _toasts) {
      t.timer?.cancel();
    }
    setState(_toasts.clear);
  }

  @override
  void dispose() {
    // Pending auto-dismiss timers would otherwise call setState on a
    // disposed host.
    for (final t in _toasts) {
      t.timer?.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        // Toast layer — hit-test only where toasts are painted.
        IgnorePointer(
          ignoring: _toasts.isEmpty,
          child: _ToastStack(toasts: List.of(_toasts), onDismiss: dismissById),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stack renderer
// ---------------------------------------------------------------------------

class _ToastStack extends StatelessWidget {
  const _ToastStack({required this.toasts, required this.onDismiss});
  final List<_ActiveToast> toasts;
  final void Function(int id) onDismiss;

  // Max fully-rendered toasts; older ones still stack but hide their content.
  static const int _maxVisible = 3;

  @override
  Widget build(BuildContext context) {
    // Sit above the keyboard when it is open; otherwise above the home
    // indicator. Without this an incoming SOS toast is hidden while typing.
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final padding = MediaQuery.paddingOf(context).bottom;
    final bottomInset = viewInsets > padding ? viewInsets : padding;
    return Stack(
      children: [
        // Render newest last so it paints on top.
        for (int i = toasts.length - 1; i >= 0; i--)
          _StackedToastItem(
            key: ValueKey(toasts[i].id),
            toast: toasts[i],
            depth: i,
            hidden: i >= _maxVisible,
            bottomInset: bottomInset,
            onDismiss: () => onDismiss(toasts[i].id),
          ),
      ],
    );
  }
}

class _StackedToastItem extends StatefulWidget {
  const _StackedToastItem({
    super.key,
    required this.toast,
    required this.depth,
    required this.hidden,
    required this.bottomInset,
    required this.onDismiss,
  });

  final _ActiveToast toast;
  final int depth; // 0 = newest, top of visual stack
  final bool hidden;
  final double bottomInset;
  final VoidCallback onDismiss;

  @override
  State<_StackedToastItem> createState() => _StackedToastItemState();
}

class _StackedToastItemState extends State<_StackedToastItem>
    with TickerProviderStateMixin {
  late final AnimationController _entry;
  late final AnimationController _swipeOut;
  double _dragX = 0;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _swipeOut = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entry.isDismissed) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _entry.value = 1;
      } else {
        _entry.forward();
      }
    }
  }

  @override
  void dispose() {
    // Both controllers are owned by this state so an auto-dismiss that
    // unmounts the toast mid-swipe cannot leave an active ticker behind.
    _entry.dispose();
    _swipeOut.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    // Only allow left-swipe for dismissal.
    if (d.delta.dx > 0 && _dragX >= 0) return;
    setState(() => _dragX += d.delta.dx);
  }

  void _onDragEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dx;
    if (_dragX < -60 || v < -500) {
      _dismissSwipe();
    } else {
      setState(() => _dragX = 0);
    }
  }

  Future<void> _dismissSwipe() async {
    if (_dismissing) return;
    _dismissing = true;
    // Accelerate the swipe out.
    final width = MediaQuery.sizeOf(context).width;
    final start = _dragX;
    _swipeOut.addListener(() {
      setState(
        () => _dragX = start + (-(width + 100) - start) * _swipeOut.value,
      );
    });
    await _swipeOut.forward().orCancel.catchError((_) {});
    if (mounted) widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    // Depth-based offsets: newest sits at baseline; each older peeks upward.
    final depthOffset = widget.depth * 10.0;
    final depthScale = 1.0 - (widget.depth * 0.04).clamp(0.0, 0.2);
    final depthOpacity = widget.hidden
        ? 0.0
        : (1.0 - widget.depth * 0.25).clamp(0.25, 1.0);

    final card = Semantics(
      // Announce new toasts (SOS alerts) and expose the swipe-only dismissal
      // as an accessibility action.
      liveRegion: widget.depth == 0,
      onDismiss: _dismissSwipe,
      child: GestureDetector(
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: _ToastCard(
          entry: widget.toast.entry,
          onTap: widget.toast.entry.onTap,
        ),
      ),
    );

    return Positioned(
      left: screenW * 0.05,
      right: screenW * 0.05,
      bottom: widget.bottomInset + JSpacing.lg + depthOffset,
      // Hidden toasts still peek above the stack; keep them from swallowing
      // taps meant for the app underneath.
      child: IgnorePointer(
        ignoring: widget.hidden,
        child: AnimatedBuilder(
          animation: _entry,
          child: card,
          builder: (context, child) {
            final entryT = Curves.easeOutCubic.transform(_entry.value);
            // Entry offset: slide up from below baseline.
            final entryOffset = (1 - entryT) * 80;
            return Opacity(
              opacity: depthOpacity * entryT,
              child: Transform.translate(
                offset: Offset(_dragX, entryOffset),
                child: Transform.scale(
                  alignment: Alignment.bottomCenter,
                  scale: depthScale,
                  child: child,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({required this.entry, this.onTap});
  final _ToastEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = entry.accent ?? theme.colorScheme.primary;
    // Dark pill style matching clerk-toast (always dark regardless of theme).
    const bg = Color(0xFF1A1A1C);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(JRadius.xl + 4),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(JRadius.xl + 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: JSpacing.lg,
            vertical: JSpacing.md,
          ),
          child: Row(
            children: [
              if (entry.icon != null) ...[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(entry.icon, color: accent, size: 20),
                ),
                const SizedBox(width: JSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      entry.title,
                      style: JTextStyle.bodyLargeSemibold.copyWith(
                        color: Colors.white,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (entry.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        entry.subtitle!,
                        style: JTextStyle.caption.copyWith(
                          color: Colors.white.withValues(alpha: JOpacity.hint),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (entry.trailing != null) ...[
                const SizedBox(width: JSpacing.sm),
                entry.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Models
// ---------------------------------------------------------------------------

class _ToastEntry {
  _ToastEntry({
    required this.title,
    this.subtitle,
    this.icon,
    this.accent,
    this.autoDismiss,
    this.onTap,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? accent;
  final Duration? autoDismiss;
  final VoidCallback? onTap;
  final Widget? trailing;
}

class _ActiveToast {
  _ActiveToast({required this.id, required this.entry});
  final int id;
  final _ToastEntry entry;
  Timer? timer;
}
