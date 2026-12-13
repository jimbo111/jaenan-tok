import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import '../l10n/app_localizations.dart';
import '../core/safety/dm_consent_service.dart';
import '../models/peer.dart';
import '../providers/mesh_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/jaenan_bottom_sheet.dart';
import '../widgets/peer_tile.dart';
import 'chat_screen.dart';

/// 주변 사용자(피어) 화면
class PeersScreen extends ConsumerWidget {
  const PeersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final peersAsync = ref.watch(connectedPeersProvider);

    // 초기 로딩(이전 데이터 없음)에만 shimmer 표시.
    // pull-to-refresh 시에는 기존 피어 목록을 유지하여 shimmer 깜빡임 방지.
    if (peersAsync.isLoading && !peersAsync.hasValue) {
      return const _ShimmerPeerList();
    }

    final l = AppLocalizations.of(context)!;

    if (peersAsync.hasError && !peersAsync.hasValue) {
      return EmptyState(
        icon: Icons.bluetooth_disabled,
        title: l.connectionErrorTitle,
        subtitle: l.connectionErrorSubtitle,
        action: FilledButton.icon(
          onPressed: () => ref.invalidate(connectedPeersProvider),
          icon: const Icon(Icons.refresh),
          label: Text(l.retry),
        ),
      );
    }

    final peers = peersAsync.valueOrNull ?? <MeshPeer>[];

