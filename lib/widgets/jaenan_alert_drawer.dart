import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Morphing "alert drawer" — a pill button that expands into a full warning
/// card when first tapped, then sends/confirms on the second tap.
///
/// Flutter port of reactiive.io "alert-drawer". Designed for high-stakes
/// confirmations (e.g. SOS broadcast) where a destructive primary action
/// should not be buried behind a plain AlertDialog.
///
/// Usage:
/// ```dart
/// final confirmed = await showJaenanAlertDrawer(
///   context: context,
///   title: 'SOS 구조 요청',
///   description: '긴급 채널에 위치와 함께 SOS 메시지를 전송합니다.',
///   buttonLabel: '전송',
///   icon: Icons.emergency,
/// );
/// ```
Future<bool> showJaenanAlertDrawer({
  required BuildContext context,
  required String title,
  required String description,
  required String buttonLabel,
  IconData icon = Icons.warning_amber_rounded,
  Color? accentColor,
  bool barrierDismissible = true,
}) async {
  final barrierLabel = AppLocalizations.of(context)!.closeBarrierLabel;
  final result = await Navigator.of(context, rootNavigator: true).push<bool>(
    _AlertDrawerRoute(
      title: title,
      description: description,
      buttonLabel: buttonLabel,
      icon: icon,
      accentColor: accentColor,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
    ),
  );
  return result ?? false;
}

class _AlertDrawerRoute extends PopupRoute<bool> {
  _AlertDrawerRoute({
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.icon,
    this.accentColor,
    this.barrierDismissible = true,
    required String barrierLabel,
  }) : _barrierLabel = barrierLabel;

  final String title;
  final String description;
  final String buttonLabel;
  final IconData icon;
  final Color? accentColor;
  final String _barrierLabel;
  @override
  final bool barrierDismissible;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.35);

  @override
  String? get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return FadeTransition(
      opacity: animation,
      // Same route semantics as AlertDialog: screen readers announce the
      // title and keep focus inside the drawer.
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        child: _JaenanAlertDrawer(
          title: title,
          description: description,
          buttonLabel: buttonLabel,
          icon: icon,
          accentColor: accentColor ?? JColors.emergency,
          onConfirm: () => Navigator.of(context).pop(true),
          onCancel: () => Navigator.of(context).pop(false),
        ),
      ),
    );
  }
}

class _JaenanAlertDrawer extends StatefulWidget {
  const _JaenanAlertDrawer({
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.icon,
    required this.accentColor,
    required this.onConfirm,
    required this.onCancel,
  });

  final String title;
  final String description;
  final String buttonLabel;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  State<_JaenanAlertDrawer> createState() => _JaenanAlertDrawerState();
}

