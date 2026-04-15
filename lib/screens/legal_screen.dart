import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../l10n/app_localizations.dart';
import '../l10n/legal_content.dart';
import '../theme/app_theme.dart';

/// 법률 문서 표시 화면 — type: 'privacy' | 'terms' | 'guidelines'
class LegalScreen extends StatelessWidget {
  final String type;

  const LegalScreen({super.key, required this.type});

  String _getTitle(AppLocalizations l) => switch (type) {
    'privacy' => l.privacyPolicyTitle,
    'terms' => l.termsTitle,
    'guidelines' => l.guidelinesTitle,
    _ => l.legalFallbackTitle,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(_getTitle(l)),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          JSpacing.xl,
          JSpacing.lg,
          JSpacing.xl,
          JSpacing.huge,
        ),
        child: MarkdownBody(
          data: getLegalContent(type, l.localeName),
          styleSheet: MarkdownStyleSheet(
            p: JTextStyle.bodyMediumLoose.copyWith(
              color: cs.onSurface.withValues(alpha: JOpacity.high),
            ),
            h1: JTextStyle.titleLarge.copyWith(
              color: cs.onSurface,
            ),
            h2: JTextStyle.titleMedium.copyWith(
              color: cs.primary,
            ),
            h3: JTextStyle.bodyLargeSemibold.copyWith(
              color: cs.onSurface,
            ),
            strong: JTextStyle.bodyMediumSemibold.copyWith(
              color: cs.onSurface,
            ),
            listBullet: JTextStyle.bodyMediumLoose.copyWith(
              color: cs.onSurface.withValues(alpha: JOpacity.high),
            ),
            blockSpacing: JSpacing.md,
            h1Padding: const EdgeInsets.only(top: JSpacing.lg, bottom: JSpacing.sm),
            h2Padding: const EdgeInsets.only(top: JSpacing.lg, bottom: JSpacing.xs),
            h3Padding: const EdgeInsets.only(top: JSpacing.md, bottom: JSpacing.xs),
          ),
        ),
      ),
    );
  }
}
