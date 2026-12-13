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

/// Only what ChatScreen reads to render: no messages, no peers, and two
/// channels announced as protected.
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
  Set<String> get joinedChannels => const {'#vault', '#attic'};
  @override
  Stream<Set<String>> get channelsStream => const Stream.empty();
  @override
  Set<String> get protectedHintChannels => const {'#vault', '#attic'};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _hint = 'Others announce this channel as password-protected.';

void main() {
  Future<void> pumpChat(WidgetTester tester, String channelId) async {
    await tester.pumpWidget(
      ProviderScope(
        // One scope for the whole test, like one app session.
        key: const ValueKey('session'),
        overrides: [
          meshManagerProvider.overrideWithValue(_FakeMeshManager()),
          myPeerIdProvider.overrideWithValue('aaaaaaaaaaaaaaaa'),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ChatScreen(key: ValueKey(channelId), channelId: channelId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('the protected-channel banner can be closed, per channel, for '
      'the session', (tester) async {
    await pumpChat(tester, '#vault');
    expect(find.text(_hint), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Enter password'), findsOneWidget);

    expect(find.byTooltip('Close'), findsOneWidget);
    final close = find.widgetWithIcon(IconButton, Icons.close);
    expect(tester.getSize(close).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
    await tester.tap(close);
    await tester.pump();
    expect(find.text(_hint), findsNothing);

    // Another channel still shows its own banner.
    await pumpChat(tester, '#attic');
    expect(find.text(_hint), findsOneWidget);

    // Reopening the dismissed channel keeps it hidden.
    await pumpChat(tester, '#vault');
    expect(find.text(_hint), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
