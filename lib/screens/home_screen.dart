import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../core/location/location_service.dart';
import '../core/mesh/mesh_manager.dart';
import '../core/safety/dm_consent_service.dart';
import '../providers/mesh_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/ble_status_indicator.dart';
import '../widgets/empty_state.dart';
import '../widgets/jaenan_action_tray.dart';
import '../widgets/jaenan_alert_drawer.dart';
import 'chat_screen.dart';
import 'peers_screen.dart';
import 'settings_screen.dart';

/// ListTile leading 열 너비 기반 구분선 들여쓰기:
/// 수평 패딩(lg=16) + CircleAvatar 기본 지름(40) + 내부 간격(lg=16) = 72
const double _kListTileLeadingIndent = JSpacing.lg + 40 + JSpacing.lg;

/// 홈 화면 — 채널 목록 + 네비게이션
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentIndex = 0;
  bool _sosSending = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l.appTitle,
          style: JTextStyle.titleMedium.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
        actions: [
          // Scale the pill down rather than overflow the toolbar when a
          // large font size makes it wider than the space next to the title.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 168),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: BleStatusIndicator(),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l.settingsTooltip,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
          const SizedBox(width: JSpacing.xs),
        ],
      ),
      // IndexedStack keeps the hidden tab's animations ticking (peers-tab
      // scanning spinner); TickerMode stops them while the tab is not shown.
      body: IndexedStack(
        index: _currentIndex,
        children: [
          TickerMode(
            enabled: _currentIndex == 0,
            child: const _ChannelListView(),
          ),
          TickerMode(
            enabled: _currentIndex == 1,
            child: const PeersScreen(),
          ),
        ],
      ),
      floatingActionButton: _buildFabs(colorScheme),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.chat_outlined),
            selectedIcon: const Icon(Icons.chat),
            label: l.chatTab,
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_outlined),
            selectedIcon: const Icon(Icons.people),
            label: l.peersTab,
          ),
        ],
      ),
    );
  }

  /// SOS FAB는 항상 표시. 채널 탭에서는 "+" 채널 생성 mini-FAB도 함께 표시.
  Widget _buildFabs(ColorScheme colorScheme) {
    final l = AppLocalizations.of(context)!;
    final sosFab = FloatingActionButton(
      heroTag: 'sos_fab',
      onPressed: _sosSending ? null : () => _showSosDialog(context),
      backgroundColor: _sosSending
          ? JColors.emergency.withValues(alpha: JOpacity.secondary)
          : JColors.emergency,
      foregroundColor: colorScheme.onError,
      elevation: 6,
      shape: const CircleBorder(),
      child: _sosSending
          ? SizedBox(
              width: JIconSize.lg,
              height: JIconSize.lg,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colorScheme.onError,
              ),
            )
          : const Text(
              'SOS',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
    );

    if (_currentIndex != 0) {
      // 피어 탭: SOS만 표시
      return sosFab;
    }

    // 채널 탭: SOS (하단) + "+" 채널 생성 (SOS 위)
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton.small(
          heroTag: 'create_channel_fab',
          onPressed: () => _showCreateChannelDialog(context),
          tooltip: l.createChannelTooltip,
          child: const Icon(Icons.add),
        ),
        const SizedBox(height: JSpacing.md),
        sosFab,
      ],
    );
  }

  void _showCreateChannelDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => const _CreateChannelDialog(),
    );
  }

  Future<void> _showSosDialog(BuildContext context) async {
    HapticFeedback.heavyImpact();
    final l = AppLocalizations.of(context)!;
    final confirmed = await showJaenanAlertDrawer(
      context: context,
      title: l.sosDrawerTitle,
      description: l.sosDrawerDescription,
      buttonLabel: l.sosSendButton,
      icon: Icons.sos,
      barrierDismissible: false,
    );
    if (confirmed && mounted) {
      _sendSos();
    }
  }

  /// GPS 위치 조회 후 SOS 전송
  Future<void> _sendSos() async {
    if (_sosSending) return;
    setState(() => _sosSending = true);

    try {
      final position =
          await LocationService.instance.getCurrentPosition();

      if (!mounted) return;

      final String sosText;
      if (position != null) {
        sosText = LocationService.instance.sosMessageWithLocation(
          position.latitude,
          position.longitude,
        );
      } else {
        sosText = LocationService.sosMessageNoLocation;
      }

      final manager = ref.read(meshManagerProvider);
      // 전송 전 연결 상태 스냅샷 — 실패 사유 구분에 사용.
      // 전송 직후에 확인하면 짧은 연결 끊김으로 인한 오판 가능성이 있음.
      final hadPeer = manager.hasAnyConnectedPeer;
      final sent = await manager.sendBroadcast(sosText,
          channelId: MeshManager.emergencyChannelId);

      if (!mounted) return;
      final colorScheme = Theme.of(context).colorScheme;
      final l = AppLocalizations.of(context)!;
      final String toastText;
      final Color toastColor;
      if (sent) {
        toastText = position != null
            ? l.sosSentWithLocation
            : l.sosSentNoLocation;
        toastColor = JColors.emergency;
      } else if (!hadPeer) {
        // 주변에 연결된 재난톡 사용자가 없음 — BLE 문제가 아님.
        toastText = l.sosNoPeers;
        toastColor = colorScheme.secondaryContainer;
      } else {
        // 피어는 있었지만 실제 BLE/암호화 에러로 실패.
        toastText = l.sosSendFailed;
        toastColor = colorScheme.error;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            toastText,
            style: TextStyle(
              color: toastColor == colorScheme.secondaryContainer
                  ? colorScheme.onSecondaryContainer
                  : Colors.white,
            ),
          ),
          backgroundColor: toastColor,
        ),
      );
    } finally {
      if (mounted) setState(() => _sosSending = false);
    }
  }
}

