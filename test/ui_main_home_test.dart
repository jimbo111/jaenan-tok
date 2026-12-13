import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/core/safety/dm_consent_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/providers/mesh_providers.dart';
import 'package:jaenan_tok/screens/home_screen.dart';

class _FakeMeshManager implements MeshManager {
  final _messagesController = StreamController<List<MeshMessage>>.broadcast();
  final _peersController = StreamController<List<MeshPeer>>.broadcast();
  final _bleController = StreamController<BleMeshBluetoothState>.broadcast();
  final _channelsController = StreamController<Set<String>>.broadcast();

  final joins = <({String channelId, String? password})>[];
  final discovered = <String, bool>{};

  /// When set, joins stay in flight until this completes.
  Completer<bool>? pendingJoin;

  @override
  List<MeshMessage> get messages => const [];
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
  Map<String, bool> get discoveredChannels => Map.unmodifiable(discovered);

  @override
  Future<bool> joinChannel(String channelId, {String? password}) {
    joins.add((channelId: channelId, password: password));
    return pendingJoin?.future ?? Future.value(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpHome(WidgetTester tester, _FakeMeshManager manager) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [meshManagerProvider.overrideWithValue(manager)],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// The status pill pulses forever while scanning, so pumpAndSettle never
/// returns; advance far enough for dialog animations instead.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

FilledButton _createButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Create'),
    );

void main() {
  testWidgets('create channel: empty name cannot be submitted', (tester) async {
    final manager = _FakeMeshManager();
    await _pumpHome(tester, manager);

    await tester.tap(find.byIcon(Icons.add));
    await _settle(tester);

    expect(_createButton(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.pump();
    expect(_createButton(tester).onPressed, isNull);
  });

  testWidgets('create channel: reserved name shows an inline error',
      (tester) async {
    final manager = _FakeMeshManager();
    await _pumpHome(tester, manager);

    await tester.tap(find.byIcon(Icons.add));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Lobby');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await _settle(tester);

    expect(manager.joins, isEmpty);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Invalid channel name'), findsOneWidget);

    // Editing the name clears the error.
    await tester.enterText(find.byType(TextField).first, 'shelter');
    await tester.pump();
    expect(find.text('Invalid channel name'), findsNothing);
  });

  testWidgets('create channel: valid name joins once and closes the dialog',
      (tester) async {
    final manager = _FakeMeshManager();
    await _pumpHome(tester, manager);

    await tester.tap(find.byIcon(Icons.add));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, ' shelter ');
    await tester.enterText(find.byType(TextField).last, 'pw');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await _settle(tester);

    expect(manager.joins, [(channelId: 'shelter', password: 'pw')]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  const warning = 'Someone nearby announced this channel as '
      'password-protected. Joining without a password means your messages '
      'are not encrypted. Enter the password, or join anyway.';

  testWidgets('create channel: a name announced as protected asks before '
      'joining without a password', (tester) async {
    final manager = _FakeMeshManager()..discovered['#vault'] = true;
    await _pumpHome(tester, manager);

    await tester.tap(find.byIcon(Icons.add));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).first, 'vault');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await _settle(tester);

    // Nothing joined yet: the user has to choose.
    expect(manager.joins, isEmpty);
    expect(find.text(warning), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Join anyway'));
    await _settle(tester);

    expect(manager.joins, [(channelId: 'vault', password: null)]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('discovered protected channel: can be joined without a password '
      'after the warning', (tester) async {
    final manager = _FakeMeshManager()..discovered['#vault'] = true;
    await _pumpHome(tester, manager);

    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await _settle(tester);
    expect(find.text(warning), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Join anyway'));
    await _settle(tester);

    expect(manager.joins, [(channelId: '#vault', password: null)]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('discovered protected channel: cancel joins nothing',
      (tester) async {
    final manager = _FakeMeshManager()..discovered['#vault'] = true;
    await _pumpHome(tester, manager);

    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await _settle(tester);

    expect(manager.joins, isEmpty);
  });

  testWidgets('discovered channel: join ignores taps while joining',
      (tester) async {
    final manager = _FakeMeshManager()
      ..discovered['#shelter'] = false
      ..pendingJoin = Completer<bool>();
    await _pumpHome(tester, manager);

    final join = find.widgetWithText(FilledButton, 'Join');
    await tester.tap(join);
    await tester.pump();
    await tester.tap(join, warnIfMissed: false);
    await tester.pump();

    expect(manager.joins, [(channelId: '#shelter', password: null)]);
    manager.pendingJoin!.complete(true);
    await _settle(tester);
  });

  testWidgets('protected channel: password dialog closes without errors',
      (tester) async {
    final manager = _FakeMeshManager()..discovered['#vault'] = true;
    await _pumpHome(tester, manager);

    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Join').last);
    await _settle(tester);

    expect(manager.joins, [(channelId: '#vault', password: 'secret')]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DM tile renders a nickname that starts with an emoji',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const peerId = 'cccccccccccccccc';
    await tester.runAsync(() async {
      await DmConsentService.instance.registerPeer(peerId, '\u{1F600}Kim');
      await DmConsentService.instance.accept(peerId);
    });

    await _pumpHome(tester, _FakeMeshManager());

    expect(tester.takeException(), isNull);
    expect(find.text('\u{1F600}'), findsOneWidget);
    expect(find.text('\u{1F600}Kim'), findsOneWidget);
  });
}
