import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import '../core/ble/ble_mesh_service.dart';
import '../l10n/app_localizations.dart';
import '../models/message.dart';
import '../providers/locale_provider.dart';
import '../core/crypto/identity_service.dart';
import '../core/mesh/mesh_manager.dart';
import '../core/safety/block_service.dart';
import '../core/safety/dm_consent_service.dart';
import '../core/safety/report_service.dart';
import '../core/storage/message_db.dart';
import '../providers/mesh_providers.dart';
import '../providers/safety_providers.dart';
import '../theme/app_theme.dart';
import 'blocked_users_screen.dart';
import 'legal_screen.dart';

// ---------------------------------------------------------------------------
// 릴레이 동의 프로바이더
// ---------------------------------------------------------------------------

/// 릴레이 동의 상태 — SharedPreferences 'relay_consent' 키, 기본값 false (옵트인)
final relayConsentProvider =
    AsyncNotifierProvider<_RelayConsentNotifier, bool>(
  _RelayConsentNotifier.new,
);

class _RelayConsentNotifier extends AsyncNotifier<bool> {
  static const _key = 'relay_consent';

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    // null == 최초 실행 → 기본값 false (명시적 옵트인 필요)
    final value = prefs.getBool(_key) ?? false;
    // BLE 서비스에 릴레이 상태 동기화
    BleMeshService.instance.relayEnabled = value;
    return value;
  }

  Future<void> toggle(bool value) async {
    // 낙관적 업데이트 — switch 를 즉시 반영해 스피너로 가려지는 플리커를 방지한다.
    // SharedPreferences 쓰기가 실패해도 사용자 조작성 우선으로 유지.
    final previous = state.valueOrNull ?? false;
    state = AsyncData(value);
    BleMeshService.instance.relayEnabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {
      // 저장 실패 시 원복
      state = AsyncData(previous);
      BleMeshService.instance.relayEnabled = previous;
      rethrow;
    }
  }
}

// ---------------------------------------------------------------------------
// 설정 화면
// ---------------------------------------------------------------------------

