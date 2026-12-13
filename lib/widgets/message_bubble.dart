import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import '../core/location/geo_text.dart';
import '../features/emergency/external_launcher.dart';
import '../l10n/app_localizations.dart';
import '../models/message.dart';
import '../theme/app_theme.dart';
import 'jaenan_bottom_sheet.dart';
import 'message_text.dart';

/// 메시지 말풍선 위젯
class MessageBubble extends StatelessWidget {
  final MeshMessage message;
  final bool isMe;
  final void Function(MeshMessage)? onReport;
  final void Function(MeshMessage)? onBlock;

  /// 같은 발신자의 연속 메시지 그룹에서 첫 번째 메시지가 아닌 경우 [false].
  /// [false]이면 아바타와 발신자 이름을 숨기고 상단 패딩을 줄입니다.
  final bool showSender;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onReport,
    this.onBlock,
    this.showSender = true,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (message.messageType == ContentType.system) {
      return _SystemMessageRow(content: messageDisplayText(message, l));
    }

    final colors = Theme.of(context).colorScheme;
    final contentColor = isMe ? colors.onPrimary : colors.onSurface;
    // SOS and location messages carry coordinates as plain text.
    final point = parseGeoPoint(message.content);
    // Shown in the UI language; copy and the map use the content as sent.
    final displayText = messageDisplayText(message, l);

    // The menu is otherwise reachable only by a long press, which a screen
    // reader user has no way to discover. The custom action lists it in the
    // VoiceOver rotor and the TalkBack actions menu.
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l.messageOptionsAction): () =>
            _showMessageMenu(context),
      },
      child: GestureDetector(
        onLongPress: () {
          HapticFeedback.mediumImpact();
          _showMessageMenu(context);
        },
        child: Padding(
          padding: EdgeInsets.only(
            left: JSpacing.md,
            right: JSpacing.md,
            top: showSender ? JSpacing.xs : JSpacing.xxs,
            bottom: JSpacing.xs,
          ),
          child: Row(
            mainAxisAlignment:
                isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMe) ...[
                if (showSender)
                  Semantics(
                    label: l.profileSemanticLabel(message.senderNickname),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: JColors.avatarColor(message.senderId),
                      child: Text(
                        // First grapheme: [0] splits emoji surrogate pairs and
                        // throws while laying out the text.
                        message.senderNickname.isNotEmpty
                            ? message.senderNickname.characters.first
                            : '?',
                        style: JTextStyle.bodyMedium.copyWith(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                else
                  // 아바타 자리를 유지해 말풍선 정렬이 흔들리지 않도록 합니다.
                  const SizedBox(width: 32),
                const SizedBox(width: JSpacing.sm),
              ],
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // sizeOf: rebuild on size changes only, not on every
                    // keyboard-inset frame for every visible bubble.
                    maxWidth: MediaQuery.sizeOf(context).width * 0.75,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    if (!isMe && showSender)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: JSpacing.xs,
                          bottom: JSpacing.xxs,
                        ),
                        child: Text(
                          message.senderNickname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: JTextStyle.caption.copyWith(
                            color: colors.onSurface.withValues(alpha: 0.75),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: JSpacing.lg,
                        vertical: JSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: isMe
                            ? colors.primary
                            : colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(JRadius.bubble),
                          topRight: const Radius.circular(JRadius.bubble),
                          bottomLeft: Radius.circular(
                              isMe ? JRadius.bubble : JRadius.bubbleTail),
                          bottomRight: Radius.circular(
                              isMe ? JRadius.bubbleTail : JRadius.bubble),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (point == null)
                            Text(
                              displayText,
                              style: JTextStyle.bodyLarge.copyWith(
                                color: contentColor,
                              ),
                            )
                          else
                            // One start-aligned block, so the map action
                            // sits under the start of the coordinates.
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayText,
                                  style: JTextStyle.bodyLarge.copyWith(
                                    color: contentColor,
                                  ),
                                ),
                                _OpenInMapsButton(
                                  point: point,
                                  color: contentColor,
                                ),
                              ],
                            ),
                          const SizedBox(height: JSpacing.xxs),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatTime(message.timestamp),
                                style: JTextStyle.micro.copyWith(
                                  color: isMe
                                      ? colors.onPrimary.withValues(alpha: 0.8)
                                      : colors.onSurface.withValues(alpha: 0.55),
                                ),
                              ),
                              if (isMe) ...[
                                const SizedBox(width: JSpacing.xs),
                                _DeliveryIcon(
                                  status: message.deliveryStatus,
                                  onPrimary: true,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ),
              ),
              if (isMe) const SizedBox(width: JSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }

  void _showMessageMenu(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;

    showJaenanBottomSheet(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.copy),
            title: Text(l.copyOption),
            onTap: () {
              Navigator.pop(ctx);
              Clipboard.setData(ClipboardData(text: message.content));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l.copiedToast)),
              );
            },
          ),
          if (onReport != null && !isMe)
            ListTile(
              leading: Icon(Icons.flag_outlined, color: colors.error),
              title: Text(l.reportOption, style: TextStyle(color: colors.error)),
              onTap: () {
                Navigator.pop(ctx);
                onReport!(message);
              },
            ),
          if (onBlock != null && !isMe)
            ListTile(
              leading: Icon(Icons.block, color: colors.error),
              title: Text(l.blockOption, style: TextStyle(color: colors.error)),
              onTap: () {
                Navigator.pop(ctx);
                onBlock!(message);
              },
            ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

/// "Open in Maps" action under a message that contains coordinates.
class _OpenInMapsButton extends StatelessWidget {
  const _OpenInMapsButton({required this.point, required this.color});

  final GeoPoint point;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // Outlined in the bubble's own text color: reads as a button on both
    // the sent and the received bubble.
    return OutlinedButton.icon(
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        if (await openInMaps(point)) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l.mapsOpenFailed)));
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: JOpacity.medium)),
        // 36dp visual height inside the default 48dp tap target.
        minimumSize: const Size(48, 36),
        padding: const EdgeInsets.symmetric(horizontal: JSpacing.md),
        textStyle: JTextStyle.bodyMediumSemibold,
      ),
      icon: const Icon(Icons.map_outlined, size: JIconSize.md),
      label: Text(l.openInMaps),
    );
  }
}

