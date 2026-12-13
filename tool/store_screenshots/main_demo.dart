// Store-screenshot entrypoint: the real screens over a fake mesh.
//
// Nothing here touches Bluetooth, the database or stored settings. The
// scene, language and theme are read at launch, so one simulator build
// renders every screenshot (capture.sh writes them to the app's tmp
// directory). With `flutter run -t tool/store_screenshots/main_demo.dart`:
//   --dart-define=SHOT=emergency --dart-define=SHOT_LANG=ko
//   --dart-define=SHOT_THEME=dark
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/features/emergency/emergency_tools_sheet.dart';
import 'package:jaenan_tok/features/emergency/find_me_effects.dart';
import 'package:jaenan_tok/features/emergency/find_me_screen.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:jaenan_tok/providers/mesh_providers.dart';
import 'package:jaenan_tok/screens/chat_screen.dart';
import 'package:jaenan_tok/screens/home_screen.dart';
import 'package:jaenan_tok/theme/app_theme.dart';
import 'package:jaenan_tok/widgets/jaenan_toast.dart';

import 'demo_data.dart';

/// One screenshot each. Names match the output files.
enum Scene { emergency, home, tools, dm, peers, findme }

/// Scene settings written by capture.sh into the app's tmp directory as
/// `KEY=value` lines. Environment variables passed through `simctl launch`
/// do not reach Dart on iOS, and a file needs no plugin.
Map<String, String> _launchSettings() {
  final file = File('${Directory.systemTemp.path}/store_shot.env');
  if (!file.existsSync()) return const {};
  return {
    for (final line in file.readAsLinesSync())
      if (line.contains('='))
        line.substring(0, line.indexOf('=')): line.substring(line.indexOf('=') + 1),
  };
}

final Map<String, String> _settings = _launchSettings();

String _setting(String name, String fromDefine, String fallback) {
  final fromFile = _settings[name];
  if (fromFile != null && fromFile.isNotEmpty) return fromFile;
  return fromDefine.isNotEmpty ? fromDefine : fallback;
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final scene = Scene.values.byName(
    _setting('SHOT', const String.fromEnvironment('SHOT'), 'home'),
  );
  final language =
      _setting('SHOT_LANG', const String.fromEnvironment('SHOT_LANG'), 'ko');
  final dark =
      _setting('SHOT_THEME', const String.fromEnvironment('SHOT_THEME'), 'light') ==
          'dark';
  final data = DemoData.forLanguage(language);

  runApp(
    ProviderScope(
      overrides: [
        meshManagerProvider.overrideWithValue(DemoMeshManager(data)),
        myPeerIdProvider.overrideWithValue(DemoData.myPeerId),
        myNicknameProvider.overrideWith((ref) => data.myNickname),
        dmConversationsProvider
            .overrideWith((ref) => Stream.value(data.dmConversations)),
      ],
      child: DemoApp(
        scene: scene,
        locale: Locale(language),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        data: data,
      ),
    ),
  );
}

class DemoApp extends StatefulWidget {
  const DemoApp({
    super.key,
    required this.scene,
    required this.locale,
    required this.themeMode,
    required this.data,
  });

  final Scene scene;
  final Locale locale;
  final ThemeMode themeMode;
  final DemoData data;

  @override
  State<DemoApp> createState() => _DemoAppState();
}

class _DemoAppState extends State<DemoApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // Let the first route settle before driving it.
    Timer(const Duration(milliseconds: 600), _stage);
  }

  /// Puts the app into the state the scene shows, the way a user would.
  void _stage() {
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    switch (widget.scene) {
      case Scene.tools:
        // What the home screen shows right after an SOS went out.
        showEmergencyToolsSheet(
          context,
          status: AppLocalizations.of(context)!.sosSentWithLocation,
          statusColor: JColors.emergency,
          locationResolved: true,
        );
      case Scene.peers:
        _selectHomeTab(1);
      case Scene.emergency || Scene.home || Scene.dm || Scene.findme:
        break;
    }
  }

  /// The home screen keeps its tab index private, so select the tab through
  /// the navigation bar's own callback, as a tap would.
  void _selectHomeTab(int index) {
    void visit(Element element) {
      final widget = element.widget;
      if (widget is NavigationBar) {
        widget.onDestinationSelected?.call(index);
        return;
      }
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  Widget _home() => switch (widget.scene) {
        Scene.emergency => const ChatScreen(channelId: DemoData.emergency),
        Scene.dm => ChatScreen(channelId: widget.data.dmChannel),
        Scene.findme => FindMeScreen(effects: _SilentFindMeEffects()),
        Scene.home || Scene.tools || Scene.peers => const HomeScreen(),
      };

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      locale: widget.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: widget.themeMode,
      builder: (context, child) {
        Widget app = JaenanToastHost(child: child ?? const SizedBox.shrink());
        if (widget.scene == Scene.findme) {
          // A still image cannot show a strobe. With reduce-motion on, the
          // signal is a steady white screen, which is what gets captured.
          app = MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: app,
          );
        }
        return app;
      },
      home: _home(),
    );
  }
}

/// No siren, wakelock or brightness change while taking screenshots.
class _SilentFindMeEffects implements FindMeEffects {
  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}
}

/// The slice of [MeshManager] the screens read, backed by [DemoData].
///
/// Sends are appended locally so the screens stay usable when poked at by
/// hand; nothing leaves the device.
class DemoMeshManager implements MeshManager {
  DemoMeshManager(this._data) : _messages = List.of(_data.messages);

  final DemoData _data;
  final List<MeshMessage> _messages;
  final _messagesController = StreamController<List<MeshMessage>>.broadcast();

  @override
  List<MeshMessage> get messages => List.unmodifiable(_messages);
  @override
  Stream<List<MeshMessage>> get messagesStream => _messagesController.stream;

  @override
  List<MeshPeer> get connectedPeers => List.unmodifiable(_data.peers);
  @override
  Stream<List<MeshPeer>> get peersStream => const Stream.empty();
  @override
  bool get hasAnyConnectedPeer => true;

  @override
  BleMeshBluetoothState get bluetoothState => BleMeshBluetoothState.authorized;
  @override
  Stream<BleMeshBluetoothState> get bluetoothStateStream =>
      const Stream.empty();

  @override
  Set<String> get joinedChannels => Set.unmodifiable(_data.joinedChannels);
  @override
  Stream<Set<String>> get channelsStream => const Stream.empty();
  @override
  Map<String, bool> get discoveredChannels =>
      Map.unmodifiable(_data.discoveredChannels);
  @override
  Set<String> get protectedHintChannels => const {};

  @override
  Stream<MeshMessage> get sosAlertStream => const Stream.empty();
  @override
  Stream<MeshError?> get errorStream => const Stream.empty();

  @override
  bool hasDmSession(String toPeerId) => true;

  @override
  void switchChannel(String channelId) {}

  @override
  Future<void> resumeFromBackground() async {}

  @override
  Future<bool> sendBroadcast(String text, {String? channelId}) async {
    _append(text, channelId ?? DemoData.lobby, null);
    return true;
  }

  @override
  Future<bool> sendDirectMessage(String text, String toPeerId) async {
    _append(text, '@$toPeerId', toPeerId);
    return true;
  }

  void _append(String text, String channelId, String? recipientId) {
    _messages.add(MeshMessage(
      channelId: channelId,
      senderId: DemoData.myPeerId,
      senderNickname: _data.myNickname,
      content: text,
      recipientId: recipientId,
      deliveryStatus: DeliveryStatus.sent,
    ));
    _messagesController.add(List.unmodifiable(_messages));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
