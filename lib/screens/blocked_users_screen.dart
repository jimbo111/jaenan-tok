import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/safety/block_service.dart';
import '../l10n/app_localizations.dart';
import '../providers/safety_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';

/// 차단 사용자 관리 화면
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(blockedPeersProvider);
    final blocked = BlockService.instance.blockedPeersWithNames;
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.blockedUsersTitle),
      ),
      body: blocked.isEmpty
          ? EmptyState(
              icon: Icons.block,
              title: l.noBlockedUsersTitle,
              subtitle: l.noBlockedUsersSubtitle,
            )
          : ListView.builder(
              itemCount: blocked.length,
              itemBuilder: (context, index) {
                final peerId = blocked.keys.elementAt(index);
                final nickname = blocked[peerId] ?? peerId;
                return Dismissible(
                  key: ValueKey(peerId),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (_) => _confirmUnblock(context, nickname),
                  onDismissed: (_) => _unblock(ref, peerId),
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: JSpacing.xl),
                    color: cs.errorContainer,
                    child: Icon(
                      Icons.lock_open_outlined,
                      color: cs.onErrorContainer,
                    ),
                  ),
                  child: ListTile(
                    onTap: () async {
                      // 탭도 해제 경로로 제공 — 스크린리더/제스처 불가 사용자 대비.
                      if (await _confirmUnblock(context, nickname) == true) {
                        await _unblock(ref, peerId);
                      }
                    },
                    leading: CircleAvatar(
                      backgroundColor: JColors.avatarColor(peerId),
                      child: Text(
                        // First grapheme: [0] splits emoji surrogate pairs
                        // and throws while laying out the text.
                        nickname.isNotEmpty ? nickname.characters.first : '?',
                        style: TextStyle(
                          color: cs.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      nickname,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JTextStyle.bodyLargeSemibold,
                    ),
                    subtitle: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'ID: ${peerId.substring(0, peerId.length.clamp(0, 8))}',
                            style: JTextStyle.caption.copyWith(
                              color: cs.onSurface
                                  .withValues(alpha: JOpacity.hint),
                            ),
                          ),
                        ),
                        const SizedBox(width: JSpacing.sm),
                        // Flexible so the hint shrinks instead of overflowing
                        // the row with large text or long translations.
                        Flexible(
                          child: Text(
                            l.swipeToUnblockHint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: JTextStyle.caption.copyWith(
                              color: cs.onSurface
                                  .withValues(alpha: JOpacity.hint),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<bool?> _confirmUnblock(BuildContext context, String nickname) {
    final l = AppLocalizations.of(context)!;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.unblockTitle),
        content: Text(l.unblockContent(nickname)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.unblock),
          ),
        ],
      ),
    );
  }

  Future<void> _unblock(WidgetRef ref, String peerId) async {
    try {
      await BlockService.instance.unblockPeer(peerId);
    } finally {
      // unblockPeer drops the peer from memory before persisting, so the
      // list must refresh even if the write fails; otherwise the dismissed
      // row stays in the tree.
      ref.invalidate(blockedPeersProvider);
    }
  }
}
