import '../l10n/app_localizations.dart';
import '../models/message.dart';

/// Text to show for [message] in the UI language.
///
/// Join and leave system messages store only the peer's nickname and are
/// worded here. Anything else, including system rows stored before this
/// existed (sender ID 'system', content already a Korean sentence), is shown
/// as stored.
String messageDisplayText(MeshMessage message, AppLocalizations l) =>
    switch (message.senderId) {
      MeshMessage.systemJoinId => l.peerJoined(message.content),
      MeshMessage.systemLeaveId => l.peerLeft(message.content),
      _ => message.content,
    };
