import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/providers/mesh_providers.dart';
import 'package:jaenan_tok/screens/onboarding_screen.dart';
import 'package:jaenan_tok/screens/permission_screen.dart';
import 'package:jaenan_tok/theme/app_theme.dart';
import 'package:jaenan_tok/widgets/ble_status_indicator.dart';
import 'package:jaenan_tok/widgets/empty_state.dart';
import 'package:jaenan_tok/widgets/jaenan_alert_drawer.dart';
import 'package:jaenan_tok/widgets/jaenan_bottom_sheet.dart';
import 'package:jaenan_tok/widgets/message_bubble.dart';
import 'package:jaenan_tok/widgets/peer_tile.dart';

Widget _app(
  Widget home, {
  double textScale = 1,
  bool disableAnimations = false,
  ThemeData? theme,
}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme ?? buildLightTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnimations,
      ),
      child: child!,
    ),
    home: home,
  );
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('emoji-leading nicknames', () {
    testWidgets('PeerTile renders the first grapheme', (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: PeerTile(peer: MeshPeer(id: 'abcd1234', nickname: '\u{1F600}Kim')),
      )));
      expect(tester.takeException(), isNull);
      expect(find.text('\u{1F600}'), findsOneWidget);
    });

    testWidgets('MessageBubble renders the first grapheme', (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: MessageBubble(
          isMe: false,
          message: MeshMessage(
            channelId: 'lobby',
            senderId: 'abcd1234',
            senderNickname: '\u{1F4A5}Boom',
            content: 'hi',
          ),
        ),
      )));
      expect(tester.takeException(), isNull);
      expect(find.text('\u{1F4A5}'), findsOneWidget);
    });
  });

  testWidgets('PeerTile semantics use the localized signal label',
      (tester) async {
    final handle = tester.ensureSemantics();
    final peer = MeshPeer(
        id: 'abcd1234', nickname: 'Kim', rssi: -50, isConnected: true);
    await tester.pumpWidget(_app(Scaffold(body: PeerTile(peer: peer))));
    final en = AppLocalizations.of(tester.element(find.byType(PeerTile)))!;
    expect(peer.signalStrength, isNotNull);
    expect(
      find.bySemanticsLabel(RegExp(RegExp.escape(en.signalVeryStrong))),
      findsWidgets,
    );
    expect(find.bySemanticsLabel(RegExp('매우 강함')), findsNothing);
    handle.dispose();
  });

  testWidgets('MessageBubble menu can be opened by a screen reader action',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(Scaffold(
      body: MessageBubble(
        isMe: false,
        message: MeshMessage(
          channelId: 'lobby',
          senderId: 'abcd1234',
          senderNickname: 'Kim',
          content: 'hello',
        ),
      ),
    )));
    final en = AppLocalizations.of(tester.element(find.byType(MessageBubble)))!;
    final action = CustomSemanticsAction(label: en.messageOptionsAction);
    final node = tester.getSemantics(find.text('hello'));
    expect(node.getSemanticsData().customSemanticsActionIds,
        contains(CustomSemanticsAction.getIdentifier(action)));

    node.owner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(action),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.copyOption), findsOneWidget);
    handle.dispose();
  });

  group('system messages', () {
    MeshMessage system(String senderId, String content) => MeshMessage(
          channelId: 'lobby',
          senderId: senderId,
          senderNickname: 'system',
          content: content,
          messageType: ContentType.system,
        );

    testWidgets('join and leave are rendered in the UI language',
        (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: Column(children: [
          MessageBubble(
              isMe: false, message: system(MeshMessage.systemJoinId, 'Kim')),
          MessageBubble(
              isMe: false, message: system(MeshMessage.systemLeaveId, 'Lee')),
        ]),
      )));
      final en = AppLocalizations.of(tester.element(find.byType(Column)))!;
      expect(find.text(en.peerJoined('Kim')), findsOneWidget);
      expect(find.text(en.peerLeft('Lee')), findsOneWidget);
      expect(en.peerJoined('Kim'), isNot(contains('님')));
    });

    testWidgets('rows stored before localization render unchanged',
        (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: MessageBubble(
            isMe: false, message: system('system', 'Kim님이 참여했습니다')),
      )));
      expect(find.text('Kim님이 참여했습니다'), findsOneWidget);
    });
  });

  group('JColors.legibleOn', () {
    test('keeps colors that already pass', () {
      expect(JColors.legibleOn(Colors.black, Colors.white), Colors.black);
    });

    test('lifts low-contrast status colors to 4.5:1', () {
      const darkSurface = Color(0xFF1D1B1B);
      for (final c in [
        JColors.searching,
        JColors.connected,
        JColors.disconnected,
        JColors.emergency,
      ]) {
        final fixed = JColors.legibleOn(c, darkSurface);
        expect(_contrast(fixed, darkSurface), greaterThanOrEqualTo(4.5));
      }
    });
  });

  group('BleStatusIndicator', () {
    Widget indicator(BleMeshBluetoothState? state,
        {bool disableAnimations = false, ThemeData? theme}) {
      return ProviderScope(
        overrides: [
          bluetoothStateProvider.overrideWith((ref) => state == null
              ? const Stream<BleMeshBluetoothState>.empty()
              : Stream.value(state)),
          connectedPeersProvider
              .overrideWith((ref) => Stream.value(const <MeshPeer>[])),
        ],
        child: _app(
          Scaffold(
            appBar: AppBar(
              // The emergency channel app bar.
              backgroundColor: JColors.emergencyDark,
              actions: const [BleStatusIndicator()],
            ),
          ),
          disableAnimations: disableAnimations,
          theme: theme,
        ),
      );
    }

    testWidgets('scanning pulse stops when animations are disabled',
        (tester) async {
      await tester.pumpWidget(indicator(BleMeshBluetoothState.authorized,
          disableAnimations: true));
      // Would time out on an endlessly repeating pulse.
      await tester.pumpAndSettle();
      expect(find.text('Searching...').evaluate().isNotEmpty ||
          find.byType(BleStatusIndicator).evaluate().isNotEmpty, isTrue);
    });

    testWidgets('fits a 320dp app bar at 2x text with a long title',
        (tester) async {
      _setScreen(tester, const Size(320, 640));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          bluetoothStateProvider.overrideWith(
              (ref) => Stream.value(BleMeshBluetoothState.denied)),
          connectedPeersProvider
              .overrideWith((ref) => Stream.value(const <MeshPeer>[])),
        ],
        child: _app(
          Scaffold(
            appBar: AppBar(
              title: const Text('Emergency channel'),
              actions: const [BleStatusIndicator()],
            ),
          ),
          textScale: 2,
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BleStatusIndicator)).width,
          lessThanOrEqualTo(168));
    });

    for (final dark in [false, true]) {
      testWidgets('idle pill text is legible (dark: $dark)', (tester) async {
        await tester.pumpWidget(indicator(null,
            theme: dark ? buildDarkTheme() : buildLightTheme()));
        await tester.pump();
        final text = find.descendant(
          of: find.byType(BleStatusIndicator),
          matching: find.byType(Text),
        );
        final fg = tester.widget<Text>(text).style!.color!;
        final box = tester.widget<Container>(find.ancestor(
            of: text, matching: find.byType(Container)).first);
        final bg = (box.decoration! as BoxDecoration).color!;
        expect(bg.a, 1.0, reason: 'pill must not show the red app bar through');
        expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5));
      });
    }
  });

  group('alert drawer', () {
    Future<Future<bool>> open(WidgetTester tester, {double textScale = 1}) async {
      late BuildContext ctx;
      await tester.pumpWidget(_app(
        Builder(builder: (c) {
          ctx = c;
          return const Scaffold();
        }),
        textScale: textScale,
      ));
      final result = showJaenanAlertDrawer(
        context: ctx,
        title: 'SOS request',
        description: 'Your location and an SOS message will be broadcast to '
            'everyone nearby on the emergency channel. Only send this if you '
            'are in danger and need help right now.',
        buttonLabel: 'Send SOS',
        icon: Icons.sos,
        barrierDismissible: false,
      );
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('large text: description is not clipped behind the button',
        (tester) async {
      _setScreen(tester, const Size(390, 844));
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      // The card grows with text size; anything still taller scrolls inside
      // the card instead of disappearing behind the confirm pill.
      await tester.drag(find.text('SOS request'), const Offset(0, -600));
      await tester.pumpAndSettle();
      final descBottom = tester
          .getBottomLeft(find.textContaining('Your location'))
          .dy;
      final buttonTop = tester.getTopLeft(find.text('Send SOS')).dy;
      expect(descBottom, lessThanOrEqualTo(buttonTop));
    });

    testWidgets('close button has a 48dp target and a label', (tester) async {
      _setScreen(tester, const Size(390, 844));
      await open(tester);
      final size = tester.getSize(find.byTooltip('Close'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('tapping send while the card collapses does not confirm',
        (tester) async {
      _setScreen(tester, const Size(390, 844));
      final result = await open(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('Send SOS'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(await result, isFalse);
    });
  });

  testWidgets('bottom sheet scrolls instead of overflowing', (tester) async {
    _setScreen(tester, const Size(320, 480));
    late BuildContext ctx;
    await tester.pumpWidget(_app(
      Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      }),
      textScale: 2,
    ));
    unawaited(showJaenanBottomSheet<void>(
      context: ctx,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 8; i++) ListTile(title: Text('Reason $i')),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('EmptyState fits a short viewport', (tester) async {
    _setScreen(tester, const Size(320, 480));
    await tester.pumpWidget(_app(
      const Scaffold(
        body: SizedBox(
          height: 160,
          child: EmptyState(
            icon: Icons.block,
            title: 'No blocked users',
            subtitle: 'People you block will show up here.',
          ),
        ),
      ),
      textScale: 2,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('PermissionScreen does not overflow on a small screen',
      (tester) async {
    _setScreen(tester, const Size(320, 480));
    await tester.pumpWidget(ProviderScope(
      child: _app(const PermissionScreen(),
          textScale: 2, disableAnimations: true),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.byType(FilledButton), 100);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('onboarding consent labels toggle their checkboxes',
      (tester) async {
    _setScreen(tester, const Size(390, 844));
    await tester.pumpWidget(ProviderScope(
      child: _app(const OnboardingScreen(), disableAnimations: true),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kim');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    for (final label in [
      'Terms of Service (Required)',
      'Privacy Policy (Required)',
      'Community Guidelines (Required)',
    ]) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    final start = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Get Started'));
    expect(start.onPressed, isNotNull);
  });
}
