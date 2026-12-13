import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'find_me_effects.dart';

/// WCAG 2.3.1 (Three Flashes or Below Threshold): content must not flash
/// more than three times in any one-second period, the limit below which
/// flashing is not known to trigger photosensitive seizures.
const int maxFlashesPerSecond = 3;

/// How long the screen stays white, then black. One flash is one
/// white-black pair, so this gives two flashes per second, under the limit
/// with room for timer jitter.
const Duration strobePhase = Duration(milliseconds: 250);

/// Full-screen "find me" signal for someone who is trapped: a looping siren
/// and a white/black screen strobe, with the screen kept awake and bright.
///
/// Needs no peers and no network. Everything stops when the screen is
/// closed or the app leaves the foreground.
class FindMeScreen extends StatefulWidget {
  const FindMeScreen({super.key, this.effects});

  /// Sound, wakelock and brightness. Tests pass a fake.
  final FindMeEffects? effects;

  static Route<void> route() => MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const FindMeScreen(),
      );

  @override
  State<FindMeScreen> createState() => _FindMeScreenState();
}

class _FindMeScreenState extends State<FindMeScreen>
    with WidgetsBindingObserver {
  late final FindMeEffects _effects = widget.effects ?? DeviceFindMeEffects();
  Timer? _strobe;
  bool _white = true;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _effects.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStrobe();
  }

  @override
  void didChangeAccessibilityFeatures() => setState(_syncStrobe);

  /// Android reports "remove animations" through MediaQuery; iOS reports
  /// Reduce Motion only as a platform accessibility feature.
  bool get _reduceMotion =>
      MediaQuery.disableAnimationsOf(context) ||
      View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

  /// Reduce motion: a steady white screen instead of a strobe.
  void _syncStrobe() {
    if (_reduceMotion) {
      _strobe?.cancel();
      _strobe = null;
      _white = true;
    } else {
      _strobe ??= Timer.periodic(strobePhase, (_) {
        setState(() => _white = !_white);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` also covers the notification shade and system dialogs;
    // only a real move to the background ends the signal.
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      return;
    }
    _close();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _strobe?.cancel();
    _effects.stop();
    // After a system back this route is already on its way out; popping
    // again would remove the page underneath.
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _strobe?.cancel();
    // Covers system back and any other way the route is removed.
    _effects.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _white ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('find-me-strobe'),
        backgroundColor: _white ? Colors.white : Colors.black,
        body: SafeArea(
          minimum: const EdgeInsets.all(JSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A fixed dark panel, so the text keeps its contrast in both
              // strobe phases instead of flashing with the background.
              Container(
                padding: const EdgeInsets.all(JSpacing.lg),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(JRadius.lg),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l.findMeActiveTitle,
                        style: JTextStyle.titleLarge.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: JSpacing.sm),
                    Text(
                      // Android plays the siren on the alarm stream, which
                      // the volume buttons do not usually control.
                      defaultTargetPlatform == TargetPlatform.android
                          ? l.findMeVolumeHintAndroid
                          : l.findMeVolumeHint,
                      style: JTextStyle.bodyMedium.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _close,
                style: FilledButton.styleFrom(
                  backgroundColor: JColors.emergency,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(96),
                  textStyle: JTextStyle.displayMedium,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(JRadius.xl),
                  ),
                ),
                icon: const Icon(Icons.stop_rounded, size: JIconSize.xxl),
                label: Text(l.findMeStop),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
