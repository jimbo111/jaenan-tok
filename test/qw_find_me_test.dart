
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/features/emergency/emergency_tools_sheet.dart';
import 'package:jaenan_tok/features/emergency/find_me_effects.dart';
import 'package:jaenan_tok/features/emergency/find_me_screen.dart';
import 'package:jaenan_tok/features/emergency/siren_tone.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';

class _FakeEffects implements FindMeEffects {
  int starts = 0;
  int stops = 0;

  bool get running => starts > 0 && stops == 0;

  @override
  Future<void> start() async => starts++;
  @override
  Future<void> stop() async => stops++;
}

Widget _app(Widget home, {bool reduceMotion = false}) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: home,
    );

/// A page with a button that opens the signal, so closing it has somewhere
/// to return to.
Widget _launcher(_FakeEffects effects) => Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => FindMeScreen(effects: effects),
          )),
          child: const Text('open'),
        ),
      ),
    );

Color _strobeColor(WidgetTester tester) => tester
    .widget<Scaffold>(find.byKey(const ValueKey('find-me-strobe')))
    .backgroundColor!;

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  // Page transition; not pumpAndSettle, because the strobe never settles.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('siren tone', () {
    final wav = buildSirenWav();
    final header = ByteData.sublistView(wav);
    final samples = (wav.length - 44) ~/ 2;

    test('is a 16-bit mono PCM WAV', () {
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 16)), 'WAVEfmt ');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
      expect(header.getUint32(4, Endian.little), wav.length - 8);
      expect(header.getUint16(20, Endian.little), 1);
      expect(header.getUint16(22, Endian.little), 1);
      expect(header.getUint32(24, Endian.little), sirenSampleRate);
      expect(header.getUint16(34, Endian.little), 16);
      expect(header.getUint32(40, Endian.little), wav.length - 44);
    });

    test('loops over whole tone pairs and is small enough to generate on '
        'the fly', () {
      expect(samples / sirenSampleRate, 2.0);
      expect(wav.length, lessThan(100 * 1024));
    });

    test('uses full scale and starts every tone at a zero crossing, so '
        'neither the tone change nor the loop clicks', () {
      var peak = 0;
      for (var i = 0; i < samples; i++) {
        final s = header.getInt16(44 + i * 2, Endian.little).abs();
        if (s > peak) peak = s;
      }
      expect(peak, 32767);
      final perTone = sirenSampleRate ~/ 2;
      for (var start = 0; start < samples; start += perTone) {
        expect(header.getInt16(44 + start * 2, Endian.little), 0);
      }
      for (final hz in sirenToneHz) {
        expect(hz * sirenToneDuration.inMilliseconds % 1000, 0,
            reason: '$hz Hz must fit a whole number of cycles');
      }
    });
  });

  test('siren uses the alarm stream on Android and playback on iOS', () {
    // Alarm volume is rarely zero, unlike media volume; the iOS playback
    // category sounds with the silent switch on.
    expect(sirenAudioContext.android.usageType, AndroidUsageType.alarm);
    expect(sirenAudioContext.android.contentType,
        AndroidContentType.sonification);
    expect(sirenAudioContext.iOS.category, AVAudioSessionCategory.playback);
  });

  testWidgets('Android is told the siren follows the alarm volume',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(_app(FindMeScreen(effects: _FakeEffects())));
    expect(find.textContaining('alarm volume'), findsOneWidget);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(FindMeScreen(effects: _FakeEffects())));
    expect(find.textContaining('volume buttons'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  group('strobe', () {
    test('configured rate is under the three-flashes-per-second limit', () {
      final flashesPerSecond = 1000 / (strobePhase.inMilliseconds * 2);
      expect(maxFlashesPerSecond, 3);
      expect(flashesPerSecond, lessThanOrEqualTo(maxFlashesPerSecond));
    });

    testWidgets('never flashes more than three times in any second',
        (tester) async {
      await tester.pumpWidget(_app(FindMeScreen(effects: _FakeEffects())));
      // Sample every 10 ms for 5 s and record when the screen turns white.
      final flashesAt = <int>[];
      var previous = _strobeColor(tester);
      expect(previous, Colors.white);
      for (var ms = 10; ms <= 5000; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        final color = _strobeColor(tester);
        expect(color, anyOf(Colors.white, Colors.black));
        if (color == Colors.white && previous != Colors.white) flashesAt.add(ms);
        previous = color;
      }
      expect(flashesAt, isNotEmpty, reason: 'the screen must strobe');
      for (final start in flashesAt) {
        final inWindow =
            flashesAt.where((t) => t >= start && t < start + 1000).length;
        expect(inWindow, lessThanOrEqualTo(maxFlashesPerSecond));
      }
    });

    testWidgets('reduce motion shows steady white', (tester) async {
      await tester.pumpWidget(
          _app(FindMeScreen(effects: _FakeEffects()), reduceMotion: true));
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(_strobeColor(tester), Colors.white);
      }
    });
  });

  group('platform reduce motion (iOS reports it outside MediaQuery)', () {
    testWidgets('shows steady white', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpWidget(_app(FindMeScreen(effects: _FakeEffects())));
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(_strobeColor(tester), Colors.white);
      }
    });

    testWidgets('turning it on mid-signal stops the strobe, and off resumes',
        (tester) async {
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpWidget(_app(FindMeScreen(effects: _FakeEffects())));
      await tester.pump(strobePhase + const Duration(milliseconds: 10));
      expect(_strobeColor(tester), Colors.black);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await tester.pump();
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(_strobeColor(tester), Colors.white);
      }

      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      await tester.pump(strobePhase + const Duration(milliseconds: 10));
      expect(_strobeColor(tester), Colors.black);
    });
  });

  group('FindMeScreen', () {
    testWidgets('starts the effects once and has a large Stop button',
        (tester) async {
      final effects = _FakeEffects();
      await tester.pumpWidget(_app(_launcher(effects)));
      await _open(tester);

      expect(effects.starts, 1);
      expect(effects.running, isTrue);
      expect(find.text('Find-me signal is on'), findsOneWidget);
      final stop = tester.getSize(find.widgetWithText(FilledButton, 'Stop'));
      expect(stop.height, greaterThanOrEqualTo(96));
      expect(stop.width, greaterThan(200));
    });

    testWidgets('Stop ends everything and closes the screen', (tester) async {
      final effects = _FakeEffects();
      await tester.pumpWidget(_app(_launcher(effects)));
      await _open(tester);

      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();

      expect(effects.running, isFalse);
      expect(find.byType(FindMeScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('going to the background ends everything', (tester) async {
      final effects = _FakeEffects();
      await tester.pumpWidget(_app(_launcher(effects)));
      await _open(tester);

      // A system dialog or the notification shade does not stop it.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(effects.running, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(effects.running, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(FindMeScreen), findsNothing);
    });

    testWidgets('backgrounding during the exit transition stops the effects '
        'but does not pop the page underneath', (tester) async {
      final effects = _FakeEffects();
      await tester.pumpWidget(_app(_launcher(effects)));
      await _open(tester);

      // System back, then the app goes to the background mid-transition.
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(FindMeScreen), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(effects.running, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(FindMeScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removing the screen any other way also stops the effects',
        (tester) async {
      final effects = _FakeEffects();
      await tester.pumpWidget(_app(FindMeScreen(effects: effects)));
      expect(effects.running, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(effects.running, isFalse);
    });
  });

  testWidgets('the emergency tools sheet offers the find-me signal',
      (tester) async {
    await tester.pumpWidget(_app(const Scaffold(body: EmergencyToolsSheet())));
    expect(find.text('Emergency tools'), findsOneWidget);
    expect(find.text('Text 119'), findsOneWidget);
    expect(find.text('Start find-me signal'), findsOneWidget);
  });
}
