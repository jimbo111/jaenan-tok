import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/app_localizations.dart';
import 'models/message.dart';
import 'providers/locale_provider.dart';
import 'providers/mesh_providers.dart';
import 'screens/chat_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/permission_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/jaenan_toast.dart';

/// 앱 전체 네비게이터 키 — _AppShell 에서 어디서든 push 가능
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: JaenanTokApp()));
}

class JaenanTokApp extends ConsumerWidget {
  const JaenanTokApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider).valueOrNull;

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final lightTheme = lightDynamic != null
            ? buildLightTheme().copyWith(colorScheme: lightDynamic)
            : buildLightTheme();
        final darkTheme = darkDynamic != null
            ? buildDarkTheme().copyWith(colorScheme: darkDynamic)
            : buildDarkTheme();

        return MaterialApp(
          onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
          debugShowCheckedModeBanner: false,
          navigatorKey: appNavigatorKey,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: ThemeMode.system,
          builder: (context, child) =>
              JaenanToastHost(child: child ?? const SizedBox.shrink()),
          home: const _AppShell(),
        );
      },
    );
  }
}

class _AppShell extends ConsumerStatefulWidget {
  const _AppShell();

  @override
  ConsumerState<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<_AppShell>
    with WidgetsBindingObserver {
  StreamSubscription<MeshMessage>? _sosSub;

  /// Last alert time per sender — a sender who taps SOS repeatedly, or a
  /// burst of SOS messages, must not stack toasts and haptic loops.
  final Map<String, DateTime> _lastSosAlertAt = {};
  static const _sosAlertCooldown = Duration(seconds: 15);
  bool _sosHapticsRunning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sosSub = ref
          .read(meshManagerProvider)
          .sosAlertStream
          .listen(_onSosReceived);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sosSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 포그라운드 복귀 — BLE 스캔 재시작 + 존재 알림 재전송
      ref.read(meshManagerProvider).resumeFromBackground();
    }
  }

  Future<void> _onSosReceived(MeshMessage message) async {
    if (!mounted) return;

    final now = DateTime.now();
    final lastAlert = _lastSosAlertAt[message.senderId];
    if (lastAlert != null && now.difference(lastAlert) < _sosAlertCooldown) {
      return;
    }
    _lastSosAlertAt
      ..removeWhere((_, at) => now.difference(at) >= _sosAlertCooldown)
      ..[message.senderId] = now;

    // Show the alert first; the haptic pattern must not delay it.
    _showSosToast(message);

    if (_sosHapticsRunning) return;
    _sosHapticsRunning = true;
    try {
      // HapticFeedback 3회 (200ms 간격)
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 200));
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 200));
      HapticFeedback.heavyImpact();
    } finally {
      _sosHapticsRunning = false;
    }
  }

  void _showSosToast(MeshMessage message) {
    final l = AppLocalizations.of(context)!;
    JaenanToast.show(
      context,
      title: l.sosToastTitle(message.senderNickname),
      subtitle: l.sosToastSubtitle,
      icon: Icons.sos,
      accent: JColors.emergency,
      autoDismiss: const Duration(seconds: 15),
      onTap: () => _navigateToChannel(message.channelId),
    );
  }

  void _navigateToChannel(String channelId) {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    // Already looking at this channel: do not stack a second copy of it.
    String? topRouteName;
    nav.popUntil((route) {
      topRouteName = route.settings.name;
      return true;
    });
    if (topRouteName == ChatScreen.routeName(channelId)) return;
    nav.push(ChatScreen.route(channelId));
  }

  @override
  Widget build(BuildContext context) {
    final onboardingAsync = ref.watch(onboardingCompleteProvider);

    if (onboardingAsync.isLoading) {
      return const _LoadingScreen();
    }

    // AsyncError 처리 — SharedPreferences 오류 시 재시도 (온보딩 화면 잘못 표시 방지)
    if (onboardingAsync.hasError) {
      return _ErrorScreen(
        error: AppLocalizations.of(context)!.loadSettingsError,
        onRetry: () => ref.invalidate(onboardingCompleteProvider),
      );
    }

    final onboardingComplete = onboardingAsync.valueOrNull ?? false;
    if (!onboardingComplete) {
      return const OnboardingScreen();
    }

    final permissionGranted = ref.watch(blePermissionProvider);
    if (!permissionGranted) {
      return const PermissionScreen();
    }

    final initAsync = ref.watch(meshInitProvider);
    return initAsync.when(
      data: (_) => const HomeScreen(),
      loading: () => const _LoadingScreen(),
      error: (error, _) => _ErrorScreen(
        error: error.toString(),
        onRetry: () => ref.invalidate(meshInitProvider),
      ),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cell_tower,
                size: 48,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: JSpacing.xxl),
            Text(l.appTitle, style: JTextStyle.displayLarge.copyWith(
              color: colors.onSurface,
            )),
            const SizedBox(height: JSpacing.sm),
            Text(
              l.appTagline,
              style: JTextStyle.bodyMedium.copyWith(
                color: colors.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: JSpacing.xxxl),
            SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  final String error;

  /// Re-runs whichever step failed (settings load or mesh start).
  final VoidCallback onRetry;
  const _ErrorScreen({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      body: SafeArea(
        child: Center(
        // Scrollable: a raw exception text can be many lines long.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(JSpacing.xxxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: JSpacing.massive,
                  color: colors.error),
              const SizedBox(height: JSpacing.lg),
              Text(
                l.initFailed,
                style: JTextStyle.displayMedium.copyWith(
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: JSpacing.sm),
              Text(
                error,
                textAlign: TextAlign.center,
                style: JTextStyle.bodyMedium.copyWith(
                  color: colors.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: JSpacing.xxl),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(l.retry),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
