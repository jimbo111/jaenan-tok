import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../models/peer.dart';
import '../theme/app_theme.dart';

/// 피어 목록 타일 위젯
class PeerTile extends StatelessWidget {
  final MeshPeer peer;
  final VoidCallback? onTap;

  const PeerTile({
    super.key,
    required this.peer,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final connectedStr = peer.isConnected ? l.peerConnected : l.peerDisconnected;

    return Semantics(
      label: peer.signalStrength != null
          ? l.peerSemanticWithSignal(peer.nickname, connectedStr, peer.signalStrength!.label)
          : l.peerSemantic(peer.nickname, connectedStr),
      child: ListTile(
        onTap: onTap,
        leading: Stack(
          children: [
            CircleAvatar(
              backgroundColor: JColors.avatarColor(peer.id),
              child: Text(
                peer.nickname.isNotEmpty ? peer.nickname[0] : '?',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: peer.isConnected
                      ? JColors.connected
                      : JColors.disconnected,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
        title: Text(
          peer.nickname,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: JTextStyle.bodyLargeSemibold,
        ),
        subtitle: Text(
          _subtitle(peer, l),
          style: JTextStyle.caption.copyWith(
            color: colors.onSurface.withValues(alpha: 0.6),
          ),
        ),
        trailing: peer.signalStrength != null
            ? _SignalIcon(strength: peer.signalStrength!)
            : null,
      ),
    );
  }

  String _subtitle(MeshPeer peer, AppLocalizations l) {
    final parts = <String>[];
    if (peer.isConnected) {
      parts.add(l.peerConnected);
    } else {
      parts.add(l.peerDisconnected);
    }
    if (peer.estimatedDistance != null) {
      final dist = peer.estimatedDistance!;
      if (dist < 1) {
        parts.add('${(dist * 100).round()}cm');
      } else {
        parts.add('${dist.toStringAsFixed(1)}m');
      }
    }
    return parts.join(' · ');
  }
}

class _SignalIcon extends StatelessWidget {
  final SignalStrength strength;
  const _SignalIcon({required this.strength});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;

    final (icon, color, label) = switch (strength) {
      SignalStrength.excellent => (
          Icons.signal_cellular_alt,
          JColors.connected,
          l.signalVeryStrong,
        ),
      SignalStrength.good => (
          Icons.signal_cellular_alt_2_bar,
          JColors.connected,
          l.signalStrong,
        ),
      SignalStrength.fair => (
          Icons.signal_cellular_alt_2_bar,
          JColors.warning,
          l.signalMedium,
        ),
      SignalStrength.weak => (
          Icons.signal_cellular_alt_1_bar,
          JColors.emergency,
          l.signalWeak,
        ),
      SignalStrength.veryWeak => (
          Icons.signal_cellular_connected_no_internet_0_bar,
          JColors.emergency,
          l.signalVeryWeak,
        ),
    };

    return Semantics(
      label: label,
      child: Icon(icon, size: JIconSize.md, color: color),
    );
  }
}