class _JaenanAlertDrawerState extends State<_JaenanAlertDrawer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _expanded = false;
  // Set once the close button starts collapsing the card; the confirm pill
  // stays tappable during that animation and must not send anymore.
  bool _closing = false;

  static const double _buttonHeight = 52;
  static const double _cardHeight = 300;
  // Fractions of screen width — button pill, shrunk "cancel" pill, full card.
  static const double _buttonWidthFrac = 0.82;
  static const double _shrunkButtonWidthFrac = 0.4;
  static const double _cardWidthFrac = 0.9;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    );

    // Auto-expand on mount. The first tap is the open gesture done by the
    // caller (they already tapped the outer SOS FAB); expanding here gives
    // immediate feedback when the route appears.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _expanded = true);
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (_closing) return;
    if (!_expanded) {
      setState(() => _expanded = true);
      _controller.forward();
    } else {
      widget.onConfirm();
    }
  }

  Future<void> _collapseThen(VoidCallback after) async {
    if (_closing) return;
    _closing = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 0;
    } else {
      await _controller.reverse().orCancel.catchError((_) {});
    }
    if (mounted) after();
  }

  // Caps so tablet layouts don't stretch the card into an awkward banner.
  static const double _maxCardWidth = 480;
  static const double _maxButtonWidth = 440;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenW = media.size.width;
    final buttonW = (screenW * _buttonWidthFrac).clamp(0.0, _maxButtonWidth);
    final shrunkButtonW = screenW * _shrunkButtonWidthFrac;
    final cardW = (screenW * _cardWidthFrac).clamp(0.0, _maxCardWidth);
    final horizontalInset = (cardW - buttonW) / 2;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // Grow the card with the user's text size so the title and description
    // are not clipped behind the confirm pill, but never past the screen.
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final availableH =
        media.size.height -
        media.padding.vertical -
        media.viewInsets.bottom -
        JSpacing.xxl * 2;
    final cardH = (_cardHeight * (textScale < 1 ? 1 : textScale)).clamp(
      _buttonHeight * 2,
      availableH < _buttonHeight * 2 ? _buttonHeight * 2 : availableH,
    );

    return Center(
      child: AnimatedBuilder(
        animation: _progress,
        builder: (context, _) {
          final p = _progress.value.clamp(0.0, 1.0);
          // delayedProgress (from RN demo) — content fades in after shell morph.
          final d = p * p;
          // Button width: buttonW → shrunkButtonW (stays anchored right).
          final curButtonW = buttonW + (shrunkButtonW - buttonW) * p;
          // Card dimensions.
          final curCardW = buttonW + (cardW - buttonW) * p;
          final curCardH = _buttonHeight + (cardH - _buttonHeight) * p;
          final padding = horizontalInset * p;
          final radius = 50 - padding;

          return SizedBox(
            width: cardW,
            height: cardH,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // --- Morphing white card (behind the button) ---
                Positioned(
                  bottom: 0,
                  left: horizontalInset - (curCardW - buttonW) / 2,
                  width: curCardW,
                  height: curCardH,
                  child: Material(
                    color: Color.lerp(
                      widget.accentColor,
                      theme.colorScheme.surface,
                      p,
                    ),
                    elevation: 12 * p,
                    shadowColor: Colors.black.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(radius),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          padding,
                          padding + d * 10,
                          padding,
                          // Reserve the strip the confirm pill sits on.
                          padding * 2 + _buttonHeight,
                        ),
                        child: Opacity(
                          opacity: d,
                          child: _CardContent(
                            icon: widget.icon,
                            title: widget.title,
                            description: widget.description,
                            accentColor: widget.accentColor,
                            onClose: () => _collapseThen(widget.onCancel),
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // --- Pill button (always on top, morphs width + position) ---
                Positioned(
                  bottom: padding,
                  right: horizontalInset,
                  child: SizedBox(
                    width: curButtonW,
                    height: _buttonHeight,
                    child: Material(
                      color: widget.accentColor,
                      borderRadius: BorderRadius.circular(50),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(50),
                        onTap: _handleTap,
                        child: Center(
                          child: Text(
                            widget.buttonLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JTextStyle.bodyLargeSemibold.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CardContent extends StatelessWidget {
  const _CardContent({
    required this.icon,
    required this.title,
    required this.description,
    required this.accentColor,
    required this.onClose,
    required this.isDark,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accentColor;
  final VoidCallback onClose;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final closeBg = isDark
        ? theme.colorScheme.surfaceContainerHighest
        : const Color(0xFFF3F3F5);
    final descColor = theme.colorScheme.onSurface.withValues(
      alpha: JOpacity.secondary,
    );

    // Scrolls only when the text does not fit (large text, small screens);
    // clamping physics leaves short content inert.
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accentColor, size: 44),
              const Spacer(),
              // 32dp visual chip inside a 48dp tap target.
              Tooltip(
                message: MaterialLocalizations.of(context).closeButtonTooltip,
                child: Semantics(
                  button: true,
                  child: InkResponse(
                    onTap: onClose,
                    radius: 24,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: closeBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: JOpacity.hint,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: JSpacing.md),
          Text(title, style: JTextStyle.titleLarge),
          const SizedBox(height: JSpacing.sm),
          Text(
            description,
            style: JTextStyle.bodyMedium.copyWith(color: descColor),
          ),
        ],
      ),
    );
  }
}