// ---------------------------------------------------------------------------
// 섹션 헤더 위젯
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(
        left: JSpacing.lg,
        right: JSpacing.lg,
        top: JSpacing.md,
        bottom: JSpacing.xs,
      ),
      child: Text(
        title,
        style: JTextStyle.label.copyWith(color: colorScheme.primary),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 채널 목록 리스트 아이템 타입
// ---------------------------------------------------------------------------

/// 채널 목록의 각 행 — 섹션 헤더 또는 채널 아이템
sealed class _ListRow {}

final class _HeaderRow extends _ListRow {
  final String title;
  _HeaderRow(this.title);
}

final class _ChannelRow extends _ListRow {
  final _ChannelItem item;
  _ChannelRow(this.item);
}

// ---------------------------------------------------------------------------
// 채널 목록 뷰
// ---------------------------------------------------------------------------

/// 채널 목록 뷰
class _ChannelListView extends ConsumerWidget {
  const _ChannelListView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channelsAsync = ref.watch(joinedChannelsProvider);
    final channels = channelsAsync.valueOrNull ??
        ref.read(meshManagerProvider).joinedChannels;
    final discovered = ref.watch(discoveredChannelsProvider);
    final dmConversations =
        ref.watch(dmConversationsProvider).valueOrNull ?? {};
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;

    if (channels.isEmpty && discovered.isEmpty && dmConversations.isEmpty) {
      return EmptyState(
        icon: Icons.chat_bubble_outline,
        title: l.noChannelsTitle,
        subtitle: l.noChannelsSubtitle,
      );
    }

    void showLeaveChannelDialog(
        BuildContext context, WidgetRef ref, String channelId) {
      final ld = AppLocalizations.of(context)!;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ld.leaveChannelTitle),
          content: Text(ld.leaveChannelContent),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ld.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              onPressed: () {
                ref.read(meshManagerProvider).leaveChannel(channelId);
                Navigator.pop(ctx);
              },
              child: Text(ld.leave),
            ),
          ],
        ),
      );
    }

    // 참여 채널과 발견 채널을 섹션으로 분리한 행 목록 구성
    final rows = <_ListRow>[];

    if (channels.isNotEmpty) {
      rows.add(_HeaderRow(l.joinedChannelsHeader));
      for (final id in channels) {
        rows.add(_ChannelRow(_ChannelItem(id, joined: true)));
      }
    }

    if (discovered.isNotEmpty) {
      rows.add(_HeaderRow(l.discoveredChannelsHeader));
      for (final entry in discovered.entries) {
        rows.add(_ChannelRow(_ChannelItem(entry.key,
            joined: false, isProtected: entry.value)));
      }
    }

    if (dmConversations.isNotEmpty) {
      rows.add(_HeaderRow(l.dmHeader));
      for (final entry in dmConversations.entries) {
        rows.add(_ChannelRow(_ChannelItem.dm(
          entry.key,
          nickname: entry.value.nickname,
          consentState: entry.value.state,
        )));
      }
    }

    return ListView.builder(
      // Bottom inset clears the stacked FABs (mini 40 + gap 12 + SOS 56 +
      // margin 16) so the last rows' join buttons are never covered.
      padding: const EdgeInsets.only(
        top: JSpacing.xs,
        bottom: 140,
      ),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];

        if (row is _HeaderRow) {
          return _SectionHeader(row.title);
        }


        final channelRow = row as _ChannelRow;
        final item = channelRow.item;

        if (item.isDm) {
          return _buildDmTile(context, ref, item, theme);
        }

        final channelId = item.id;
        final isDiscovered = !item.joined;
        final isLobby = channelId == 'lobby';
        final isEmergency = channelId == MeshManager.emergencyChannelId;

        final displayName = isLobby
            ? l.lobbyChannelName
            : isEmergency
                ? l.emergencyChannelName
                : channelId;

        final avatarBg = isLobby
            ? theme.colorScheme.primaryContainer
            : isEmergency
                ? JColors.emergencyLight
                : theme.colorScheme.secondaryContainer;

        final avatarFg = isLobby
            ? theme.colorScheme.primary
            : isEmergency
                ? JColors.emergency
                : theme.colorScheme.secondary;

        final icon = isLobby
            ? Icons.public
            : isEmergency
                ? Icons.emergency
                : Icons.tag;

        final canLeave = !isLobby && !isEmergency;

        // 마지막 메시지 미리보기 — 발견 채널은 참여 안 됐으므로 정적 힌트 사용
        final String subtitleText;
        if (isDiscovered) {
          subtitleText = l.discoveredChannelSubtitle;
        } else if (isLobby) {
          subtitleText = l.lobbyChannelSubtitle;
        } else if (isEmergency) {
          subtitleText = l.emergencyChannelSubtitle;
        } else {
          subtitleText = l.privateChannelSubtitle;
        }

        final hintSubtitle = Text(
          subtitleText,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: JTextStyle.caption.copyWith(
            color:
                theme.colorScheme.onSurface.withValues(alpha: JOpacity.hint),
          ),
        );

        // 참여 중인 채널은 마지막 메시지 내용으로 덮어씀.
        // Scoped Consumer: a new message rebuilds only this row's subtitle.
        final Widget subtitleWidget = isDiscovered
            ? hintSubtitle
            : Consumer(
                builder: (context, ref, _) {
                  final preview = ref
                      .watch(channelLastMessagePreviewProvider(channelId));
                  if (preview == null) return hintSubtitle;
                  return Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JTextStyle.bodySmall.copyWith(
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: JOpacity.secondary),
                    ),
                  );
                },
              );

        // 다음 행이 헤더이거나 마지막 행이면 구분선 없음
        final bool showDivider = () {
          if (index >= rows.length - 1) return false;
          final next = rows[index + 1];
          return next is _ChannelRow;
        }();

        return Column(
          key: ValueKey(channelId),
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: avatarBg,
                child: Icon(icon, color: avatarFg),
              ),
              title: Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: JTextStyle.bodyLargeSemibold.copyWith(
                  color: isEmergency ? JColors.emergency : null,
                ),
              ),
              subtitle: subtitleWidget,
              trailing: isDiscovered
                  ? _JoinChannelButton(
                      channelId: channelId,
                      isProtected: item.isProtected,
                    )
                  : const Icon(Icons.chevron_right),
              onTap: isDiscovered
                  ? null
                  : () {
                      ref.read(meshManagerProvider).switchChannel(channelId);
                      Navigator.push(context, ChatScreen.route(channelId));
                    },
              onLongPress: canLeave
                  ? () => showLeaveChannelDialog(context, ref, channelId)
                  : null,
            ),
            if (showDivider)
              const Divider(height: 1, indent: _kListTileLeadingIndent),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 채널 생성 / 참여 다이얼로그