    if (peers.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline,
        title: l.noPeersTitle,
        subtitle: l.noPeersSubtitle,
        action: const _ScanningIndicator(),
      );
    }

    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        _PeerCountChip(peerCount: peers.length),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(connectedPeersProvider);
              await Future<void>.delayed(const Duration(milliseconds: 300));
            },
            color: colorScheme.primary,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              // Clears the SOS FAB so the last peer's signal icon stays
              // visible and tappable.
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: peers.length,
              itemBuilder: (context, index) {
                final peer = peers[index];
                return PeerTile(
                  key: ValueKey(peer.id),
                  peer: peer,
                  onTap: () => _showPeerInfo(context, peer, ref),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  void _showPeerInfo(
      BuildContext context, MeshPeer peer, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    showJaenanBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: JSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              peer.nickname,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: JTextStyle.displayMedium,
            ),
            const SizedBox(height: JSpacing.md),
            _infoRow(ctx, l.peerStatusLabel, peer.isConnected ? l.peerConnected : l.peerDisconnected),
            if (peer.signalStrength != null)
              _infoRow(ctx, l.signalStrengthLabel,
                  _signalLabel(l, peer.signalStrength!)),
            if (peer.estimatedDistance != null)
              _infoRow(ctx,
                  l.estimatedDistanceLabel, '${peer.estimatedDistance!.toStringAsFixed(1)}m'),
            _infoRow(ctx, l.idLabel, peer.id.substring(0, peer.id.length.clamp(0, 8))),
            const SizedBox(height: JSpacing.xl),
            _DmButton(peer: peer),
            const SizedBox(height: JSpacing.sm),
          ],
        ),
      ),
    );
  }

  /// Localized signal label. `SignalStrength.label` is Korean-only model
  /// text and must not reach the UI in other locales.
  String _signalLabel(AppLocalizations l, SignalStrength strength) {
    return switch (strength) {
      SignalStrength.excellent => l.signalVeryStrong,
      SignalStrength.good => l.signalStrong,
      SignalStrength.fair => l.signalMedium,
      SignalStrength.weak => l.signalWeak,
      SignalStrength.veryWeak => l.signalVeryWeak,
    };
  }

  Widget _infoRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // minWidth keeps the label column aligned; Flexible lets a long
          // translated label wrap instead of overflowing at large font sizes.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 80),
              child: Text(
                label,
                style: JTextStyle.bodyMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: JOpacity.secondary),
                ),
              ),
            ),
          ),
          // Labels wider than the minimum used to touch the value.
          const SizedBox(width: JSpacing.md),
          Expanded(
            child: Text(
              value,
              style: JTextStyle.bodyMediumSemibold,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// DM button — handles double-tap debounce via in-flight flag
// ---------------------------------------------------------------------------

class _DmButton extends StatefulWidget {
  final MeshPeer peer;
  const _DmButton({required this.peer});

  @override
  State<_DmButton> createState() => _DmButtonState();
}

class _DmButtonState extends State<_DmButton> {
  bool _inFlight = false;

  Future<void> _open() async {
    if (_inFlight) return;
    setState(() => _inFlight = true);
    try {
      await DmConsentService.instance.registerPeer(
          widget.peer.id, widget.peer.nickname);
      await DmConsentService.instance.accept(widget.peer.id);
      if (!mounted) return;
      // Resolve the navigator once: after pop() this sheet's context is
      // on its way out and must not be used for another lookup.
      final navigator = Navigator.of(context);
      navigator.pop();
      navigator.push(ChatScreen.route('@${widget.peer.id}'));
    } catch (_) {
      // SharedPreferences I/O 실패 등으로 consent 저장이 실패한 경우.
      // 사용자에게 피드백을 주고 시트는 그대로 두어 재시도 가능하게 한다.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.dmStartFailed)),
      );
    } finally {
      if (mounted) setState(() => _inFlight = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        icon: _inFlight
            ? const SizedBox(
                width: JIconSize.md,
                height: JIconSize.md,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.chat_bubble_outline, size: JIconSize.md),
        label: Text(AppLocalizations.of(context)!.sendDmButton),
        onPressed: _inFlight ? null : _open,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Floating peer count chip
// ---------------------------------------------------------------------------

class _PeerCountChip extends StatefulWidget {
  final int peerCount;
  const _PeerCountChip({required this.peerCount});

  @override
  State<_PeerCountChip> createState() => _PeerCountChipState();
}

class _PeerCountChipState extends State<_PeerCountChip> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedOpacity(
      opacity: _visible ? 1.0 : 0.0,
      duration: JDuration.normal,
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : const Offset(0, -0.5),
        duration: JDuration.normal,
        curve: Curves.easeOut,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: JSpacing.lg,
            vertical: JSpacing.sm,
          ),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: JSpacing.lg,
                vertical: JSpacing.xsm,
              ),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(JRadius.pill),
                boxShadow: [
                  BoxShadow(
                    color: colorScheme.shadow.withValues(alpha: JOpacity.faint),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bluetooth_searching,
                    size: JIconSize.xs,
                    color: colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: JSpacing.xs),
                  Text(
                    AppLocalizations.of(context)!.peerCountChip(widget.peerCount),
                    style: JTextStyle.bodyMediumSemibold.copyWith(
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shimmer loading skeleton
// ---------------------------------------------------------------------------

class _ShimmerPeerList extends StatelessWidget {
  const _ShimmerPeerList();

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    final highlightColor = Theme.of(context).colorScheme.surface;

    return Shimmer.fromColors(
      baseColor: baseColor,
      highlightColor: highlightColor,
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 5,
        itemBuilder: (context, index) => const _ShimmerPeerTile(),
      ),
    );
  }
}

class _ShimmerPeerTile extends StatelessWidget {
  const _ShimmerPeerTile();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: JSpacing.lg,
        vertical: JSpacing.sm,
      ),
      child: Row(
        children: [
          // Avatar circle placeholder
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: JSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name line
                Container(
                  height: 14,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(JRadius.xs),
                  ),
                ),
                const SizedBox(height: JSpacing.xs),
                // Status line (shorter)
                Container(
                  height: 12,
                  width: 120,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(JRadius.xs),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scanning indicator (empty state action)
// ---------------------------------------------------------------------------

class _ScanningIndicator extends StatelessWidget {
  const _ScanningIndicator();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 40,
          height: 40,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: JSpacing.md),
        Text(
          AppLocalizations.of(context)!.bleSearchingSubtitle,
          style: JTextStyle.caption.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: JOpacity.hint),
          ),
        ),
      ],
    );
  }
}
