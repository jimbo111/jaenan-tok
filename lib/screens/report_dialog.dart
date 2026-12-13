import 'package:flutter/material.dart';

import '../core/safety/report_service.dart';
import '../l10n/app_localizations.dart';
import '../models/message.dart';
import '../theme/app_theme.dart';
import '../widgets/jaenan_bottom_sheet.dart';

/// 메시지 신고 다이얼로그
///
/// 메시지를 신고할 때 유형을 선택하는 바텀시트입니다.
class ReportDialog {
  /// 신고 바텀시트 표시
  static Future<bool> show(BuildContext context, MeshMessage message) async {
    final result = await showJaenanBottomSheet<ReportType>(
      context: context,
      builder: (ctx) => _ReportBottomSheet(message: message),
    );

    if (result == null) return false;

    try {
      await ReportService.instance.report(
        messageId: message.id,
        senderId: message.senderId,
        senderNickname: message.senderNickname,
        content: message.content,
        type: result,
      );
    } catch (_) {
      // The queue could not be written to storage. Say so here; callers
      // only announce success.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context)!.reportFailed)));
      }
      return false;
    }

    return true;
  }
}

class _ReportBottomSheet extends StatelessWidget {
  final MeshMessage message;

  const _ReportBottomSheet({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final types = ReportType.values;
    final l = AppLocalizations.of(context)!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: JSpacing.xl),
          child: Text(
            l.reportDialogTitle,
            style: JTextStyle.titleLarge.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: JSpacing.xs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: JSpacing.xl),
          child: Text(
            l.reportDialogSubtitle(message.senderNickname),
            style: JTextStyle.bodyMedium.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: JOpacity.secondary),
            ),
          ),
        ),
        const SizedBox(height: JSpacing.sm),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: JSpacing.xl),
          child: Text(
            l.reportReasonHint,
            style: JTextStyle.bodySmallSemibold.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: JOpacity.elevated),
            ),
          ),
        ),
        const SizedBox(height: JSpacing.xs),
        // 신고 유형 목록 — 항목 사이 구분선 추가
        for (int i = 0; i < types.length; i++) ...[
          ListTile(
            leading: Icon(
              _iconForType(types[i]),
              size: JIconSize.md,
              color: _colorForType(types[i], theme.colorScheme),
            ),
            title: Text(
              _localizedLabel(types[i], l),
              style: JTextStyle.bodyMedium,
            ),
            onTap: () => Navigator.pop(context, types[i]),
          ),
          if (i < types.length - 1) const Divider(height: 1),
        ],
        const SizedBox(height: JSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: JSpacing.xl),
          child: SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.cancel),
            ),
          ),
        ),
      ],
    );
  }

  IconData _iconForType(ReportType type) {
    return switch (type) {
      ReportType.profanity => Icons.speaker_notes_off,
      ReportType.spam => Icons.mark_email_unread,
      ReportType.threat => Icons.warning_amber,
      ReportType.illegalContent => Icons.gavel,
      ReportType.other => Icons.more_horiz,
    };
  }

  Color _colorForType(ReportType type, ColorScheme colors) {
    return switch (type) {
      ReportType.profanity => colors.secondary,
      ReportType.spam => JColors.caution,
      ReportType.threat => JColors.warning,
      ReportType.illegalContent => colors.error,
      ReportType.other => colors.onSurface.withValues(alpha: JOpacity.muted),
    };
  }

  String _localizedLabel(ReportType type, AppLocalizations l) => switch (type) {
        ReportType.profanity => l.reportTypeProfanity,
        ReportType.spam => l.reportTypeSpam,
        ReportType.threat => l.reportTypeThreat,
        ReportType.illegalContent => l.reportTypeIllegal,
        ReportType.other => l.reportTypeOther,
      };
}