// ---------------------------------------------------------------------------

/// Longest channel name the create dialog accepts. The name travels in
/// every channel announce and message packet, so it has to stay short.
const int _kMaxChannelNameLength = 32;

/// 채널 생성 다이얼로그 — joins the channel itself and closes on success.
///
/// A widget (not an inline builder) so the controllers are disposed with the
/// dialog and errors are shown inside it; a SnackBar would sit behind the
/// dialog barrier. The join runs here so a refusal keeps the dialog open
/// with what the user typed.
class _CreateChannelDialog extends ConsumerStatefulWidget {
  const _CreateChannelDialog();

  @override
  ConsumerState<_CreateChannelDialog> createState() =>
      _CreateChannelDialogState();
}

/// Why the create dialog could not join, shown under the matching field.
enum _CreateChannelError { invalidName, needsPassword, joinFailed }

class _CreateChannelDialogState extends ConsumerState<_CreateChannelDialog> {
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  _CreateChannelError? _error;
  bool _joining = false;

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_joining) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    // 예약어 및 특수 접두사 방지
    final lower = name.toLowerCase();
    if (lower == 'lobby' ||
        lower == '긴급' ||
        name.startsWith('@') ||
        name.startsWith('#')) {
      setState(() => _error = _CreateChannelError.invalidName);
      return;
    }
    final typed = _passwordController.text;
    final password = typed.isNotEmpty ? typed : null;

    setState(() {
      _joining = true;
      _error = null;
    });
    var joined = false;
    try {
      joined = await ref
          .read(meshManagerProvider)
          .joinChannel(name, password: password);
    } catch (_) {
      joined = false;
    }
    if (!mounted) return;
    if (joined) {
      Navigator.pop(context);
      return;
    }
    // joinChannel refuses a channel known to be protected when no password
    // is given (joining keyless would send plaintext). With a password, a
    // refusal means the key could not be derived.
    setState(() {
      _joining = false;
      _error = password == null
          ? _CreateChannelError.needsPassword
          : _CreateChannelError.joinFailed;
    });
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.createChannelTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            maxLength: _kMaxChannelNameLength,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: l.channelNameHint,
              prefixText: '#',
              counterText: '',
              errorText: _error == _CreateChannelError.invalidName
                  ? l.invalidChannelName
                  : null,
            ),
            autofocus: true,
            onChanged: (_) => _clearError(),
          ),
          const SizedBox(height: JSpacing.md),
          TextField(
            controller: _passwordController,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: l.channelPasswordHint,
              prefixIcon: const Icon(Icons.lock_outline),
              errorMaxLines: 3,
              errorText: switch (_error) {
                _CreateChannelError.needsPassword =>
                  l.channelProtectedNeedsPassword,
                _CreateChannelError.joinFailed => l.channelJoinFailed,
                _ => null,
              },
            ),
            obscureText: true,
            onChanged: (_) => _clearError(),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        // Disabled until a name is typed and while a join is in flight,
        // instead of silently ignoring taps.
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _nameController,
          builder: (context, value, _) => FilledButton(
            onPressed:
                _joining || value.text.trim().isEmpty ? null : _submit,
            child: Text(l.create),
          ),
        ),
      ],
    );
  }
}

