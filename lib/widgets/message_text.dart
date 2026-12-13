import '../l10n/app_localizations.dart';
import '../models/message.dart';

/// Text to show for [message] in the UI language.
///
/// Join and leave system messages store only the peer's nickname and are
/// worded here. SOS and location-share messages travel as fixed Korean text;
/// their known prefix is shown in the UI language. Anything else, including
/// system rows stored before this existed (sender ID 'system', content
/// already a Korean sentence), is shown as stored.
///
/// Display only: the message, what is stored, copied or checked for the
/// `[SOS]` tag is always [MeshMessage.content].
String messageDisplayText(MeshMessage message, AppLocalizations l) =>
    switch (message.senderId) {
      MeshMessage.systemJoinId => l.peerJoined(message.content),
      MeshMessage.systemLeaveId => l.peerLeft(message.content),
      _ => _localizeWireText(message.content, l),
    };

/// Replaces a leading wire prefix (see LocationService) with its label and
/// keeps the rest, coordinates included, verbatim.
String _localizeWireText(String content, AppLocalizations l) {
  // Longest first: the no-location texts start with the plain SOS prefix.
  final prefixes = [
    ('[SOS] 구조 요청 (위치 확인 불가)', l.sosDisplayNoLocation),
    ('[SOS] 구조 요청', l.sosDisplayLabel),
    ('📍 내 위치', l.locationDisplayLabel),
    // v1.0.1 wording.
    ('[SOS] 구조 요청! 도움이 필요합니다! (위치 확인 불가)', l.sosDisplayNoLocation),
    ('[SOS] 구조 요청! 도움이 필요합니다!', l.sosDisplayLabel),
  ];
  for (final (wire, label) in prefixes) {
    if (!content.startsWith(wire)) continue;
    final rest = content.substring(wire.length);
    // A whole prefix only: "[SOS] 구조 요청합니다" is someone's own sentence.
    if (rest.isEmpty || rest.startsWith(' ') || rest.startsWith('\n')) {
      return '$label$rest';
    }
  }
  return content;
}
