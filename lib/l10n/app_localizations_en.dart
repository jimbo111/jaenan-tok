// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get close => 'Close';

  @override
  String get retry => 'Try Again';

  @override
  String get join => 'Join';

  @override
  String get leave => 'Leave';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String get create => 'Create';

  @override
  String get block => 'Block';

  @override
  String get unblock => 'Unblock';

  @override
  String get copy => 'Copy';

  @override
  String get report => 'Report';

  @override
  String get view => 'View';

  @override
  String get prev => 'Back';

  @override
  String get next => 'Next';

  @override
  String get start => 'Get Started';

  @override
  String get continue_ => 'Continue';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get appTitle => '재난톡';

  @override
  String get appTagline => 'Connect via Bluetooth without internet';

  @override
  String get initFailed => 'Initialization Failed';

  @override
  String get loadSettingsError => 'Could not load settings';

  @override
  String sosToastTitle(String senderNickname) {
    return '$senderNickname sent a rescue request';
  }

  @override
  String get sosToastSubtitle => 'Tap to go to emergency channel';

  @override
  String get settingsTooltip => 'Settings';

  @override
  String get chatTab => 'Channels';

  @override
  String get peersTab => 'Nearby';

  @override
  String get createChannelTooltip => 'Create Channel';

  @override
  String get createChannelTitle => 'Create Channel';

  @override
  String get channelNameHint => 'Enter channel name';

  @override
  String get channelPasswordHint => 'Password (optional)';

  @override
  String get invalidChannelName => 'Invalid channel name';

  @override
  String get channelProtectedWarning =>
      'Someone nearby announced this channel as password-protected. Joining without a password means your messages are not encrypted. Enter the password, or join anyway.';

  @override
  String get joinAnyway => 'Join anyway';

  @override
  String get channelProtectedHint =>
      'Others announce this channel as password-protected.';

  @override
  String get enterPasswordAction => 'Enter password';

  @override
  String get channelJoinFailed =>
      'Could not join the channel — please try again';

  @override
  String get sosDrawerTitle => 'SOS Rescue Request';

  @override
  String get sosDrawerDescription =>
      'Sends a rescue request and your current GPS location to the emergency channel. Broadcasts instantly to nearby users.';

  @override
  String get sosSendButton => 'Send SOS';

  @override
  String get sosSentWithLocation =>
      'SOS rescue request and location sent to nearby devices';

  @override
  String get sosSentNoLocation =>
      'SOS rescue request sent (location unavailable)';

  @override
  String get sosNoPeers =>
      'No nearby users — try again when a device is detected';

  @override
  String get sosSendFailed => 'SOS send failed — please try again later';

  @override
  String get joinedChannelsHeader => 'Joined Channels';

  @override
  String get discoveredChannelsHeader => 'Discovered Nearby';

  @override
  String get dmHeader => 'DMs';

  @override
  String get lobbyChannelName => 'Lobby (Public)';

  @override
  String get emergencyChannelName => 'Emergency';

  @override
  String get discoveredChannelSubtitle =>
      'Channel created by a nearby user — tap to join';

  @override
  String get lobbyChannelSubtitle => 'Public channel open to all users';

  @override
  String get emergencyChannelSubtitle => 'Disaster emergency message channel';

  @override
  String get privateChannelSubtitle => 'Private channel';

  @override
  String get leaveChannelTitle => 'Leave Channel';

  @override
  String get leaveChannelContent =>
      'Are you sure you want to leave this channel?';

  @override
  String get channelPasswordTitle => 'Channel Password';

  @override
  String get enterPasswordHint => 'Enter password';

  @override
  String get dmPendingSubtitle => 'DM request · tap to accept or decline';

  @override
  String get dmDeclinedSubtitle => 'Declined · tap to review';

  @override
  String get dmAcceptedSubtitle => 'Direct message';

  @override
  String get dmConsentQuestion => 'Accept messages from this user?';

  @override
  String dmConsentId(String shortId) {
    return 'ID: $shortId';
  }

  @override
  String get dmAcceptFailed => 'Failed to accept DM · please try again';

  @override
  String get emergencyBanner =>
      'This channel is for disaster emergency messages only';

  @override
  String get soloModeBanner => 'Searching for nearby users...';

  @override
  String get emptyMessagesTitle => 'No messages';

  @override
  String get emptyMessagesSubtitle =>
      'Send messages via Bluetooth without internet';

  @override
  String get newMessageLabel => 'New message';

  @override
  String get quickMsgHelp => '🆘 I need help';

  @override
  String get quickMsgInjured => '🤕 I am injured';

  @override
  String get quickMsgTrapped => '🔒 I am trapped';

  @override
  String get quickMsgMedical => '💊 Medical assistance needed';

  @override
  String get quickMsgLocation => '📍 I am here';

  @override
  String get quickMsgSafe => '✅ I am safe';

  @override
  String get messageInputHint => 'Type a message...';

  @override
  String get sendMessageTooltip => 'Send message';

  @override
  String get blockUserTitle => 'Block User';

  @override
  String blockUserContent(String nickname) {
    return 'Block $nickname?\nYou will no longer see messages from this user.';
  }

  @override
  String blockedToast(String nickname) {
    return 'Blocked $nickname';
  }

  @override
  String get dmSessionNotReady =>
      'Encryption session is being prepared · please try again in a moment';

  @override
  String get sendFailed => 'Send failed — please try again later';

  @override
  String get locationUnavailable => 'Location unavailable';

  @override
  String get dateSeparatorToday => 'Today';

  @override
  String get dateSeparatorYesterday => 'Yesterday';

  @override
  String dateSeparatorMonthDay(int month, int day) {
    return '$month/$day';
  }

  @override
  String get shareLocationLabel => 'Share Location';

  @override
  String get lobbyTitle => 'Lobby';

  @override
  String get emergencyTitle => 'Emergency';

  @override
  String get connectionErrorTitle => 'Connection Error';

  @override
  String get connectionErrorSubtitle => 'Check your Bluetooth and try again';

  @override
  String get noPeersTitle => 'No nearby users';

  @override
  String get noPeersSubtitle =>
      'Users running this app nearby\nwill connect automatically';

  @override
  String get bleSearchingSubtitle => 'Searching via Bluetooth...';

  @override
  String peerCountChip(int count) {
    return '$count users nearby';
  }

  @override
  String get peerStatusLabel => 'Status';

  @override
  String get peerConnected => 'Connected';

  @override
  String get peerDisconnected => 'Disconnected';

  @override
  String get signalStrengthLabel => 'Signal Strength';

  @override
  String get estimatedDistanceLabel => 'Est. Distance';

  @override
  String get idLabel => 'ID';

  @override
  String get sendDmButton => 'Send DM';

  @override
  String get dmStartFailed => 'Failed to start DM · please try again';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get appIntroDescription =>
      'An emergency preparedness app for exchanging urgent messages with nearby people using only Bluetooth — no internet required.';

  @override
  String get nicknameSection => 'Change Nickname';

  @override
  String get nicknameLabel => 'Nickname';

  @override
  String get nicknameHint => 'Enter your display name';

  @override
  String get nicknameEmpty => 'Please enter a nickname.';

  @override
  String get nicknameTooLong => 'Nickname must be 20 characters or less.';

  @override
  String get nicknameSaved => 'Nickname saved.';

  @override
  String get nicknameSaveFailed =>
      'Failed to save nickname — please try again later';

  @override
  String get relaySection => 'Relay Settings';

  @override
  String get relayToggleTitle => 'Join Message Relay';

  @override
  String get relayEnabledSubtitle =>
      'My device is relaying encrypted messages from nearby users.\nMessage content is not decrypted.';

  @override
  String get relayDisabledSubtitle =>
      'Not relaying messages.\nThe nearby network may weaken.';

  @override
  String get relayStatusOn => 'ON';

  @override
  String get relayStatusOff => 'OFF';

  @override
  String get settingsLoadFailed => 'Failed to load settings.';

  @override
  String get myInfoSection => 'My Info';

  @override
  String get peerIdLabel => 'Peer ID';

  @override
  String get copyTooltip => 'Copy';

  @override
  String get peerIdCopied => 'Peer ID copied to clipboard.';

  @override
  String get bleStatusLabel => 'BLE Status';

  @override
  String connectedPeersCount(int count) {
    return 'Connected peers: $count';
  }

  @override
  String get appInfoSection => 'App Info';

  @override
  String get versionLabel => 'Version';

  @override
  String get privacyPolicyLabel => 'Privacy Policy';

  @override
  String get termsLabel => 'Terms of Service';

  @override
  String get communityGuidelinesLabel => 'Community Guidelines';

  @override
  String get safetySection => 'Safety';

  @override
  String get blockedUsersLabel => 'Manage Blocked Users';

  @override
  String get exportReportsLabel => 'Export Reports';

  @override
  String get exportReportsSubtitle => 'Send reports to the developer via email';

  @override
  String get dataSection => 'Data Management';

  @override
  String get exportDataLabel => 'Export My Data';

  @override
  String get dangerZoneSection => 'Danger Zone';

  @override
  String get deleteAllDataLabel => 'Delete All Data';

  @override
  String get deleteAllDataSubtitle =>
      'Nickname, keys, and messages will be permanently deleted';

  @override
  String get deleteAllDataDialogTitle => 'Delete All Data';

  @override
  String get deleteAllDataDialogContent =>
      'All data including nickname, peer ID, encryption keys, and messages will be deleted.\nThis action cannot be undone.';

  @override
  String get dataDeletedToast => 'Chat data deleted. Please restart the app.';

  @override
  String get noDataToExport => 'No data to export.';

  @override
  String messagesCopied(int count) {
    return '$count messages copied to clipboard.';
  }

  @override
  String get noReports => 'No reports.';

  @override
  String reportsCopied(int count) {
    return '$count reports copied to clipboard.\nPlease send to contact@example.com.';
  }

  @override
  String get languageSection => 'Language';

  @override
  String get languageLabel => 'Language';

  @override
  String get languageKorean => '한국어';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSystem => 'System Language';

  @override
  String get onboardingFeatureNoInternetTitle => 'No Internet Required';

  @override
  String get onboardingFeatureNoInternetDesc =>
      'Works even without cellular or internet';

  @override
  String get onboardingFeatureE2ETitle => 'End-to-End Encrypted';

  @override
  String get onboardingFeatureE2EDesc =>
      'Messages are encrypted with the Noise XX protocol';

  @override
  String get onboardingFeatureMeshTitle => 'Mesh Network';

  @override
  String get onboardingFeatureMeshDesc => 'Relay extends your range';

  @override
  String get onboardingSetNicknameTitle => 'Set Your Nickname';

  @override
  String get onboardingSetNicknameDesc =>
      'This name will appear to other users in chats.\nYou can change it later in Settings.';

  @override
  String get nicknameExampleHint => 'e.g. John';

  @override
  String get nicknameMaxLengthHint =>
      'Up to 20 characters, spaces not recommended';

  @override
  String get onboardingTermsTitle => 'Agree to Terms';

  @override
  String get onboardingTermsDesc =>
      'Please agree to all terms below to use the app.';

  @override
  String get agreeAll => 'Agree to All';

  @override
  String get agreeTerms => 'Terms of Service (Required)';

  @override
  String get agreePrivacy => 'Privacy Policy (Required)';

  @override
  String get agreeGuidelines => 'Community Guidelines (Required)';

  @override
  String get mustAgreeAll => 'You must agree to all terms to get started.';

  @override
  String get permissionHeader => 'Permissions Required';

  @override
  String get permissionSubtitle => 'Bluetooth Permission Required';

  @override
  String get permissionDescription =>
      'This app uses Bluetooth mesh networking to exchange emergency messages with nearby people without internet.\n\nEven during disasters like earthquakes, floods, or power outages, you can communicate with people within hundreds of meters.';

  @override
  String get permBtScan => 'Bluetooth Scan';

  @override
  String get permBtScanDesc => 'Discovers nearby devices';

  @override
  String get permBtAdvertise => 'Bluetooth Advertising';

  @override
  String get permBtAdvertiseDesc => 'Announces your device to others';

  @override
  String get permBtConnect => 'Bluetooth Connect';

  @override
  String get permBtConnectDesc => 'Communicates with nearby devices';

  @override
  String get permNotification => 'Notifications';

  @override
  String get permNotificationDesc =>
      'Background mesh connection notification (Android 13+)';

  @override
  String get permDeniedError =>
      'Bluetooth permission was denied.\nPlease allow it manually in Settings.';

  @override
  String get blockedUsersTitle => 'Blocked Users';

  @override
  String get noBlockedUsersTitle => 'No blocked users';

  @override
  String get noBlockedUsersSubtitle => 'Blocked users will appear here';

  @override
  String get unblockTitle => 'Unblock';

  @override
  String unblockContent(String nickname) {
    return 'Unblock $nickname?';
  }

  @override
  String get swipeToUnblockHint => '← Swipe left to unblock';

  @override
  String get privacyPolicyTitle => 'Privacy Policy';

  @override
  String get termsTitle => 'Terms of Service';

  @override
  String get guidelinesTitle => 'Community Guidelines';

  @override
  String get legalFallbackTitle => 'Legal Notice';

  @override
  String get reportDialogTitle => 'Report Message';

  @override
  String reportDialogSubtitle(String nickname) {
    return 'Reporting a message from $nickname';
  }

  @override
  String get reportReasonHint => 'Select a reason for reporting';

  @override
  String get copyOption => 'Copy';

  @override
  String get reportOption => 'Report';

  @override
  String get blockOption => 'Block';

  @override
  String get copiedToast => 'Copied';

  @override
  String get deliverySending => 'Sending';

  @override
  String get deliverySent => 'Sent';

  @override
  String get deliveryDelivered => 'Delivered';

  @override
  String get deliveryRead => 'Read';

  @override
  String get deliveryFailed => 'Send Failed';

  @override
  String get deliveryPartial => 'Partially Delivered';

  @override
  String bleStatusSemantic(String text) {
    return 'Bluetooth status: $text';
  }

  @override
  String get enableBluetooth => 'Enable Bluetooth in Settings';

  @override
  String peersConnectedCount(int count) {
    return '$count connected';
  }

  @override
  String get bleStatusSearching => 'Searching...';

  @override
  String get bleStatusOff => 'Bluetooth Off';

  @override
  String get bleStatusPermRequired => 'Permission Required';

  @override
  String get bleStatusUnsupported => 'Not Supported';

  @override
  String get bleStatusInitializing => 'Initializing...';

  @override
  String get bleStatusIdle => 'Idle';

  @override
  String get bleStatusError => 'Bluetooth Error';

  @override
  String get bleStatusErrorShort => 'Error';

  @override
  String get signalVeryStrong => 'Very Strong Signal';

  @override
  String get signalStrong => 'Strong Signal';

  @override
  String get signalMedium => 'Medium Signal';

  @override
  String get signalWeak => 'Weak Signal';

  @override
  String get signalVeryWeak => 'Very Weak Signal';

  @override
  String peerSemantic(String nickname, String status) {
    return '$nickname, $status';
  }

  @override
  String peerSemanticWithSignal(String nickname, String status, String signal) {
    return '$nickname, $status, signal $signal';
  }

  @override
  String get closeBarrierLabel => 'Close';

  @override
  String profileSemanticLabel(String nickname) {
    return '$nickname\'s profile';
  }

  @override
  String get noChannelsTitle => 'No Channels';

  @override
  String get noChannelsSubtitle => 'Tap + to create a channel';

  @override
  String get reportSubmitted => 'Report submitted.';

  @override
  String get saveFailed => 'Failed to save settings — please try again later';

  @override
  String get dataDeleteFailed => 'Could not delete all data — please try again';

  @override
  String get defaultNickname => 'Anonymous';

  @override
  String get reportTypeProfanity => 'Profanity';

  @override
  String get reportTypeSpam => 'Spam';

  @override
  String get reportTypeThreat => 'Threat';

  @override
  String get reportTypeIllegal => 'Illegal Content';

  @override
  String get reportTypeOther => 'Other';

  @override
  String peerJoined(String nickname) {
    return '$nickname joined';
  }

  @override
  String peerLeft(String nickname) {
    return '$nickname left';
  }

  @override
  String get reportFailed => 'Could not save the report — please try again';

  @override
  String get exportFailed => 'Could not export data — please try again';

  @override
  String get messageOptionsAction => 'Open message options';

  @override
  String get openInMaps => 'Open in Maps';

  @override
  String get mapsOpenFailed => 'Couldn\'t open a maps app';

  @override
  String get emergencyToolsTitle => 'Emergency tools';

  @override
  String get text119Action => 'Text 119';

  @override
  String get text119Description =>
      'Opens your messaging app with a report to Korea\'s 119 that includes your location. Works without nearby users, but needs mobile signal.';

  @override
  String get text119Failed =>
      'Couldn\'t open a messaging app. Call 119 instead.';

  @override
  String get findMeAction => 'Start find-me signal';

  @override
  String get findMeDescription =>
      'Plays a loud siren and flashes the screen so rescuers can find you.';

  @override
  String get findMeActiveTitle => 'Find-me signal is on';

  @override
  String get findMeVolumeHint =>
      'The siren plays at your device volume. Turn it up with the volume buttons.';

  @override
  String get findMeStop => 'Stop';

  @override
  String get call119Action => 'Call 119';

  @override
  String get call119Failed => 'This device can\'t place calls.';

  @override
  String get findMeVolumeHintAndroid =>
      'The siren plays at your alarm volume. If it is quiet, raise the alarm volume in sound settings.';

  @override
  String get sosDisplayLabel => 'SOS · Rescue request';

  @override
  String get sosDisplayNoLocation =>
      'SOS · Rescue request (location unavailable)';

  @override
  String get locationDisplayLabel => '📍 My location';
}