/// 비밀번호 입력 다이얼로그 — pops the entered password or null on cancel.
///
/// Owns its controller: disposing it right after `showDialog` returns hit
/// the TextField while the dialog was still animating out.
class _ChannelPasswordDialog extends StatefulWidget {
  const _ChannelPasswordDialog();

  @override
  State<_ChannelPasswordDialog> createState() => _ChannelPasswordDialogState();
}

class _ChannelPasswordDialogState extends State<_ChannelPasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.channelPasswordTitle),
      content: TextField(
        controller: _controller,
        obscureText: true,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: l.enterPasswordHint,
          prefixIcon: const Icon(Icons.lock_outline),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.isEmpty ? null : _submit,
            child: Text(l.join),
          ),
        ),
      ],
    );
  }
}

/// 발견된 채널의 "참여" 버튼 — 참여 처리 중 중복 탭 방지.
class _JoinChannelButton extends ConsumerStatefulWidget {
  final String channelId;
  final bool isProtected;

  const _JoinChannelButton({
    required this.channelId,
    required this.isProtected,
  });

  @override
  ConsumerState<_JoinChannelButton> createState() =>
      _JoinChannelButtonState();
}

class _JoinChannelButtonState extends ConsumerState<_JoinChannelButton> {
  bool _joining = false;