/// 전달 상태 아이콘 (Semantics 포함)
class _DeliveryIcon extends StatelessWidget {
  final DeliveryStatus status;
  final bool onPrimary;

  const _DeliveryIcon({required this.status, required this.onPrimary});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final color = onPrimary
        ? colors.onPrimary.withValues(alpha: 0.8)
        : colors.onSurface.withValues(alpha: 0.55);

    final (icon, iconColor, label) = switch (status) {
      DeliveryStatus.sending => (Icons.access_time, color, l.deliverySending),
      DeliveryStatus.sent => (Icons.check, color, l.deliverySent),
      DeliveryStatus.delivered => (Icons.done_all, color, l.deliveryDelivered),
      DeliveryStatus.read => (Icons.done_all, onPrimary ? colors.onPrimary : colors.primary, l.deliveryRead),
      DeliveryStatus.failed => (Icons.error_outline, colors.error, l.deliveryFailed),
      DeliveryStatus.partiallyDelivered => (Icons.done, color, l.deliveryPartial),
    };

    return Semantics(
      label: label,
      child: AnimatedSwitcher(
        duration: JDuration.fast,
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation,
          child: child,
        ),
        child: Icon(icon, key: ValueKey(status), size: 14, color: iconColor),
      ),
    );
  }
}

/// 시스템 메시지 (피어 접속/퇴장)
class _SystemMessageRow extends StatelessWidget {
  final String content;
  const _SystemMessageRow({required this.content});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: JSpacing.xxl,
        vertical: JSpacing.xsm,
      ),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: JSpacing.lg,
            vertical: JSpacing.xsm,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(JRadius.pill),
          ),
          child: Text(
            content,
            textAlign: TextAlign.center,
            style: JTextStyle.caption.copyWith(
              color: colors.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
    );
  }
}
