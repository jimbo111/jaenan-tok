import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../core/location/location_service.dart';
import '../core/safety/block_service.dart';
import '../core/safety/dm_consent_service.dart';
import '../providers/safety_providers.dart';
import '../models/message.dart';
import '../theme/app_theme.dart';
import 'report_dialog.dart';
import '../providers/mesh_providers.dart';
import '../widgets/message_bubble.dart';
import '../widgets/ble_status_indicator.dart';

/// 채팅 화면
class ChatScreen extends ConsumerStatefulWidget {
  final String channelId;

  const ChatScreen({super.key, required this.channelId});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  /// 이전 메시지 수 — 새 메시지 감지에 사용
  int _previousMessageCount = 0;

  /// 사용자가 스크롤을 위로 올려 있고 새 메시지가 도착한 경우 true
  bool _showNewMessageBanner = false;

  /// 위치 공유 요청 진행 중 여부
  bool _locationSharing = false;

  /// 사용자가 맨 아래에서 100px 이내에 있는지 여부
  bool get _isNearBottom {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return pos.maxScrollExtent - pos.pixels <= 100;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // 새 메시지 도착 감지 — build() 외부에서 처리
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.listen<List<MeshMessage>>(
        channelMessagesProvider(widget.channelId),
        (previous, next) {
          if (next.length > (previous?.length ?? 0)) {
            _handleNewMessages(next);
          }
        },
      );
    });
  }

  void _onScroll() {
    if (_isNearBottom && _showNewMessageBanner) {
      setState(() => _showNewMessageBanner = false);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleNewMessages(List<MeshMessage> messages) {
    final count = messages.length;
    if (count <= _previousMessageCount) {
      _previousMessageCount = count;
      return;
    }
    _previousMessageCount = count;

    // 2프레임 대기: 1프레임에서 ListView가 새 아이템 레이아웃 → 2프레임에서 maxScrollExtent 갱신
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isNearBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scrollController.hasClients) return;
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: JDuration.normal,
            curve: Curves.easeOutCubic,
          );
        });
      } else {
        if (!_showNewMessageBanner) {
          setState(() => _showNewMessageBanner = true);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messages = ref.watch(channelMessagesProvider(widget.channelId));
    final myPeerId = ref.watch(myPeerIdProvider);
    final peersAsync = ref.watch(connectedPeersProvider);
    final peerCount = peersAsync.valueOrNull?.length ?? 0;

    final isEmergencyChannel = widget.channelId == '#긴급';
    final isDm = widget.channelId.startsWith('@');
    final l = AppLocalizations.of(context)!;
    String displayName;
    if (widget.channelId == 'lobby') {
      displayName = l.lobbyTitle;
    } else if (isEmergencyChannel) {
      displayName = l.emergencyTitle;
    } else if (isDm) {
      final peerId = widget.channelId.substring(1);
      final peers = peersAsync.valueOrNull ?? [];
      final matches = peers.where((p) => p.id == peerId);
      if (matches.isNotEmpty && matches.first.nickname.isNotEmpty) {
        displayName = matches.first.nickname;
      } else {
        // 피어가 연결 해제된 경우에도 consent에 저장된 닉네임이 있으면 보여주고,
        // 없을 때만 8자 ID로 폴백한다.
        final consentNick =
            DmConsentService.instance.consents[peerId]?.nickname;
        displayName = (consentNick != null && consentNick.isNotEmpty)
            ? consentNick
            : peerId.substring(0, peerId.length.clamp(0, 8));
      }
    } else {
      displayName = widget.channelId;
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor:
            isEmergencyChannel ? JColors.emergencyDark : null,
        foregroundColor: isEmergencyChannel ? theme.colorScheme.onPrimary : null,
        title: Text(displayName, style: JTextStyle.titleMedium),
        actions: const [
          BleStatusIndicator(),
          SizedBox(width: JSpacing.md),
        ],
      ),
      body: Column(
        children: [
          // 긴급 채널 안내 배너
          if (isEmergencyChannel)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: JSpacing.md, vertical: JSpacing.sm),
              color: JColors.emergencyLight,
              child: Row(
                children: [
                  const Icon(Icons.emergency,
                      size: 18, color: JColors.emergency),
                  const SizedBox(width: JSpacing.sm),
                  Expanded(
                    child: Text(
                      l.emergencyBanner,
                      style: JTextStyle.label.copyWith(
                        color: JColors.emergencyOnLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 솔로 모드 배너 (피어 0명일 때 — 긴급 채널 포함)
          if (peerCount == 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: JSpacing.md,
                vertical: JSpacing.xsm,
              ),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: theme.colorScheme.primary,
                    width: 3,
                  ),
                ),
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.bluetooth_searching,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: JSpacing.sm),
                  Expanded(
                    child: Text(
                      l.soloModeBanner,
                      style: JTextStyle.caption.copyWith(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 메시지 목록
          Expanded(
            child: Stack(
              children: [
                messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.forum_outlined,
                              size: JSpacing.massive,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.25),
                            ),
                            const SizedBox(height: JSpacing.lg),
                            Text(
                              l.emptyMessagesTitle,
                              style: JTextStyle.titleMedium.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: JSpacing.sm),
                            Text(
                              l.emptyMessagesSubtitle,
                              style: JTextStyle.bodySmall.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.55),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding:
                            const EdgeInsets.symmetric(vertical: JSpacing.sm),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final message = messages[index];

                          // 날짜 구분선 (오늘/어제/날짜)
                          Widget? dateSeparator;
                          if (index == 0 ||
                              !_isSameDay(message.timestamp,
                                  messages[index - 1].timestamp)) {
                            dateSeparator = _DateSeparator(
                                date: message.timestamp);
                          }

                          // 발신자 그룹화: 같은 발신자가 2분 이내에 연속 메시지를 보낸 경우
                          // 첫 번째 이후 메시지는 아바타·이름을 숨깁니다.
                          // 시스템 메시지는 그룹화에서 제외합니다.
                          final bool showSender;
                          if (message.senderId == 'system' || index == 0) {
                            showSender = true;
                          } else {
                            final prev = messages[index - 1];
                            final sameDay = _isSameDay(
                                message.timestamp, prev.timestamp);
                            final withinWindow = sameDay &&
                                message.timestamp
                                        .difference(prev.timestamp)
                                        .inMinutes
                                        .abs() <
                                    2;
                            showSender = !withinWindow ||
                                prev.senderId != message.senderId ||
                                prev.senderId == 'system';
                          }

                          return Column(
                            key: ValueKey(message.id),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ?dateSeparator,
                              MessageBubble(
                                message: message,
                                isMe: message.senderId == myPeerId,
                                showSender: showSender,
                                onReport: (msg) async {
                                  final reported = await ReportDialog.show(context, msg);
                                  if (reported == true && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(AppLocalizations.of(context)!.reportSubmitted)),
                                    );
                                  }
                                },
                                onBlock: (msg) async {
                                  final bl = AppLocalizations.of(context)!;
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text(bl.blockUserTitle),
                                      content: Text(bl.blockUserContent(msg.senderNickname)),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: Text(bl.cancel),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: Text(bl.block),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true && context.mounted) {
                                    final nickname = msg.senderNickname;
                                    await BlockService.instance.blockPeer(
                                        msg.senderId,
                                        nickname: msg.senderNickname);
                                    if (!context.mounted) return;
                                    ref.invalidate(blockedPeersProvider);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(AppLocalizations.of(context)!.blockedToast(nickname))),
                                    );
                                  }
                                },
                              ),
                            ],
                          );
                        },
                      ),

                // 새 메시지 점프 버튼
                if (_showNewMessageBanner)
                  Positioned(
                    bottom: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: GestureDetector(
                        onTap: _scrollToBottom,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: JSpacing.lg, vertical: JSpacing.sm),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(JRadius.pill),
                            boxShadow: [
                              BoxShadow(
                                color: theme.colorScheme.shadow.withValues(alpha: JOpacity.faint),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l.newMessageLabel,
                                style: JTextStyle.bodySmallSemibold.copyWith(
                                  color: theme.colorScheme.onPrimary,
                                ),
                              ),
                              const SizedBox(width: JSpacing.xs),
                              Icon(
                                Icons.keyboard_arrow_down,
                                color: theme.colorScheme.onPrimary,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 긴급 채널 빠른 메시지
          if (isEmergencyChannel) _buildQuickMessages(theme),

          // 입력 바
          _buildInputBar(theme),
        ],
      ),
    );
  }

  /// 긴급 채널 전용 빠른 메시지 칩 바
  Widget _buildQuickMessages(ThemeData theme) {
    final l = AppLocalizations.of(context)!;
    // Critical messages first — left-to-right scanning under panic.
    // Non-critical (안전합니다) last so it is never accidentally tapped.
    final quickMessages = [
      (icon: Icons.sos,              label: l.quickMsgHelp,     isCritical: true),
      (icon: Icons.personal_injury,  label: l.quickMsgInjured,  isCritical: true),
      (icon: Icons.lock,             label: l.quickMsgTrapped,  isCritical: true),
      (icon: Icons.medical_services, label: l.quickMsgMedical,  isCritical: true),
      (icon: Icons.location_on,      label: l.quickMsgLocation, isCritical: true),
      (icon: Icons.check_circle,     label: l.quickMsgSafe,     isCritical: false),
    ];

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: JColors.emergency.withValues(alpha: 0.25)),
          // Bottom border separates quick-message row from the input bar.
          // Without it the two zones merge visually, especially in dark mode.
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3)),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: JSpacing.md,
        vertical: JSpacing.sm,
      ),
      child: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          // 오른쪽 끝 10%에서 투명으로 페이드 — 더 많은 칩이 있음을 암시
          stops: [0.0, 0.88, 1.0],
          colors: [Colors.white, Colors.white, Colors.transparent],
        ).createShader(bounds),
        blendMode: BlendMode.dstIn,
        child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: quickMessages.map((msg) {
            final chipColor =
                msg.isCritical ? JColors.emergency : JColors.connected;
            return Padding(
              padding: const EdgeInsets.only(right: JSpacing.sm),
              child: ActionChip(
                // padded ensures a 48px tap target regardless of label size
                materialTapTargetSize: MaterialTapTargetSize.padded,
                avatar: Icon(msg.icon, size: 18, color: chipColor),
                label: Text(
                  msg.label,
                  style: JTextStyle.bodyMediumSemibold.copyWith(
                    color: chipColor,
                  ),
                ),
                backgroundColor: chipColor.withValues(alpha: 0.08),
                side: BorderSide(color: chipColor.withValues(alpha: 0.35)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(JRadius.pill),
                ),
                onPressed: () async {
                  HapticFeedback.mediumImpact();
                  final manager = ref.read(meshManagerProvider);
                  final hadPeer = manager.hasAnyConnectedPeer;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _scrollToBottom();
                  });
                  final sent = await manager.sendBroadcast(
                    msg.label,
                    channelId: widget.channelId,
                  );
                  if (!sent && mounted) _reportSendFailure(hadPeer);
                },
              ),
            );
          }).toList(),
        ),
      ),
        ),
    );
  }

  Widget _buildInputBar(ThemeData theme) {
    final mq = MediaQuery.of(context);
    // viewInsets.bottom > 0 means the keyboard is open. The Scaffold has
    // already pushed the body up via resizeToAvoidBottomInset, and the
    // keyboard area absorbs the home indicator — so no extra bottom padding.
    // When the keyboard is hidden, apply the home indicator height (viewPadding)
    // so the bar sits above it. Fall back to JSpacing.sm on devices without one
    // (iPhone SE, iPad with no home indicator).
    final bottomPad = mq.viewInsets.bottom > 0
        ? JSpacing.sm
        : mq.viewPadding.bottom > 0
            ? mq.viewPadding.bottom
            : JSpacing.sm;

    return Container(
      padding: EdgeInsets.only(
        left: JSpacing.md,
        right: JSpacing.sm,
        top: JSpacing.sm,
        bottom: bottomPad,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 위치 공유 버튼
          _LocationShareButton(
            isLoading: _locationSharing,
            onTap: _locationSharing ? null : _shareLocation,
          ),
          const SizedBox(width: JSpacing.xs),

          // 텍스트 입력 + 글자수 카운터 (50자 이내 남을 때 표시)
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                final remaining = 500 - value.text.length;
                final showCounter = remaining <= 50;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      textInputAction: TextInputAction.send,
                      maxLength: 500,
                      maxLines: 5,
                      minLines: 1,
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(context)!.messageInputHint,
                        counterText: '',
                        hintStyle: TextStyle(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.55),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                    if (showCounter)
                      Padding(
                        padding: const EdgeInsets.only(
                            right: JSpacing.md, top: 2),
                        child: Text(
                          '$remaining',
                          style: JTextStyle.micro.copyWith(
                            color: remaining <= 10
                                ? JColors.emergency
                                : theme.colorScheme.onSurface
                                    .withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: JSpacing.sm),

          // 전송 버튼 — ValueListenableBuilder drives opacity so keystroke
          // rebuilds don't re-render the full widget tree.
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final canSend = value.text.trim().isNotEmpty;
              return AnimatedOpacity(
                opacity: canSend ? 1.0 : 0.4,
                duration: JDuration.fast,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton.filled(
                    onPressed: canSend ? _sendMessage : null,
                    icon: const Icon(Icons.send, size: 22),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final manager = ref.read(meshManagerProvider);
    Future<bool> sendFuture;

    if (widget.channelId.startsWith('@')) {
      final peerId = widget.channelId.substring(1);
      // 핸드셰이크 미완료 상태에서 보내면 사용자가 이유를 알 수 없이
      // 메시지가 사라지는 UX 였던 것을 토스트로 대체한다.
      if (!manager.hasDmSession(peerId)) {
        HapticFeedback.selectionClick();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.dmSessionNotReady),
            duration: const Duration(seconds: 3),
          ),
        );
        return;
      }
      HapticFeedback.lightImpact();
      sendFuture = manager.sendDirectMessage(text, peerId);
    } else {
      HapticFeedback.lightImpact();
      sendFuture = manager.sendBroadcast(text, channelId: widget.channelId);
    }

    // 전송 전 연결 상태 스냅샷 — 실패 원인("주변에 없음" vs "실제 에러") 구분.
    final hadPeer = manager.hasAnyConnectedPeer;
    _controller.clear();
    _focusNode.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToBottom();
    });

    final sent = await sendFuture;
    if (!sent && mounted) _reportSendFailure(hadPeer);
  }

  /// 전송 실패 사유별 토스트 — 빨간 "실패" 토스트가 "주변에 사용자 없음"
  /// 상황에서도 나와 블루투스 문제인 것처럼 오해를 주던 UX 를 바로잡는다.
  void _reportSendFailure(bool hadPeer) {
    if (!mounted) return;
    final colorScheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final String text;
    final Color bg;
    final Color fg;
    if (!hadPeer) {
      text = l.sosNoPeers;
      bg = colorScheme.secondaryContainer;
      fg = colorScheme.onSecondaryContainer;
    } else {
      text = l.sendFailed;
      bg = colorScheme.error;
      fg = Colors.white;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: TextStyle(color: fg)),
        backgroundColor: bg,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// GPS 위치 조회 후 채팅으로 공유
  Future<void> _shareLocation() async {
    setState(() => _locationSharing = true);
    try {
      final position =
          await LocationService.instance.getCurrentPosition();

      if (!mounted) return;

      if (position == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.locationUnavailable)),
        );
        return;
      }

      final text = LocationService.instance.locationShareMessage(
        position.latitude,
        position.longitude,
      );

      final manager = ref.read(meshManagerProvider);
      final hadPeer = manager.hasAnyConnectedPeer;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom();
      });

      final sent = await manager.sendBroadcast(
        text,
        channelId: widget.channelId,
      );
      if (!sent && mounted) _reportSendFailure(hadPeer);
    } finally {
      if (mounted) setState(() => _locationSharing = false);
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    setState(() => _showNewMessageBanner = false);
    // 다음 프레임에서 레이아웃 완료 후 스크롤 (maxScrollExtent 갱신 대기)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }
}

