import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/providers/mesh_providers.dart';
import 'package:jaenan_tok/screens/chat_screen.dart';
import 'package:jaenan_tok/theme/app_theme.dart';

const _myId = 'aaaaaaaaaaaaaaaa';
const _otherId = 'bbbbbbbbbbbbbbbb';

/// In-memory stand-in for the BLE-backed singleton. Mirrors the real
/// contract: broadcast streams without replay, plus current-state getters.
class _FakeMeshManager implements MeshManager {
  final _messages = <MeshMessage>[];
  final _messagesController = StreamController<List<MeshMessage>>.broadcast();
  final _peersController = StreamController<List<MeshPeer>>.broadcast();
  final _bleController = StreamController<BleMeshBluetoothState>.broadcast();
  final _channelsController = StreamController<Set<String>>.broadcast();

  final broadcasts = <({String text, String? channelId})>[];
  final directMessages = <({String text, String peerId})>[];
  bool dmSessionReady = true;

  /// When set, sends stay in flight until this completes.
  Completer<bool>? pendingSend;

  void addMessage(MeshMessage message) {
    _messages.add(message);
    _messagesController.add(List.unmodifiable(List.of(_messages)));
  }

  /// Adds without emitting — what `start()` does before any UI subscribes.
  void restore(Iterable<MeshMessage> messages) => _messages.addAll(messages);

  @override
  List<MeshMessage> get messages => List.unmodifiable(_messages);
  @override
  Stream<List<MeshMessage>> get messagesStream => _messagesController.stream;
  @override
  List<MeshPeer> get connectedPeers => const [];
  @override
  Stream<List<MeshPeer>> get peersStream => _peersController.stream;
  @override
  BleMeshBluetoothState get bluetoothState => BleMeshBluetoothState.authorized;
  @override
  Stream<BleMeshBluetoothState> get bluetoothStateStream =>
      _bleController.stream;
  @override
  Set<String> get joinedChannels => {'lobby', MeshManager.emergencyChannelId};
  @override
  Stream<Set<String>> get channelsStream => _channelsController.stream;
  @override
  bool get hasAnyConnectedPeer => true;

  final hints = <String>{};
  final joins = <({String channelId, String? password})>[];
  @override
  Set<String> get protectedHintChannels => Set.unmodifiable(hints);
  @override
  Future<bool> joinChannel(String channelId, {String? password}) async {
    joins.add((channelId: channelId, password: password));
    hints.remove(channelId);
    _channelsController.add(joinedChannels);
    return true;
  }

  @override
  bool hasDmSession(String toPeerId) => dmSessionReady;

  @override
  Future<bool> sendBroadcast(String text, {String? channelId}) {
    broadcasts.add((text: text, channelId: channelId));
    addMessage(
      MeshMessage(
        channelId: channelId ?? 'lobby',
        senderId: _myId,
        senderNickname: 'me',
        content: text,
      ),
    );
    return pendingSend?.future ?? Future.value(true);
  }