  Future<void> _join() async {
    if (_joining) return;
    String? password;
    if (widget.isProtected) {
      password = await showDialog<String>(
        context: context,
        builder: (_) => const _ChannelPasswordDialog(),
      );
      if (password == null || password.isEmpty || !mounted) return;
    }
    // Key derivation for a protected channel takes a moment; without the
    // guard a second tap starts a second join.
    setState(() => _joining = true);
    var joined = false;
    try {
      joined = await ref
          .read(meshManagerProvider)
          .joinChannel(widget.channelId, password: password);
    } catch (_) {
      joined = false;
    } finally {
      if (mounted) setState(() => _joining = false);
    }
    if (joined || !mounted) return;
    // A refused join used to look like nothing happened.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.channelJoinFailed),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(AppLocalizations.of(context)!.join);
    final onPressed = _joining ? null : _join;
    return widget.isProtected
        ? FilledButton.tonalIcon(
            onPressed: onPressed,
            icon: const Icon(Icons.lock_outline, size: JIconSize.sm),
            label: label,
          )
        : FilledButton.tonal(onPressed: onPressed, child: label);
  }
}

class _ChannelItem {
  final String id;
  final bool joined;
  final bool isProtected;
  final bool isDm;
  final String? dmNickname;
  final DmConsentState? consentState;

  const _ChannelItem(this.id, {required this.joined, this.isProtected = false})
      : isDm = false,
        dmNickname = null,
        consentState = null;

  const _ChannelItem.dm(this.id,
      {required String nickname, required DmConsentState this.consentState})
      : joined = false,
        isProtected = false,
        isDm = true,
        dmNickname = nickname;
}

// ---------------------------------------------------------------------------
// DM tile + consent dialog
// ---------------------------------------------------------------------------

Widget _buildDmTile(
    BuildContext context, WidgetRef ref, _ChannelItem item, ThemeData theme) {
  final nickname = item.dmNickname ?? '';
  // First grapheme, not first code unit: nickname[0] on an emoji-leading
  // name is a lone surrogate, which Text refuses to render.
  final initial = nickname.isNotEmpty ? nickname.characters.first : '?';
  final isPending = item.consentState == DmConsentState.pending;
  final isDeclined = item.consentState == DmConsentState.declined;
  final isAccepted = item.consentState == DmConsentState.accepted;
  final l = AppLocalizations.of(context)!;

  final IconData leadingIcon;
  final String subtitle;
  final double avatarAlpha;

  if (isPending) {
    leadingIcon = Icons.mark_email_unread;
    subtitle = l.dmPendingSubtitle;
    avatarAlpha = 1.0;
  } else if (isDeclined) {
    leadingIcon = Icons.mail_outline;
    subtitle = l.dmDeclinedSubtitle;
    avatarAlpha = 0.5;
  } else {
    leadingIcon = Icons.chat_bubble;
    subtitle = l.dmAcceptedSubtitle;
    avatarAlpha = 1.0;
  }

  // AnimatedSwitcher keyed on consent state → smooth cross-fade on
  // pending ↔ accepted ↔ declined transitions.
  return AnimatedSwitcher(
    duration: JDuration.normal,
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: child,
    ),
    child: KeyedSubtree(
      key: ValueKey('${item.id}-${item.consentState}'),
      child: ListTile(
    leading: Opacity(
      opacity: avatarAlpha,
      child: CircleAvatar(
        backgroundColor: JColors.avatarColor(item.id),
        child: isAccepted
            ? Text(initial,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold))
            : Icon(leadingIcon, color: Colors.white, size: 20),
      ),
    ),
    title: Text(
      nickname,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: JTextStyle.bodyLargeSemibold.copyWith(
        color: isDeclined
            ? theme.colorScheme.onSurface.withValues(alpha: JOpacity.hint)
            : null,
      ),
    ),
    subtitle: Text(
      subtitle,
      style: JTextStyle.caption.copyWith(
        color: isPending
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurface.withValues(alpha: JOpacity.hint),
      ),
    ),
    trailing: isPending
        ? Container(
            width: JSpacing.sm,
            height: JSpacing.sm,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              shape: BoxShape.circle,
            ),
          )
        : const Icon(Icons.chevron_right),
    onTap: () {
      if (isAccepted) {
        Navigator.push(context, ChatScreen.route('@${item.id}'));
      } else {
        _showDmConsentDialog(context, ref, item, theme);
      }
    },
      ),
    ),
  );
}

