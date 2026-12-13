import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/features/emergency/emergency_tools_sheet.dart';
import 'package:jaenan_tok/features/emergency/external_launcher.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/providers/mesh_providers.dart';
import 'package:jaenan_tok/screens/chat_screen.dart';
import 'package:jaenan_tok/theme/app_theme.dart';
import 'package:jaenan_tok/widgets/message_bubble.dart';

class _FakeMeshManager implements MeshManager {
  @override
  List<MeshMessage> get messages => const [];
  @override
  Stream<List<MeshMessage>> get messagesStream => const Stream.empty();
  @override
  List<MeshPeer> get connectedPeers => const [];
  @override
  Stream<List<MeshPeer>> get peersStream => const Stream.empty();
  @override
  BleMeshBluetoothState get bluetoothState => BleMeshBluetoothState.authorized;
  @override
  Stream<BleMeshBluetoothState> get bluetoothStateStream =>
      const Stream.empty();
  @override
  Set<String> get joinedChannels => const {'#vault', '#긴급'};
  @override
  Stream<Set<String>> get channelsStream => const Stream.empty();
  @override
  Set<String> get protectedHintChannels => const {'#vault'};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home, {bool dark = false, double textScale = 1}) =>
    MaterialApp(
      locale: const Locale('en'),
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    );

Widget _chat(String channelId, {bool dark = false, double textScale = 1}) =>
    ProviderScope(
      overrides: [
        meshManagerProvider.overrideWithValue(_FakeMeshManager()),
        myPeerIdProvider.overrideWithValue('aaaaaaaaaaaaaaaa'),
      ],
      child: _app(ChatScreen(channelId: channelId),
          dark: dark, textScale: textScale),
    );

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  final originalOpener = openExternalUrl;
  tearDown(() => openExternalUrl = originalOpener);

  testWidgets('emergency app bar content is white in dark mode too',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_chat('#긴급', dark: true));
    await tester.pump();
    final bar = tester.widget<AppBar>(find.byType(AppBar));
    expect(_contrast(bar.foregroundColor!, bar.backgroundColor!),
        greaterThanOrEqualTo(4.5));
    expect(find.byTooltip('Emergency tools'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('SOS status text meets 4.5:1 on the sheet, dark=$dark',
        (tester) async {
      late Color background;
      await tester.pumpWidget(_app(
        Builder(builder: (context) {
          final theme = Theme.of(context);
          background = theme.bottomSheetTheme.backgroundColor ??
              theme.colorScheme.surfaceContainerLow;
          return Material(
            color: background,
            child: const EmergencyToolsSheet(
              status: 'SOS sent',
              statusColor: JColors.emergency,
            ),
          );
        }),
        dark: dark,
      ));
      final color = tester.widget<Text>(find.text('SOS sent')).style!.color!;
      expect(_contrast(color, background), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('protected banner keeps its message wide at 2x text',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_chat('#vault', textScale: 2));
    await tester.pump();
    final message =
        find.text('Others announce this channel as password-protected.');
    expect(tester.getSize(message).width, greaterThan(390 * 0.7));
    expect(find.widgetWithText(TextButton, 'Enter password'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('post-SOS sheet', () {
    testWidgets('a failed SOS makes Text 119 the prominent action',
        (tester) async {
      final opened = <String>[];
      openExternalUrl = (uri) async {
        opened.add('$uri');
        return true;
      };
      await tester.pumpWidget(_app(const Scaffold(
        body: EmergencyToolsSheet(
          status: 'No nearby users',
          sosFailed: true,
          locationResolved: true,
        ),
      )));
      final button = find.widgetWithText(FilledButton, 'Text 119');
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      await tester.tap(button);
      await tester.pump();
      expect(opened.single, startsWith('sms:119'));
    });

    testWidgets('otherwise Text 119 is a list row aligned to the top',
        (tester) async {
      await tester.pumpWidget(
          _app(const Scaffold(body: EmergencyToolsSheet(status: 'SOS sent'))));
      expect(find.byType(FilledButton), findsNothing);
      for (final tile in tester.widgetList<ListTile>(find.byType(ListTile))) {
        expect(tile.titleAlignment, ListTileTitleAlignment.top);
      }
    });

    testWidgets('when the SMS app will not open, Call 119 dials 119',
        (tester) async {
      final opened = <String>[];
      openExternalUrl = (uri) async {
        opened.add('$uri');
        return uri.scheme == 'tel';
      };
      await tester.pumpWidget(_app(const Scaffold(
        body: EmergencyToolsSheet(locationResolved: true),
      )));
      expect(find.text('Call 119'), findsNothing);
      await tester.tap(find.text('Text 119'));
      await tester.pump();
      await tester.tap(find.text('Call 119'));
      await tester.pump();
      expect(opened.last, 'tel:119');
      expect(find.text("This device can't place calls."), findsNothing);
    });

    testWidgets('says so when the device cannot call either', (tester) async {
      openExternalUrl = (_) async => false;
      await tester.pumpWidget(_app(const Scaffold(
        body: EmergencyToolsSheet(locationResolved: true),
      )));
      await tester.tap(find.text('Text 119'));
      await tester.pump();
      await tester.tap(find.text('Call 119'));
      await tester.pump();
      expect(find.text("This device can't place calls."), findsOneWidget);
    });
  });

  for (final isMe in [false, true]) {
    testWidgets('Open in Maps is an outlined button under the start of the '
        'coordinates, isMe=$isMe', (tester) async {
      _phone(tester);
      const content = '[SOS] 구조 요청 37.566535,126.977969 ±15m';
      await tester.pumpWidget(_app(Scaffold(
        body: MessageBubble(
          isMe: isMe,
          message: MeshMessage(
            channelId: '#긴급',
            senderId: 'bbbbbbbbbbbbbbbb',
            senderNickname: 'peer',
            content: content,
          ),
        ),
      )));
      final button = find.widgetWithText(OutlinedButton, 'Open in Maps');
      expect(button, findsOneWidget);
      expect(tester.getTopLeft(button).dx, tester.getTopLeft(find.textContaining('37.566535')).dx);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    });
  }
}