  @override
  Future<bool> sendDirectMessage(String text, String toPeerId) {
    directMessages.add((text: text, peerId: toPeerId));
    return pendingSend?.future ?? Future.value(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MeshMessage _incoming(int i, {String channelId = 'lobby'}) => MeshMessage(
  id: 'm$i',
  channelId: channelId,
  senderId: _otherId,
  senderNickname: 'peer',
  content: 'message $i',
  timestamp: DateTime(2026, 1, 1, 12).add(Duration(minutes: i * 5)),
);

Future<void> _pumpChat(
  WidgetTester tester,
  _FakeMeshManager manager,
  String channelId, {
  TextScaler textScaler = TextScaler.noScaling,
  Size? size,
  ThemeData? theme,
}) async {
  if (size != null) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        meshManagerProvider.overrideWithValue(manager),
        myPeerIdProvider.overrideWithValue(_myId),
      ],
      child: MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        home: ChatScreen(channelId: channelId),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// The status pill pulses forever while scanning, so pumpAndSettle never
/// returns; advance far enough for scroll and route animations instead.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

IconButton _sendButton(WidgetTester tester) =>
    tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send));

void main() {
  group('providers', () {
    test('expose state that was set before the first subscription', () async {
      final manager = _FakeMeshManager()..restore([_incoming(1), _incoming(2)]);
      final container = ProviderContainer(
        overrides: [meshManagerProvider.overrideWithValue(manager)],
      );
      addTearDown(container.dispose);

      container.listen(messagesProvider, (_, _) {});
      container.listen(bluetoothStateProvider, (_, _) {});
      container.listen(connectedPeersProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      expect(container.read(channelMessagesProvider('lobby')), hasLength(2));
      expect(
        container.read(bluetoothStateProvider).value,
        BleMeshBluetoothState.authorized,
      );
      expect(container.read(connectedPeersProvider).value, isEmpty);
      expect(
        container.read(channelLastMessageProvider('lobby'))?.content,
        'message 2',
      );
      expect(container.read(channelLastMessageProvider('#x')), isNull);

      // Later stream events still arrive after the seed.
      manager.addMessage(_incoming(3));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(channelMessagesProvider('lobby')), hasLength(3));
    });
  });

  group('ChatScreen protected hint', () {
    const hint = 'Others announce this channel as password-protected.';

    testWidgets('no banner on a channel nobody announced as protected', (
      tester,
    ) async {
      await _pumpChat(tester, _FakeMeshManager(), '#shelter');
      expect(find.text(hint), findsNothing);
    });

    testWidgets('banner opens the password dialog and rejoins with the key', (
      tester,
    ) async {
      final manager = _FakeMeshManager()..hints.add('#vault');
      await _pumpChat(tester, manager, '#vault');
      expect(find.text(hint), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Enter password'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField).last, 'secret');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Join'));
      await _settle(tester);

      expect(manager.joins, [(channelId: '#vault', password: 'secret')]);
      expect(find.text(hint), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cancelling the dialog changes nothing', (tester) async {
      final manager = _FakeMeshManager()..hints.add('#vault');
      await _pumpChat(tester, manager, '#vault');

      await tester.tap(find.widgetWithText(TextButton, 'Enter password'));
      await _settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await _settle(tester);

      expect(manager.joins, isEmpty);
      expect(find.text(hint), findsOneWidget);
    });
  });

  group('ChatScreen send', () {
    testWidgets('send is disabled for empty and whitespace-only input', (
      tester,
    ) async {
      final manager = _FakeMeshManager();
      await _pumpChat(tester, manager, 'lobby');

      expect(_sendButton(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '   \n ');
      await tester.pump();
      expect(_sendButton(tester).onPressed, isNull);

      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(manager.broadcasts, isEmpty);

      await tester.enterText(find.byType(TextField), ' hi ');
      await tester.pump();
      expect(_sendButton(tester).onPressed, isNotNull);
    });

    testWidgets('double tap on send sends once and clears the field', (
      tester,
    ) async {
      final manager = _FakeMeshManager()..pendingSend = Completer<bool>();
      await _pumpChat(tester, manager, 'lobby');

      await tester.enterText(find.byType(TextField), 'hello');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.tap(find.byIcon(Icons.send), warnIfMissed: false);
      await tester.pump();

      expect(manager.broadcasts, [(text: 'hello', channelId: 'lobby')]);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      manager.pendingSend!.complete(true);
      await _settle(tester);
    });

    testWidgets('quick message chip ignores taps while a send is in flight', (
      tester,
    ) async {
      final manager = _FakeMeshManager()..pendingSend = Completer<bool>();
      await _pumpChat(tester, manager, MeshManager.emergencyChannelId);

      final chip = find.byType(ActionChip).first;
      await tester.tap(chip);
      await tester.tap(chip);
      await tester.pump();
      expect(manager.broadcasts, hasLength(1));

      manager.pendingSend!.complete(true);
      await _settle(tester);

      // Usable again once the first send has finished.
      manager.pendingSend = null;
      await tester.tap(chip);
      await _settle(tester);
      expect(manager.broadcasts, hasLength(2));
    });

    testWidgets('DM screen sends only through the direct path', (tester) async {
      final manager = _FakeMeshManager();
      await _pumpChat(tester, manager, '@$_otherId');

      await tester.enterText(find.byType(TextField), 'secret');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await _settle(tester);

      expect(manager.directMessages, [(text: 'secret', peerId: _otherId)]);
      expect(manager.broadcasts, isEmpty);
    });

    testWidgets('DM without a session keeps the draft and sends nothing', (
      tester,
    ) async {
      final manager = _FakeMeshManager()..dmSessionReady = false;
      await _pumpChat(tester, manager, '@$_otherId');

      await tester.enterText(find.byType(TextField), 'draft');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      expect(manager.directMessages, isEmpty);
      expect(manager.broadcasts, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'draft',
      );
    });
  });

  group('ChatScreen list', () {
    testWidgets('opens on the newest message of restored history', (
      tester,
    ) async {
      final manager = _FakeMeshManager()
        ..restore([for (var i = 0; i < 60; i++) _incoming(i)]);
      await _pumpChat(tester, manager, 'lobby');

      expect(find.text('message 59'), findsOneWidget);
      expect(find.text('message 0'), findsNothing);
    });

    testWidgets('stays on the newest message when one arrives', (tester) async {
      final manager = _FakeMeshManager()
        ..restore([for (var i = 0; i < 60; i++) _incoming(i)]);
      await _pumpChat(tester, manager, 'lobby');

      manager.addMessage(_incoming(60));
      await _settle(tester);

      expect(find.text('message 60'), findsOneWidget);
      expect(find.text('New message'), findsNothing);
    });

    testWidgets('offers a jump button when scrolled up, and it returns to the '
        'newest message', (tester) async {
      final manager = _FakeMeshManager()
        ..restore([for (var i = 0; i < 60; i++) _incoming(i)]);
      await _pumpChat(tester, manager, 'lobby');

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await _settle(tester);
      expect(find.text('message 59'), findsNothing);

      // Rebuild in between: the subscription must survive rebuilds.
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();

      manager.addMessage(_incoming(60));
      await _settle(tester);
      expect(find.text('New message'), findsOneWidget);

      await tester.tap(find.text('New message'));
      await _settle(tester);
      expect(find.text('message 60'), findsOneWidget);
      expect(find.text('New message'), findsNothing);
    });

    testWidgets('short conversation is laid out from the top', (tester) async {
      final manager = _FakeMeshManager()..restore([_incoming(1)]);
      await _pumpChat(tester, manager, 'lobby');

      final bubbleTop = tester.getTopLeft(find.text('message 1')).dy;
      final listTop = tester.getTopLeft(find.byType(ListView)).dy;
      expect(bubbleTop - listTop, lessThan(120));
    });

    testWidgets('empty emergency channel does not overflow on a small screen '
        'at 2x text scale', (tester) async {
      final manager = _FakeMeshManager();
      await _pumpChat(
        tester,
        manager,
        MeshManager.emergencyChannelId,
        textScaler: const TextScaler.linear(2),
        size: const Size(360, 640),
      );
      expect(tester.takeException(), isNull);
    });
    group('emergency app bar', () {
      for (final (name, theme) in [
        ('light', buildLightTheme()),
        ('dark', buildDarkTheme()),
      ]) {
        testWidgets('title is white on the fixed red bar ($name theme)', (
          tester,
        ) async {
          await _pumpChat(
            tester,
            _FakeMeshManager(),
            MeshManager.emergencyChannelId,
            theme: theme,
          );
          final title = find
              .descendant(of: find.byType(AppBar), matching: find.byType(Text))
              .first;
          final style = DefaultTextStyle.of(
            tester.element(title),
          ).style.merge(tester.widget<Text>(title).style);
          expect(style.color, Colors.white);
        });
      }
    });
  });
}
