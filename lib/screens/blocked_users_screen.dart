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
                  confirmDismiss: (_) async {
                    return await showDialog<bool>(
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
                  },
                  onDismissed: (_) async {
                    await BlockService.instance.unblockPeer(peerId);
                    ref.invalidate(blockedPeersProvider);
                  },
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
                      final confirm = await showDialog<bool>(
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
                      if (confirm == true) {
                        await BlockService.instance.unblockPeer(peerId);
                        ref.invalidate(blockedPeersProvider);
                      }
                    },
                    leading: CircleAvatar(
                      backgroundColor: JColors.avatarColor(peerId),
                      child: Text(
                        nickname.isNotEmpty ? nickname[0] : '?',
                        style: TextStyle(
                          color: cs.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      nickname,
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
                        Text(
                          l.swipeToUnblockHint,
                          style: JTextStyle.caption.copyWith(
                            color: cs.onSurface
                                .withValues(alpha: JOpacity.hint),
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
}
