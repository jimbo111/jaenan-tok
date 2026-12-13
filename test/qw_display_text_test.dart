import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/location/location_service.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/providers/mesh_providers.dart';
import 'package:jaenan_tok/screens/home_screen.dart';
import 'package:jaenan_tok/widgets/message_bubble.dart';
import 'package:jaenan_tok/widgets/message_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

MeshMessage _message(String content, {String senderId = 'bbbbbbbbbbbbbbbb'}) =>
    MeshMessage(
      channelId: '#긴급',
      senderId: senderId,
      senderNickname: 'peer',
      content: content,
    );

String _shown(String content, String locale) =>
    messageDisplayText(_message(content), lookupAppLocalizations(Locale(locale)));

class _FakeMeshManager implements MeshManager {
  _FakeMeshManager(this._messages);
  final List<MeshMessage> _messages;
  @override
  List<MeshMessage> get messages => _messages;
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
  Set<String> get joinedChannels => {'lobby', MeshManager.emergencyChannelId};
  @override
  Stream<Set<String>> get channelsStream => const Stream.empty();
  @override
  Map<String, bool> get discoveredChannels => const {};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _home(List<MeshMessage> messages, {double textScale = 1}) =>
    ProviderScope(
      overrides: [
        meshManagerProvider.overrideWithValue(_FakeMeshManager(messages)),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    );

void main() {
  final service = LocationService.instance;
  final sos = service.sosMessageWithLocation(37.566535, 126.977969, accuracy: 15);
  final share = service.locationShareMessage(37.566535, 126.977969, accuracy: 8);
  const noLocation = LocationService.sosMessageNoLocation;

  group('messageDisplayText', () {
    test('English shows English labels and keeps the coordinates verbatim', () {
      expect(_shown(sos, 'en'),
          'SOS · Rescue request 37.566535,126.977969 ±15m');
      expect(_shown(noLocation, 'en'),
          'SOS · Rescue request (location unavailable)');
      expect(_shown(share, 'en'), '📍 My location 37.566535,126.977969 ±8m');
    });

    test('Korean shows the text exactly as sent', () {
      for (final wire in [sos, noLocation, share]) {
        expect(_shown(wire, 'ko'), wire);
      }
    });

    test('Japanese and Chinese are localized too', () {
      for (final locale in ['ja', 'zh']) {
        for (final wire in [sos, noLocation, share]) {
          final shown = _shown(wire, locale);
          expect(shown, isNot(contains('구조')), reason: '$locale: $shown');
          expect(shown, isNot(contains('위치')), reason: '$locale: $shown');
        }
        expect(_shown(sos, locale), endsWith(' 37.566535,126.977969 ±15m'));
      }
    });

    test('the v1.0.1 SOS sentence is localized, its link left alone', () {
      expect(
        _shown(
            '[SOS] 구조 요청! 도움이 필요합니다!\n'
            'https://maps.google.com/maps?q=37.566535,126.977969',
            'en'),
        'SOS · Rescue request\n'
        'https://maps.google.com/maps?q=37.566535,126.977969',
      );
      expect(_shown('[SOS] 구조 요청! 도움이 필요합니다! (위치 확인 불가)', 'en'),
          'SOS · Rescue request (location unavailable)');
    });

    test('only a whole known prefix is replaced', () {
      for (final text in [
        'hello',
        '[SOS] 구조 요청합니다',
        '📍 내 위치는 비밀',
        'see [SOS] 구조 요청 37.566535,126.977969',
        '[SOS] help',
      ]) {
        expect(_shown(text, 'en'), text);
      }
    });

    test('does not touch the message itself', () {
      final message = _message(sos);
      messageDisplayText(message, lookupAppLocalizations(const Locale('en')));
      expect(message.content, sos);
      expect(message.content, contains('[SOS]'));
    });
  });

  group('MessageBubble', () {
    Future<void> pumpBubble(WidgetTester tester, String content) =>
        tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MessageBubble(isMe: false, message: _message(content)),
          ),
        ));

    testWidgets('renders the English label and still offers the map',
        (tester) async {
      await pumpBubble(tester, sos);
      expect(find.text('SOS · Rescue request 37.566535,126.977969 ±15m'),
          findsOneWidget);
      expect(find.text(sos), findsNothing);
      expect(find.text('Open in Maps'), findsOneWidget);
    });

    testWidgets('copy puts the original wire text on the clipboard',
        (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await pumpBubble(tester, sos);
      await tester.longPress(find.textContaining('Rescue request'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copied, sos);
    });
  });

  group('HomeScreen', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('channel preview shows the English label', (tester) async {
      await tester.pumpWidget(_home([_message(noLocation)]));
      await tester.pump();
      await tester.pump();
      expect(find.text('SOS · Rescue request (location unavailable)'),
          findsOneWidget);
    });

    testWidgets('SOS button label is not shrunk at the default text size',
        (tester) async {
      await tester.pumpWidget(_home(const []));
      await tester.pump();
      await tester.pump();
      final label = find.descendant(
        of: find.byType(FloatingActionButton),
        matching: find.text('SOS'),
      );
      // getRect includes the FittedBox transform; getSize does not.
      expect(tester.getRect(label).width,
          moreOrLessEquals(tester.getSize(label).width));
    });

    testWidgets('SOS button label stays on one line at 3x text',
        (tester) async {
      await tester.pumpWidget(_home(const [], textScale: 3));
      await tester.pump();
      await tester.pump();
      final label = find.descendant(
        of: find.byType(FloatingActionButton),
        matching: find.text('SOS'),
      );
      final paragraph = tester.renderObject<RenderParagraph>(label);
      final lines = paragraph
          .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 3))
          .map((box) => box.top)
          .toSet();
      expect(lines, hasLength(1));
      // Scaled to fit inside the round button instead of spilling out.
      // Inflated: Rect.contains excludes the right and bottom edges.
      final fab = tester
          .getRect(find.ancestor(
              of: label, matching: find.byType(FloatingActionButton)))
          .inflate(0.5);
      expect(fab.contains(tester.getRect(label).topLeft), isTrue);
      expect(fab.contains(tester.getRect(label).bottomRight), isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
