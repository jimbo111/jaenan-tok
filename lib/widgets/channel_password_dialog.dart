import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// 비밀번호 입력 다이얼로그 — pops the entered password, or null on cancel.
///
/// With [announcedProtected] the dialog is the confirmation for a channel
/// that peers announce as password-protected: it explains what joining
/// without the password means and adds a "join anyway" action, which pops an
/// empty string. That flag comes from unauthenticated announces, so it can
/// only warn; it must not be able to keep anyone out of an open channel.
///
/// Owns its controller: disposing it right after `showDialog` returns hit
/// the TextField while the dialog was still animating out.
class ChannelPasswordDialog extends StatefulWidget {
  final bool announcedProtected;

  const ChannelPasswordDialog({super.key, this.announcedProtected = false});

  @override
  State<ChannelPasswordDialog> createState() => _ChannelPasswordDialogState();
}

class _ChannelPasswordDialogState extends State<ChannelPasswordDialog> {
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
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.announcedProtected) ...[
            Text(l.channelProtectedWarning, style: JTextStyle.bodyMedium),
            const SizedBox(height: JSpacing.md),
          ],
          TextField(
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
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        if (widget.announcedProtected)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: Text(l.joinAnyway),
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