String _localeName(String? code, AppLocalizations l) => switch (code) {
  'ko' => l.languageKorean,
  'en' => l.languageEnglish,
  'ja' => l.languageJapanese,
  'zh' => l.languageChinese,
  _ => l.languageSystem,
};

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _nicknameController;
  bool _nicknameSaving = false;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController(
      text: IdentityService.instance.myNickname,
    );
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() => _appVersion = info.version);
    }
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  // ── 닉네임 저장 ─────────────────────────────────────────────────────────

  Future<void> _saveNickname() async {
    final l = AppLocalizations.of(context)!;
    final trimmed = _nicknameController.text.trim();
    if (trimmed.isEmpty) {
      _showSnackBar(l.nicknameEmpty);
      return;
    }
    if (trimmed.length > 20) {
      _showSnackBar(l.nicknameTooLong);
      return;
    }

    setState(() => _nicknameSaving = true);
    try {
      await IdentityService.instance.setNickname(trimmed);
      // myNicknameProvider를 현재 값으로 갱신
      ref.read(myNicknameProvider.notifier).state = trimmed;
      _showSnackBar(l.nicknameSaved);
    } catch (_) {
      // SharedPreferences I/O 실패 시에도 스피너만 멈추고 아무 피드백이
      // 없던 문제 — 성공 토스트가 '저장됨'이라 거짓 성공으로 보일 위험도 있었다.
      if (mounted) {
        _showSnackBar(AppLocalizations.of(context)!.nicknameSaveFailed);
      }
    } finally {
      if (mounted) setState(() => _nicknameSaving = false);
    }
  }

  // ── 데이터 내보내기 ─────────────────────────────────────────────────────

  Future<void> _exportData() async {
    final l = AppLocalizations.of(context)!;
    final List<MeshMessage> messages;
    try {
      messages = await MessageDb.instance.loadAllMessages(limit: 10000);
    } catch (_) {
      _showSnackBar(l.exportFailed);
      return;
    }
    if (messages.isEmpty) {
      _showSnackBar(l.noDataToExport);
      return;
    }

    final jsonList = messages.map((m) => {
      'id': m.id,
      'channel': m.channelId,
      'sender': m.senderNickname,
      'content': m.content,
      'timestamp': m.timestamp.toIso8601String(),
      'type': m.messageType.name,
    }).toList();

    final jsonStr = const JsonEncoder.withIndent('  ').convert({
      'app': '재난톡',
      'exported_at': DateTime.now().toIso8601String(),
      'peer_id': IdentityService.instance.myPeerId,
      'nickname': IdentityService.instance.myNickname,
      'message_count': jsonList.length,
      'messages': jsonList,
    });

    // 클립보드에 복사 (파일 공유는 share_plus 패키지 필요)
    await Clipboard.setData(ClipboardData(text: jsonStr));
    if (mounted) {
      _showSnackBar(AppLocalizations.of(context)!.messagesCopied(messages.length));
    }
  }

  // ── 신고 내역 내보내기 ──────────────────────────────────────────────────

  Future<void> _exportReports() async {
    final l = AppLocalizations.of(context)!;
    final queue = ReportService.instance.queue;
    if (queue.isEmpty) {
      _showSnackBar(l.noReports);
      return;
    }

    final reportsList = queue.map((r) => r.toJson()).toList();
    final jsonStr = const JsonEncoder.withIndent('  ').convert({
      'app': '재난톡',
      'exported_at': DateTime.now().toIso8601String(),
      'peer_id': IdentityService.instance.myPeerId,
      'report_count': reportsList.length,
      'reports': reportsList,
    });

    await Clipboard.setData(ClipboardData(text: jsonStr));
    if (mounted) {
      _showSnackBar(AppLocalizations.of(context)!.reportsCopied(reportsList.length));
    }
  }

  // ── 모든 데이터 삭제 ─────────────────────────────────────────────────────

  Future<void> _deleteAllData() async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.deleteAllDataDialogTitle),
        content: Text(l.deleteAllDataDialogContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    // Captured before the awaits below: the user may leave the screen while
    // the deletion runs, and `ref` cannot be used after dispose.
    final container = ProviderScope.containerOf(context, listen: false);

    try {
      final prefs = await SharedPreferences.getInstance();
      // 온보딩 완료 플래그는 보존 (재동의 불필요)
      final onboardingComplete = prefs.getBool('onboarding_complete') ?? false;
      await prefs.clear();
      if (onboardingComplete) {
        await prefs.setBool('onboarding_complete', true);
      }
      // The services cache what was just wiped; without this, blocks, DM
      // consents, reports and the nickname stay in effect until restart.
      IdentityService.instance.reset();
      BlockService.instance.reset();
      ReportService.instance.reset();
      DmConsentService.instance.reset();
      await MessageDb.instance.deleteAllMessages();
      MeshManager.instance.clearLocalData();
    } catch (_) {
      if (mounted) {
        _showSnackBar(AppLocalizations.of(context)!.dataDeleteFailed);
      }
      return;
    } finally {
      // Re-read the cleared preferences. Without this the relay switch kept
      // showing (and BleMeshService kept applying) the deleted opt-in until
      // the next launch, and the language override stayed active.
      container.invalidate(relayConsentProvider);
      container.invalidate(localeProvider);
      container.invalidate(blockedPeersProvider);
      container.invalidate(myNicknameProvider);
      if (mounted) {
        _nicknameController.text = IdentityService.instance.myNickname;
      }
    }

    if (mounted) {
      _showSnackBar(AppLocalizations.of(context)!.dataDeletedToast);
    }
  }

  Future<void> _toggleRelay(bool value) async {
    try {
      await ref.read(relayConsentProvider.notifier).toggle(value);
    } catch (_) {
      // toggle() already rolled the switch back; tell the user why.
      if (mounted) _showSnackBar(AppLocalizations.of(context)!.saveFailed);
    }
  }

  // ── 법률 화면 이동 ───────────────────────────────────────────────────────

  void _openLegal(String type) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LegalScreen(type: type)),
    );
  }

  // ── 유틸리티 ─────────────────────────────────────────────────────────────

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── 섹션 카드 래퍼 ──────────────────────────────────────────────────────

  Widget _sectionCard({required List<Widget> children, bool isDanger = false}) {
    return Builder(
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        final bgColor = isDark
            ? cs.surfaceContainerHigh
            : cs.surfaceContainerLowest;

        return Container(
          margin: const EdgeInsets.symmetric(
            horizontal: JSpacing.lg,
            vertical: JSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: isDanger
                ? JColors.emergencyLight.withValues(alpha: JOpacity.subtle)
                : bgColor,
            borderRadius: BorderRadius.circular(JRadius.lg),
            border: isDanger
                ? Border(
                    left: BorderSide(
                      color: JColors.emergency,
                      width: 3,
                    ),
                  )
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(JRadius.lg),
            // ListTile paints its ink on the nearest Material. Without one
            // inside the coloured box above, the splash was hidden behind it
            // and ListTile asserted in debug builds.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: children,
              ),
            ),
          ),
        );
      },
    );
  }

  // ── 빌드 ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final peerId = ref.watch(myPeerIdProvider);
    final peerIdShort =
        peerId.length >= 8 ? peerId.substring(0, 8) : peerId;

    final connectedPeers =
        ref.watch(connectedPeersProvider).valueOrNull ?? [];

    final relayAsync = ref.watch(relayConsentProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.settingsTitle),
        centerTitle: false,
      ),
      body: ListView(
        children: [
          // ── 앱 소개 ────────────────────────────────────────────────────
          Container(
            margin: const EdgeInsets.all(JSpacing.lg),
            padding: const EdgeInsets.all(JSpacing.lg),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(JRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.cell_tower, color: Theme.of(context).colorScheme.primary, size: 24),
                    const SizedBox(width: JSpacing.sm),
                    Text(l.appTitle, style: JTextStyle.titleLarge.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    )),
                  ],
                ),
                const SizedBox(height: JSpacing.sm),
                Text(
                  l.appIntroDescription,
                  style: JTextStyle.bodyMediumLoose.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),

          // ── 언어 설정 ──────────────────────────────────────────────────
          _SectionHeader(label: l.languageSection),
          _sectionCard(
            children: [
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(l.languageLabel),
                trailing: PopupMenuButton<String?>(
                  initialValue: ref.watch(localeProvider).valueOrNull?.languageCode,
                  onSelected: (code) {
                    ref.read(localeProvider.notifier).setLocale(
                      code != null ? Locale(code) : null,
                    );
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem(value: null, child: Text(l.languageSystem)),
                    PopupMenuItem(value: 'ko', child: Text(l.languageKorean)),
                    PopupMenuItem(value: 'en', child: Text(l.languageEnglish)),
                    PopupMenuItem(value: 'ja', child: Text(l.languageJapanese)),
                    PopupMenuItem(value: 'zh', child: Text(l.languageChinese)),
                  ],
                  // 48dp tap target; the bare Text was ~20dp tall.
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_localeName(
                          ref.watch(localeProvider).valueOrNull?.languageCode,
                          l,
                        )),
                        const Icon(Icons.arrow_drop_down),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 닉네임 변경 ──────────────────────────────────────────────────
          _SectionHeader(label: l.nicknameSection),
          _sectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: JSpacing.lg, vertical: JSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nicknameController,
                        maxLength: 20,
                        decoration: InputDecoration(
                          labelText: l.nicknameLabel,
                          hintText: l.nicknameHint,
                          counterText: '',
                        ),
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(20),
                        ],
                        onSubmitted: (_) => _saveNickname(),
                      ),
                    ),
                    const SizedBox(width: JSpacing.md),
                    IntrinsicHeight(
                      child: FilledButton(
                        onPressed: _nicknameSaving ? null : _saveNickname,
                        child: _nicknameSaving
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(context).colorScheme.onPrimary,
                                ),
                              )
                            : Text(l.save),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 릴레이 동의 ──────────────────────────────────────────────────
          _SectionHeader(label: l.relaySection),
          _sectionCard(
            children: [
              relayAsync.when(
                data: (enabled) {
                  final cs = Theme.of(context).colorScheme;
                  return SwitchListTile(
                    // DynamicColor 테마에서 스위치 on/off 색상 대비가 약해
                    // 현재 상태를 알기 어렵다는 피드백 → 제목 옆에 아이콘+라벨,
                    // 스위치 자체 색도 primary/outline 으로 강제해서 명시함.
                    // Wrap, not Row: a long localized title or large text
                    // moves the status badge to the next line instead of
                    // overflowing.
                    title: Wrap(
                      spacing: JSpacing.sm,
                      runSpacing: JSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(l.relayToggleTitle),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: JSpacing.xs,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: enabled
                                ? cs.primary.withValues(alpha: 0.15)
                                : cs.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(JRadius.xs),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                enabled
                                    ? Icons.check_circle
                                    : Icons.circle_outlined,
                                size: 12,
                                color: enabled
                                    ? cs.primary
                                    : cs.onSurface.withValues(alpha: 0.5),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                enabled ? l.relayStatusOn : l.relayStatusOff,
                                style: JTextStyle.label.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: enabled
                                      ? cs.primary
                                      : cs.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      // 두 subtitle 은 항상 2줄로 맞춰 켜짐/꺼짐 토글 시 카드
                      // 높이가 바뀌면서 생기는 레이아웃 점프(line break 변경)를 방지.
                      enabled ? l.relayEnabledSubtitle : l.relayDisabledSubtitle,
                      style: JTextStyle.caption.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                    value: enabled,
                    activeThumbColor: cs.primary,
                    activeTrackColor: cs.primary.withValues(alpha: 0.5),
                    inactiveThumbColor: cs.outline,
                    inactiveTrackColor: cs.surfaceContainerHighest,
                    onChanged: _toggleRelay,
                  );
                },
                loading: () => ListTile(
                  title: Text(l.relayToggleTitle),
                  trailing: const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (e, _) => ListTile(
                  title: Text(l.relayToggleTitle),
                  subtitle: Text(l.settingsLoadFailed),
                ),
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 내 정보 ──────────────────────────────────────────────────────
          _SectionHeader(label: l.myInfoSection),
          _sectionCard(
            children: [
              ListTile(
                leading: const Icon(Icons.fingerprint),
                title: Text(l.peerIdLabel),
                subtitle: Text(
                  peerIdShort.toUpperCase(),
                  style: const TextStyle(
                    // Platform-specific monospace rendering — uses tabular figures
                    // for consistent digit alignment across iOS and Android.
                    // Note: 'monospace' is not a real font family on all platforms;
                    // rely on fontFeatures for numeric alignment instead.
                    fontFeatures: [FontFeature.tabularFigures()],
                    letterSpacing: 1.2,
                  ),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  tooltip: l.copyTooltip,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: peerIdShort));
                    _showSnackBar(l.peerIdCopied);
                  },
                ),
              ),
              const Divider(height: 1, indent: JSpacing.lg, endIndent: JSpacing.lg),
              ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(l.bleStatusLabel),
                subtitle: Text(l.connectedPeersCount(connectedPeers.length)),
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 앱 정보 ──────────────────────────────────────────────────────
          _SectionHeader(label: l.appInfoSection),
          _sectionCard(
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l.versionLabel),
                trailing: Text(
                  _appVersion.isNotEmpty ? _appVersion : '...',
                  style: JTextStyle.bodyMedium.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const Divider(height: 1, indent: JSpacing.lg, endIndent: JSpacing.lg),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(l.privacyPolicyLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openLegal('privacy'),
              ),
              const Divider(height: 1, indent: JSpacing.lg, endIndent: JSpacing.lg),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l.termsLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openLegal('terms'),
              ),
              const Divider(height: 1, indent: JSpacing.lg, endIndent: JSpacing.lg),
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: Text(l.communityGuidelinesLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openLegal('guidelines'),
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 안전 ──────────────────────────────────────────────────────────
          _SectionHeader(label: l.safetySection),
          _sectionCard(
            children: [
              ListTile(
                leading: const Icon(Icons.block),
                title: Text(l.blockedUsersLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BlockedUsersScreen(),
                  ),
                ),
              ),
              const Divider(height: 1, indent: JSpacing.lg, endIndent: JSpacing.lg),
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(l.exportReportsLabel),
                subtitle: Text(
                  l.exportReportsSubtitle,
                  style: JTextStyle.caption.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _exportReports,
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 데이터 관리 ──────────────────────────────────────────────────
          _SectionHeader(label: l.dataSection),
          _sectionCard(
            children: [
              ListTile(
                leading: const Icon(Icons.upload_outlined),
                title: Text(l.exportDataLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: _exportData,
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xs),

          // ── 위험 영역 (데이터 삭제) ────────────────────────────────────────
          _SectionHeader(label: l.dangerZoneSection),
          _sectionCard(
            isDanger: true,
            children: [
              ListTile(
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  l.deleteAllDataLabel,
                  style: JTextStyle.bodyMediumSemibold.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                subtitle: Text(
                  l.deleteAllDataSubtitle,
                  style: JTextStyle.caption.copyWith(
                    color: Theme.of(context).colorScheme.error.withValues(alpha: 0.7),
                  ),
                ),
                onTap: _deleteAllData,
              ),
            ],
          ),
          const SizedBox(height: JSpacing.xxxl),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 섹션 헤더 위젯
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  final String label;

  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          const EdgeInsets.fromLTRB(JSpacing.lg, JSpacing.xl, JSpacing.lg, JSpacing.xs),
      // Lets screen-reader users jump between sections.
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: JTextStyle.label.copyWith(
            color: Theme.of(context).colorScheme.primary,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}