void _showDmConsentDialog(
    BuildContext context, WidgetRef ref, _ChannelItem item, ThemeData theme) {
  final nickname = item.dmNickname ?? '';
  // First grapheme, not first code unit: nickname[0] on an emoji-leading
  // name is a lone surrogate, which Text refuses to render.
  final initial = nickname.isNotEmpty ? nickname.characters.first : '?';
  final shortId = item.id.length >= 8 ? item.id.substring(0, 8) : item.id;
  final l = AppLocalizations.of(context)!;

  showJaenanActionTray(
    context: context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: JColors.avatarColor(item.id),
          child: Text(initial,
              style: JTextStyle.displayMedium.copyWith(
                color: Colors.white,
              )),
        ),
        const SizedBox(height: JSpacing.lg),
        Text(
          nickname,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: JTextStyle.displayMedium,
        ),
        const SizedBox(height: JSpacing.xs),
        Text(
          l.dmConsentId(shortId.toUpperCase()),
          style: JTextStyle.caption.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: JOpacity.hint),
          ),
        ),
        const SizedBox(height: JSpacing.xl),
        Text(
          l.dmConsentQuestion,
          style: JTextStyle.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: JSpacing.xxl),
        _DmConsentActions(item: item, outerContext: context),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// DM 동의 액션 버튼 — 수락 중 더블탭/바깥 탭으로 인한 중복 accept() 방지
// ---------------------------------------------------------------------------

class _DmConsentActions extends StatefulWidget {
  final _ChannelItem item;
  final BuildContext outerContext;

  const _DmConsentActions({required this.item, required this.outerContext});

  @override
  State<_DmConsentActions> createState() => _DmConsentActionsState();
}

class _DmConsentActionsState extends State<_DmConsentActions> {
  bool _accepting = false;

  Future<void> _accept() async {
    if (_accepting) return;
    setState(() => _accepting = true);
    try {
      await DmConsentService.instance.accept(widget.item.id);
      if (!mounted) return;
      Navigator.pop(context);
      if (!widget.outerContext.mounted) return;
      Navigator.push(
          widget.outerContext, ChatScreen.route('@${widget.item.id}'));
    } catch (_) {
      if (!mounted) return;
      setState(() => _accepting = false);
      if (!widget.outerContext.mounted) return;
      ScaffoldMessenger.of(widget.outerContext).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(widget.outerContext)!.dmAcceptFailed)),
      );
    }
  }

  void _decline() {
    if (_accepting) return;
    DmConsentService.instance.decline(widget.item.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _accepting ? null : _decline,
            child: Text(l.decline),
          ),
        ),
        const SizedBox(width: JSpacing.md),
        Expanded(
          child: FilledButton(
            onPressed: _accepting ? null : _accept,
            child: _accepting
                ? const SizedBox(
                    width: JIconSize.md,
                    height: JIconSize.md,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(l.accept),
          ),
        ),
      ],
    );
  }
}