// ---------------------------------------------------------------------------
// 위치 공유 아이콘 버튼 (로딩 상태 포함)
// ---------------------------------------------------------------------------

class _LocationShareButton extends StatelessWidget {
  const _LocationShareButton({
    required this.isLoading,
    required this.onTap,
  });

  final bool isLoading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;

    final l = AppLocalizations.of(context)!;
    return Semantics(
      label: l.shareLocationLabel,
      button: true,
      child: Tooltip(
        message: l.shareLocationLabel,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(JRadius.pill),
          child: Padding(
            padding: const EdgeInsets.all(JSpacing.md),
          child: AnimatedSwitcher(
            duration: JDuration.fast,
            child: isLoading
                ? SizedBox(
                    key: const ValueKey('loading'),
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  )
                : Icon(
                    key: const ValueKey('icon'),
                    Icons.location_on,
                    size: 22,
                    color: onTap != null
                        ? color
                        : color.withValues(alpha: 0.4),
                  ),
          ),
        ),
      ),
      ),
    );
  }
}

// -- 헬퍼 --

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class _DateSeparator extends StatelessWidget {
  final DateTime date;
  const _DateSeparator({required this.date});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;

    final label = diff == 0
        ? l.dateSeparatorToday
        : diff == 1
            ? l.dateSeparatorYesterday
            : l.dateSeparatorMonthDay(date.month, date.day);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JSpacing.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: JSpacing.md,
            vertical: JSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(JRadius.md),
          ),
          child: Text(
            label,
            style: JTextStyle.caption.copyWith(
              color: colors.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ),
      ),
    );
  }
}
