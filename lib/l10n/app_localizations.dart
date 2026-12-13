import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('ko'),
    Locale('zh'),
  ];

  /// No description provided for @cancel.
  ///
  /// In ko, this message translates to:
  /// **'취소'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In ko, this message translates to:
  /// **'저장'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In ko, this message translates to:
  /// **'삭제'**
  String get delete;

  /// No description provided for @close.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get close;

  /// No description provided for @retry.
  ///
  /// In ko, this message translates to:
  /// **'다시 시도'**
  String get retry;

  /// No description provided for @join.
  ///
  /// In ko, this message translates to:
  /// **'참여'**
  String get join;

  /// No description provided for @leave.
  ///
  /// In ko, this message translates to:
  /// **'나가기'**
  String get leave;

  /// No description provided for @accept.
  ///
  /// In ko, this message translates to:
  /// **'수락'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In ko, this message translates to:
  /// **'거절'**
  String get decline;

  /// No description provided for @create.
  ///
  /// In ko, this message translates to:
  /// **'만들기'**
  String get create;

  /// No description provided for @block.
  ///
  /// In ko, this message translates to:
  /// **'차단'**
  String get block;

  /// No description provided for @unblock.
  ///
  /// In ko, this message translates to:
  /// **'해제'**
  String get unblock;

  /// No description provided for @copy.
  ///
  /// In ko, this message translates to:
  /// **'복사'**
  String get copy;

  /// No description provided for @report.
  ///
  /// In ko, this message translates to:
  /// **'신고'**
  String get report;

  /// No description provided for @view.
  ///
  /// In ko, this message translates to:
  /// **'보기'**
  String get view;

  /// No description provided for @prev.
  ///
  /// In ko, this message translates to:
  /// **'이전'**
  String get prev;

  /// No description provided for @next.
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get next;

  /// No description provided for @start.
  ///
  /// In ko, this message translates to:
  /// **'시작하기'**
  String get start;

  /// No description provided for @continue_.
  ///
  /// In ko, this message translates to:
  /// **'계속'**
  String get continue_;

  /// No description provided for @openSettings.
  ///
  /// In ko, this message translates to:
  /// **'설정 열기'**
  String get openSettings;

  /// No description provided for @appTitle.
  ///
  /// In ko, this message translates to:
  /// **'재난톡'**
  String get appTitle;

  /// No description provided for @appTagline.
  ///
  /// In ko, this message translates to:
  /// **'인터넷 없이 블루투스로 소통하세요'**
  String get appTagline;

  /// No description provided for @initFailed.
  ///
  /// In ko, this message translates to:
  /// **'초기화 실패'**
  String get initFailed;

  /// No description provided for @loadSettingsError.
  ///
  /// In ko, this message translates to:
  /// **'설정을 불러올 수 없습니다'**
  String get loadSettingsError;

  /// SOS alert toast title
  ///
  /// In ko, this message translates to:
  /// **'{senderNickname}님이 구조 요청을 보냈습니다'**
  String sosToastTitle(String senderNickname);

  /// No description provided for @sosToastSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'탭하여 긴급 채널로 이동'**
  String get sosToastSubtitle;

  /// No description provided for @settingsTooltip.
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get settingsTooltip;

  /// No description provided for @chatTab.
  ///
  /// In ko, this message translates to:
  /// **'채팅'**
  String get chatTab;

  /// No description provided for @peersTab.
  ///
  /// In ko, this message translates to:
  /// **'주변 사용자'**
  String get peersTab;

  /// No description provided for @createChannelTooltip.
  ///
  /// In ko, this message translates to:
  /// **'채널 만들기'**
  String get createChannelTooltip;

  /// No description provided for @createChannelTitle.
  ///
  /// In ko, this message translates to:
  /// **'채널 만들기'**
  String get createChannelTitle;

  /// No description provided for @channelNameHint.
  ///
  /// In ko, this message translates to:
  /// **'채널 이름 입력'**
  String get channelNameHint;

  /// No description provided for @channelPasswordHint.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호 (선택)'**
  String get channelPasswordHint;

  /// No description provided for @invalidChannelName.
  ///
  /// In ko, this message translates to:
  /// **'사용할 수 없는 채널 이름입니다'**
  String get invalidChannelName;

  /// No description provided for @channelProtectedWarning.
  ///
  /// In ko, this message translates to:
  /// **'주변의 누군가가 이 채널을 비밀번호 보호 채널로 알렸습니다. 비밀번호 없이 참여하면 메시지가 암호화되지 않습니다. 비밀번호를 입력하거나 그대로 참여하세요.'**
  String get channelProtectedWarning;

  /// No description provided for @joinAnyway.
  ///
  /// In ko, this message translates to:
  /// **'그대로 참여'**
  String get joinAnyway;

  /// No description provided for @channelProtectedHint.
  ///
  /// In ko, this message translates to:
  /// **'다른 사용자가 이 채널을 비밀번호 보호 채널로 알리고 있습니다.'**
  String get channelProtectedHint;

  /// No description provided for @enterPasswordAction.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호 입력'**
  String get enterPasswordAction;

  /// No description provided for @channelJoinFailed.
  ///
  /// In ko, this message translates to:
  /// **'채널에 참여하지 못했습니다. 다시 시도해 주세요'**
  String get channelJoinFailed;

  /// No description provided for @sosDrawerTitle.
  ///
  /// In ko, this message translates to:
  /// **'SOS 구조 요청'**
  String get sosDrawerTitle;

  /// No description provided for @sosDrawerDescription.
  ///
  /// In ko, this message translates to:
  /// **'긴급 채널에 구조 요청과 현재 GPS 위치를 전송합니다. 주변 재난톡 사용자에게 즉시 전파됩니다.'**
  String get sosDrawerDescription;

  /// No description provided for @sosSendButton.
  ///
  /// In ko, this message translates to:
  /// **'SOS 전송'**
  String get sosSendButton;

  /// No description provided for @sosSentWithLocation.
  ///
  /// In ko, this message translates to:
  /// **'SOS 구조 요청과 위치를 주변 기기에 전송했습니다'**
  String get sosSentWithLocation;

  /// No description provided for @sosSentNoLocation.
  ///
  /// In ko, this message translates to:
  /// **'SOS 구조 요청을 전송했습니다 (위치 확인 불가)'**
  String get sosSentNoLocation;

  /// No description provided for @sosNoPeers.
  ///
  /// In ko, this message translates to:
  /// **'주변에 재난톡 사용자가 없습니다 — 기기가 감지되면 다시 시도해 주세요'**
  String get sosNoPeers;

  /// No description provided for @sosSendFailed.
  ///
  /// In ko, this message translates to:
  /// **'SOS 전송 실패 — 잠시 후 다시 시도해 주세요'**
  String get sosSendFailed;

  /// No description provided for @joinedChannelsHeader.
  ///
  /// In ko, this message translates to:
  /// **'참여 중인 채널'**
  String get joinedChannelsHeader;

  /// No description provided for @discoveredChannelsHeader.
  ///
  /// In ko, this message translates to:
  /// **'주변에서 발견된 채널'**
  String get discoveredChannelsHeader;

  /// No description provided for @dmHeader.
  ///
  /// In ko, this message translates to:
  /// **'DM'**
  String get dmHeader;

  /// No description provided for @lobbyChannelName.
  ///
  /// In ko, this message translates to:
  /// **'로비 (공개)'**
  String get lobbyChannelName;

  /// No description provided for @emergencyChannelName.
  ///
  /// In ko, this message translates to:
  /// **'긴급 채널'**
  String get emergencyChannelName;

  /// No description provided for @discoveredChannelSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'근처 사용자가 만든 채널 — 탭하여 참여'**
  String get discoveredChannelSubtitle;

  /// No description provided for @lobbyChannelSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'모든 사용자가 참여할 수 있는 공개 채널'**
  String get lobbyChannelSubtitle;

  /// No description provided for @emergencyChannelSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'재난 긴급 메시지 채널'**
  String get emergencyChannelSubtitle;

  /// No description provided for @privateChannelSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'비공개 채널'**
  String get privateChannelSubtitle;

  /// No description provided for @leaveChannelTitle.
  ///
  /// In ko, this message translates to:
  /// **'채널 나가기'**
  String get leaveChannelTitle;

  /// No description provided for @leaveChannelContent.
  ///
  /// In ko, this message translates to:
  /// **'채널을 나가시겠습니까?'**
  String get leaveChannelContent;

  /// No description provided for @channelPasswordTitle.
  ///
  /// In ko, this message translates to:
  /// **'채널 비밀번호'**
  String get channelPasswordTitle;

  /// No description provided for @enterPasswordHint.
  ///
  /// In ko, this message translates to:
  /// **'비밀번호를 입력하세요'**
  String get enterPasswordHint;

  /// No description provided for @dmPendingSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'DM 요청 · 탭하여 수락 또는 거절'**
  String get dmPendingSubtitle;

  /// No description provided for @dmDeclinedSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'거절됨 · 탭하여 다시 확인'**
  String get dmDeclinedSubtitle;

  /// No description provided for @dmAcceptedSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'1:1 메시지'**
  String get dmAcceptedSubtitle;

  /// No description provided for @dmConsentQuestion.
  ///
  /// In ko, this message translates to:
  /// **'이 사용자의 메시지를 받으시겠습니까?'**
  String get dmConsentQuestion;

  /// Peer ID shown in DM consent dialog
  ///
  /// In ko, this message translates to:
  /// **'ID: {shortId}'**
  String dmConsentId(String shortId);

  /// No description provided for @dmAcceptFailed.
  ///
  /// In ko, this message translates to:
  /// **'DM 수락 실패 · 다시 시도해 주세요'**
  String get dmAcceptFailed;

  /// No description provided for @emergencyBanner.
  ///
  /// In ko, this message translates to:
  /// **'이 채널은 재난 긴급 메시지 전용 채널입니다'**
  String get emergencyBanner;

  /// No description provided for @soloModeBanner.
  ///
  /// In ko, this message translates to:
  /// **'주변에서 재난톡 사용자를 검색 중...'**
  String get soloModeBanner;

  /// No description provided for @emptyMessagesTitle.
  ///
  /// In ko, this message translates to:
  /// **'메시지가 없습니다'**
  String get emptyMessagesTitle;

  /// No description provided for @emptyMessagesSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'인터넷 없이 블루투스로 메시지를 보내보세요'**
  String get emptyMessagesSubtitle;

  /// No description provided for @newMessageLabel.
  ///
  /// In ko, this message translates to:
  /// **'새 메시지'**
  String get newMessageLabel;

  /// No description provided for @quickMsgHelp.
  ///
  /// In ko, this message translates to:
  /// **'🆘 도움이 필요합니다'**
  String get quickMsgHelp;

  /// No description provided for @quickMsgInjured.
  ///
  /// In ko, this message translates to:
  /// **'🤕 부상당했습니다'**
  String get quickMsgInjured;

  /// No description provided for @quickMsgTrapped.
  ///
  /// In ko, this message translates to:
  /// **'🔒 갇혔습니다'**
  String get quickMsgTrapped;

  /// No description provided for @quickMsgMedical.
  ///
  /// In ko, this message translates to:
  /// **'💊 의료 지원 필요'**
  String get quickMsgMedical;

  /// No description provided for @quickMsgLocation.
  ///
  /// In ko, this message translates to:
  /// **'📍 이곳에 있습니다'**
  String get quickMsgLocation;

  /// No description provided for @quickMsgSafe.
  ///
  /// In ko, this message translates to:
  /// **'✅ 안전합니다'**
  String get quickMsgSafe;

  /// No description provided for @messageInputHint.
  ///
  /// In ko, this message translates to:
  /// **'메시지를 입력하세요...'**
  String get messageInputHint;

  /// No description provided for @sendMessageTooltip.
  ///
  /// In ko, this message translates to:
  /// **'메시지 보내기'**
  String get sendMessageTooltip;

  /// No description provided for @blockUserTitle.
  ///
  /// In ko, this message translates to:
  /// **'사용자 차단'**
  String get blockUserTitle;

  /// Block user confirmation dialog content
  ///
  /// In ko, this message translates to:
  /// **'{nickname}님을 차단하시겠습니까?\n차단된 사용자의 메시지는 더 이상 표시되지 않습니다.'**
  String blockUserContent(String nickname);

  /// Snackbar shown after blocking a user
  ///
  /// In ko, this message translates to:
  /// **'{nickname}님을 차단했습니다'**
  String blockedToast(String nickname);

  /// No description provided for @dmSessionNotReady.
  ///
  /// In ko, this message translates to:
  /// **'암호화 세션을 준비하는 중입니다 · 잠시 후 다시 시도해 주세요'**
  String get dmSessionNotReady;

  /// No description provided for @sendFailed.
  ///
  /// In ko, this message translates to:
  /// **'전송 실패 — 잠시 후 다시 시도해 주세요'**
  String get sendFailed;

  /// No description provided for @locationUnavailable.
  ///
  /// In ko, this message translates to:
  /// **'위치를 확인할 수 없습니다'**
  String get locationUnavailable;

  /// No description provided for @dateSeparatorToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘'**
  String get dateSeparatorToday;

  /// No description provided for @dateSeparatorYesterday.
  ///
  /// In ko, this message translates to:
  /// **'어제'**
  String get dateSeparatorYesterday;

  /// Date separator showing month and day
  ///
  /// In ko, this message translates to:
  /// **'{month}월 {day}일'**
  String dateSeparatorMonthDay(int month, int day);

  /// No description provided for @shareLocationLabel.
  ///
  /// In ko, this message translates to:
  /// **'위치 공유'**
  String get shareLocationLabel;

  /// No description provided for @lobbyTitle.
  ///
  /// In ko, this message translates to:
  /// **'로비'**
  String get lobbyTitle;

  /// No description provided for @emergencyTitle.
  ///
  /// In ko, this message translates to:
  /// **'긴급 채널'**
  String get emergencyTitle;

  /// No description provided for @connectionErrorTitle.
  ///
  /// In ko, this message translates to:
  /// **'연결 오류'**
  String get connectionErrorTitle;

  /// No description provided for @connectionErrorSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 상태를 확인한 뒤 다시 시도해 주세요'**
  String get connectionErrorSubtitle;

  /// No description provided for @noPeersTitle.
  ///
  /// In ko, this message translates to:
  /// **'주변에 사용자가 없습니다'**
  String get noPeersTitle;

  /// No description provided for @noPeersSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'재난톡을 실행 중인 사용자가 근처에 있으면\n자동으로 연결됩니다'**
  String get noPeersSubtitle;

  /// No description provided for @bleSearchingSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 검색 중...'**
  String get bleSearchingSubtitle;

  /// Peer count chip on peers screen
  ///
  /// In ko, this message translates to:
  /// **'{count}명의 사용자가 근처에 있습니다'**
  String peerCountChip(int count);

  /// No description provided for @peerStatusLabel.
  ///
  /// In ko, this message translates to:
  /// **'상태'**
  String get peerStatusLabel;

  /// No description provided for @peerConnected.
  ///
  /// In ko, this message translates to:
  /// **'연결됨'**
  String get peerConnected;

  /// No description provided for @peerDisconnected.
  ///
  /// In ko, this message translates to:
  /// **'연결 끊김'**
  String get peerDisconnected;

  /// No description provided for @signalStrengthLabel.
  ///
  /// In ko, this message translates to:
  /// **'신호 강도'**
  String get signalStrengthLabel;

  /// No description provided for @estimatedDistanceLabel.
  ///
  /// In ko, this message translates to:
  /// **'추정 거리'**
  String get estimatedDistanceLabel;

  /// No description provided for @idLabel.
  ///
  /// In ko, this message translates to:
  /// **'ID'**
  String get idLabel;

  /// No description provided for @sendDmButton.
  ///
  /// In ko, this message translates to:
  /// **'DM 보내기'**
  String get sendDmButton;

  /// No description provided for @dmStartFailed.
  ///
  /// In ko, this message translates to:
  /// **'DM 시작 실패 · 다시 시도해 주세요'**
  String get dmStartFailed;

  /// No description provided for @settingsTitle.
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get settingsTitle;

  /// No description provided for @appIntroDescription.
  ///
  /// In ko, this message translates to:
  /// **'인터넷 없이 블루투스만으로 주변 사람들과 긴급 메시지를 주고받는 재난 대비 앱입니다.'**
  String get appIntroDescription;

  /// No description provided for @nicknameSection.
  ///
  /// In ko, this message translates to:
  /// **'닉네임 변경'**
  String get nicknameSection;

  /// No description provided for @nicknameLabel.
  ///
  /// In ko, this message translates to:
  /// **'닉네임'**
  String get nicknameLabel;

  /// No description provided for @nicknameHint.
  ///
  /// In ko, this message translates to:
  /// **'표시될 이름을 입력하세요'**
  String get nicknameHint;

  /// No description provided for @nicknameEmpty.
  ///
  /// In ko, this message translates to:
  /// **'닉네임을 입력해 주세요.'**
  String get nicknameEmpty;

  /// No description provided for @nicknameTooLong.
  ///
  /// In ko, this message translates to:
  /// **'닉네임은 20자 이하로 입력해 주세요.'**
  String get nicknameTooLong;

  /// No description provided for @nicknameSaved.
  ///
  /// In ko, this message translates to:
  /// **'닉네임이 저장되었습니다.'**
  String get nicknameSaved;

  /// No description provided for @nicknameSaveFailed.
  ///
  /// In ko, this message translates to:
  /// **'닉네임 저장에 실패했습니다 — 잠시 후 다시 시도해 주세요'**
  String get nicknameSaveFailed;

  /// No description provided for @relaySection.
  ///
  /// In ko, this message translates to:
  /// **'릴레이 설정'**
  String get relaySection;

  /// No description provided for @relayToggleTitle.
  ///
  /// In ko, this message translates to:
  /// **'메시지 릴레이 참여'**
  String get relayToggleTitle;

  /// No description provided for @relayEnabledSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'내 기기가 주변 사용자의 암호화된 메시지를 전달 중입니다.\n메시지 내용은 해독되지 않습니다.'**
  String get relayEnabledSubtitle;

  /// No description provided for @relayDisabledSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'메시지를 전달하지 않습니다.\n주변 네트워크가 약해질 수 있습니다.'**
  String get relayDisabledSubtitle;

  /// No description provided for @relayStatusOn.
  ///
  /// In ko, this message translates to:
  /// **'켜짐'**
  String get relayStatusOn;

  /// No description provided for @relayStatusOff.
  ///
  /// In ko, this message translates to:
  /// **'꺼짐'**
  String get relayStatusOff;

  /// No description provided for @settingsLoadFailed.
  ///
  /// In ko, this message translates to:
  /// **'설정을 불러오지 못했습니다.'**
  String get settingsLoadFailed;

  /// No description provided for @myInfoSection.
  ///
  /// In ko, this message translates to:
  /// **'내 정보'**
  String get myInfoSection;

  /// No description provided for @peerIdLabel.
  ///
  /// In ko, this message translates to:
  /// **'피어 ID'**
  String get peerIdLabel;

  /// No description provided for @copyTooltip.
  ///
  /// In ko, this message translates to:
  /// **'복사'**
  String get copyTooltip;

  /// No description provided for @peerIdCopied.
  ///
  /// In ko, this message translates to:
  /// **'피어 ID가 클립보드에 복사되었습니다.'**
  String get peerIdCopied;

  /// No description provided for @bleStatusLabel.
  ///
  /// In ko, this message translates to:
  /// **'BLE 상태'**
  String get bleStatusLabel;

  /// Connected peers count in settings
  ///
  /// In ko, this message translates to:
  /// **'연결된 피어: {count}명'**
  String connectedPeersCount(int count);

  /// No description provided for @appInfoSection.
  ///
  /// In ko, this message translates to:
  /// **'앱 정보'**
  String get appInfoSection;

  /// No description provided for @versionLabel.
  ///
  /// In ko, this message translates to:
  /// **'버전'**
  String get versionLabel;

  /// No description provided for @privacyPolicyLabel.
  ///
  /// In ko, this message translates to:
  /// **'개인정보 처리방침'**
  String get privacyPolicyLabel;

  /// No description provided for @termsLabel.
  ///
  /// In ko, this message translates to:
  /// **'이용약관'**
  String get termsLabel;

  /// No description provided for @communityGuidelinesLabel.
  ///
  /// In ko, this message translates to:
  /// **'커뮤니티 가이드라인'**
  String get communityGuidelinesLabel;

  /// No description provided for @safetySection.
  ///
  /// In ko, this message translates to:
  /// **'안전'**
  String get safetySection;

  /// No description provided for @blockedUsersLabel.
  ///
  /// In ko, this message translates to:
  /// **'차단 사용자 관리'**
  String get blockedUsersLabel;

  /// No description provided for @exportReportsLabel.
  ///
  /// In ko, this message translates to:
  /// **'신고 내역 내보내기'**
  String get exportReportsLabel;

  /// No description provided for @exportReportsSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'신고 내역을 개발자에게 이메일로 전송합니다'**
  String get exportReportsSubtitle;

  /// No description provided for @dataSection.
  ///
  /// In ko, this message translates to:
  /// **'데이터 관리'**
  String get dataSection;

  /// No description provided for @exportDataLabel.
  ///
  /// In ko, this message translates to:
  /// **'내 데이터 내보내기'**
  String get exportDataLabel;

  /// No description provided for @dangerZoneSection.
  ///
  /// In ko, this message translates to:
  /// **'위험 영역'**
  String get dangerZoneSection;

  /// No description provided for @deleteAllDataLabel.
  ///
  /// In ko, this message translates to:
  /// **'모든 데이터 삭제'**
  String get deleteAllDataLabel;

  /// No description provided for @deleteAllDataSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'닉네임, 키, 메시지가 모두 영구 삭제됩니다'**
  String get deleteAllDataSubtitle;

  /// No description provided for @deleteAllDataDialogTitle.
  ///
  /// In ko, this message translates to:
  /// **'모든 데이터 삭제'**
  String get deleteAllDataDialogTitle;

  /// No description provided for @deleteAllDataDialogContent.
  ///
  /// In ko, this message translates to:
  /// **'닉네임, 피어 ID, 암호화 키, 메시지 등 모든 데이터가 삭제됩니다.\n이 작업은 되돌릴 수 없습니다.'**
  String get deleteAllDataDialogContent;

  /// No description provided for @dataDeletedToast.
  ///
  /// In ko, this message translates to:
  /// **'채팅 데이터가 삭제되었습니다. 앱을 재시작해 주세요.'**
  String get dataDeletedToast;

  /// No description provided for @noDataToExport.
  ///
  /// In ko, this message translates to:
  /// **'내보낼 데이터가 없습니다.'**
  String get noDataToExport;

  /// Snackbar after exporting messages
  ///
  /// In ko, this message translates to:
  /// **'{count}개 메시지가 클립보드에 복사되었습니다.'**
  String messagesCopied(int count);

  /// No description provided for @noReports.
  ///
  /// In ko, this message translates to:
  /// **'신고 내역이 없습니다.'**
  String get noReports;

  /// Snackbar after exporting reports
  ///
  /// In ko, this message translates to:
  /// **'{count}건의 신고 내역이 클립보드에 복사되었습니다.\ncontact@example.com으로 보내주세요.'**
  String reportsCopied(int count);

  /// No description provided for @languageSection.
  ///
  /// In ko, this message translates to:
  /// **'언어 설정'**
  String get languageSection;

  /// No description provided for @languageLabel.
  ///
  /// In ko, this message translates to:
  /// **'언어'**
  String get languageLabel;

  /// No description provided for @languageKorean.
  ///
  /// In ko, this message translates to:
  /// **'한국어'**
  String get languageKorean;

  /// No description provided for @languageEnglish.
  ///
  /// In ko, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageJapanese.
  ///
  /// In ko, this message translates to:
  /// **'日本語'**
  String get languageJapanese;

  /// No description provided for @languageChinese.
  ///
  /// In ko, this message translates to:
  /// **'中文'**
  String get languageChinese;

  /// No description provided for @languageSystem.
  ///
  /// In ko, this message translates to:
  /// **'시스템 언어'**
  String get languageSystem;

  /// No description provided for @onboardingFeatureNoInternetTitle.
  ///
  /// In ko, this message translates to:
  /// **'인터넷 불필요'**
  String get onboardingFeatureNoInternetTitle;

  /// No description provided for @onboardingFeatureNoInternetDesc.
  ///
  /// In ko, this message translates to:
  /// **'전파·인터넷이 끊겨도 사용 가능합니다'**
  String get onboardingFeatureNoInternetDesc;

  /// No description provided for @onboardingFeatureE2ETitle.
  ///
  /// In ko, this message translates to:
  /// **'종단간 암호화'**
  String get onboardingFeatureE2ETitle;

  /// No description provided for @onboardingFeatureE2EDesc.
  ///
  /// In ko, this message translates to:
  /// **'메시지는 Noise XX 프로토콜로 암호화됩니다'**
  String get onboardingFeatureE2EDesc;

  /// No description provided for @onboardingFeatureMeshTitle.
  ///
  /// In ko, this message translates to:
  /// **'메시 네트워크'**
  String get onboardingFeatureMeshTitle;

  /// No description provided for @onboardingFeatureMeshDesc.
  ///
  /// In ko, this message translates to:
  /// **'릴레이를 통해 도달 거리를 확장합니다'**
  String get onboardingFeatureMeshDesc;

  /// No description provided for @onboardingSetNicknameTitle.
  ///
  /// In ko, this message translates to:
  /// **'닉네임을 설정해 주세요'**
  String get onboardingSetNicknameTitle;

  /// No description provided for @onboardingSetNicknameDesc.
  ///
  /// In ko, this message translates to:
  /// **'채팅 화면에서 다른 사용자에게 표시될 이름입니다.\n나중에 설정에서 변경할 수 있습니다.'**
  String get onboardingSetNicknameDesc;

  /// No description provided for @nicknameExampleHint.
  ///
  /// In ko, this message translates to:
  /// **'예: 홍길동'**
  String get nicknameExampleHint;

  /// No description provided for @nicknameMaxLengthHint.
  ///
  /// In ko, this message translates to:
  /// **'최대 20자, 공백 불포함 권장'**
  String get nicknameMaxLengthHint;

  /// No description provided for @onboardingTermsTitle.
  ///
  /// In ko, this message translates to:
  /// **'약관에 동의해 주세요'**
  String get onboardingTermsTitle;

  /// No description provided for @onboardingTermsDesc.
  ///
  /// In ko, this message translates to:
  /// **'재난톡 사용을 위해 아래 약관에 모두 동의해 주세요.'**
  String get onboardingTermsDesc;

  /// No description provided for @agreeAll.
  ///
  /// In ko, this message translates to:
  /// **'전체 동의'**
  String get agreeAll;

  /// No description provided for @agreeTerms.
  ///
  /// In ko, this message translates to:
  /// **'이용약관 (필수)'**
  String get agreeTerms;

  /// No description provided for @agreePrivacy.
  ///
  /// In ko, this message translates to:
  /// **'개인정보 처리방침 (필수)'**
  String get agreePrivacy;

  /// No description provided for @agreeGuidelines.
  ///
  /// In ko, this message translates to:
  /// **'커뮤니티 가이드라인 (필수)'**
  String get agreeGuidelines;

  /// No description provided for @mustAgreeAll.
  ///
  /// In ko, this message translates to:
  /// **'모든 항목에 동의해야 시작할 수 있습니다.'**
  String get mustAgreeAll;

  /// No description provided for @permissionHeader.
  ///
  /// In ko, this message translates to:
  /// **'앱 사용을 위해 권한이 필요합니다'**
  String get permissionHeader;

  /// No description provided for @permissionSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 권한이 필요합니다'**
  String get permissionSubtitle;

  /// No description provided for @permissionDescription.
  ///
  /// In ko, this message translates to:
  /// **'재난톡은 인터넷 없이 블루투스 메시 네트워크를 통해 주변 사람들과 긴급 메시지를 주고받습니다.\n\n지진, 홍수, 정전 등 재난 상황에서 인터넷이 끊겨도 최대 수백 미터 반경의 사람들과 통신할 수 있습니다.'**
  String get permissionDescription;

  /// No description provided for @permBtScan.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 검색'**
  String get permBtScan;

  /// No description provided for @permBtScanDesc.
  ///
  /// In ko, this message translates to:
  /// **'주변 기기를 탐색합니다'**
  String get permBtScanDesc;

  /// No description provided for @permBtAdvertise.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 광고'**
  String get permBtAdvertise;

  /// No description provided for @permBtAdvertiseDesc.
  ///
  /// In ko, this message translates to:
  /// **'내 기기를 다른 사람에게 알립니다'**
  String get permBtAdvertiseDesc;

  /// No description provided for @permBtConnect.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 연결'**
  String get permBtConnect;

  /// No description provided for @permBtConnectDesc.
  ///
  /// In ko, this message translates to:
  /// **'주변 기기와 통신합니다'**
  String get permBtConnectDesc;

  /// No description provided for @permNotification.
  ///
  /// In ko, this message translates to:
  /// **'알림'**
  String get permNotification;

  /// No description provided for @permNotificationDesc.
  ///
  /// In ko, this message translates to:
  /// **'백그라운드 메시 연결 유지 알림 (Android 13+)'**
  String get permNotificationDesc;

  /// No description provided for @permDeniedError.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 권한이 거부되었습니다.\n설정에서 직접 권한을 허용해 주세요.'**
  String get permDeniedError;

  /// No description provided for @blockedUsersTitle.
  ///
  /// In ko, this message translates to:
  /// **'차단 사용자 관리'**
  String get blockedUsersTitle;

  /// No description provided for @noBlockedUsersTitle.
  ///
  /// In ko, this message translates to:
  /// **'차단된 사용자가 없습니다'**
  String get noBlockedUsersTitle;

  /// No description provided for @noBlockedUsersSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'차단한 사용자가 있으면 여기에 표시됩니다'**
  String get noBlockedUsersSubtitle;

  /// No description provided for @unblockTitle.
  ///
  /// In ko, this message translates to:
  /// **'차단 해제'**
  String get unblockTitle;

  /// Unblock user confirmation dialog content
  ///
  /// In ko, this message translates to:
  /// **'{nickname}님의 차단을 해제하시겠습니까?'**
  String unblockContent(String nickname);

  /// No description provided for @swipeToUnblockHint.
  ///
  /// In ko, this message translates to:
  /// **'← 왼쪽으로 밀어 해제'**
  String get swipeToUnblockHint;

  /// No description provided for @privacyPolicyTitle.
  ///
  /// In ko, this message translates to:
  /// **'개인정보 처리방침'**
  String get privacyPolicyTitle;

  /// No description provided for @termsTitle.
  ///
  /// In ko, this message translates to:
  /// **'이용약관'**
  String get termsTitle;

  /// No description provided for @guidelinesTitle.
  ///
  /// In ko, this message translates to:
  /// **'커뮤니티 가이드라인'**
  String get guidelinesTitle;

  /// No description provided for @legalFallbackTitle.
  ///
  /// In ko, this message translates to:
  /// **'법적 고지'**
  String get legalFallbackTitle;

  /// No description provided for @reportDialogTitle.
  ///
  /// In ko, this message translates to:
  /// **'메시지 신고'**
  String get reportDialogTitle;

  /// Report dialog subtitle showing sender nickname
  ///
  /// In ko, this message translates to:
  /// **'{nickname}님의 메시지를 신고합니다'**
  String reportDialogSubtitle(String nickname);

  /// No description provided for @reportReasonHint.
  ///
  /// In ko, this message translates to:
  /// **'신고 사유를 선택해주세요'**
  String get reportReasonHint;

  /// No description provided for @copyOption.
  ///
  /// In ko, this message translates to:
  /// **'복사'**
  String get copyOption;

  /// No description provided for @reportOption.
  ///
  /// In ko, this message translates to:
  /// **'신고'**
  String get reportOption;

  /// No description provided for @blockOption.
  ///
  /// In ko, this message translates to:
  /// **'차단하기'**
  String get blockOption;

  /// No description provided for @copiedToast.
  ///
  /// In ko, this message translates to:
  /// **'복사되었습니다'**
  String get copiedToast;

  /// No description provided for @deliverySending.
  ///
  /// In ko, this message translates to:
  /// **'전송 중'**
  String get deliverySending;

  /// No description provided for @deliverySent.
  ///
  /// In ko, this message translates to:
  /// **'전송됨'**
  String get deliverySent;

  /// No description provided for @deliveryDelivered.
  ///
  /// In ko, this message translates to:
  /// **'전달됨'**
  String get deliveryDelivered;

  /// No description provided for @deliveryRead.
  ///
  /// In ko, this message translates to:
  /// **'읽음'**
  String get deliveryRead;

  /// No description provided for @deliveryFailed.
  ///
  /// In ko, this message translates to:
  /// **'전송 실패'**
  String get deliveryFailed;

  /// No description provided for @deliveryPartial.
  ///
  /// In ko, this message translates to:
  /// **'일부 전달됨'**
  String get deliveryPartial;

  /// Semantic label for BLE status indicator
  ///
  /// In ko, this message translates to:
  /// **'블루투스 상태: {text}'**
  String bleStatusSemantic(String text);

  /// No description provided for @enableBluetooth.
  ///
  /// In ko, this message translates to:
  /// **'설정에서 블루투스를 켜세요'**
  String get enableBluetooth;

  /// Number of connected peers in BLE status indicator
  ///
  /// In ko, this message translates to:
  /// **'{count}명 연결됨'**
  String peersConnectedCount(int count);

  /// No description provided for @bleStatusSearching.
  ///
  /// In ko, this message translates to:
  /// **'검색 중...'**
  String get bleStatusSearching;

  /// No description provided for @bleStatusOff.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 꺼짐'**
  String get bleStatusOff;

  /// No description provided for @bleStatusPermRequired.
  ///
  /// In ko, this message translates to:
  /// **'권한 필요'**
  String get bleStatusPermRequired;

  /// No description provided for @bleStatusUnsupported.
  ///
  /// In ko, this message translates to:
  /// **'지원 안 됨'**
  String get bleStatusUnsupported;

  /// No description provided for @bleStatusInitializing.
  ///
  /// In ko, this message translates to:
  /// **'초기화 중...'**
  String get bleStatusInitializing;

  /// No description provided for @bleStatusIdle.
  ///
  /// In ko, this message translates to:
  /// **'대기 중'**
  String get bleStatusIdle;

  /// No description provided for @bleStatusError.
  ///
  /// In ko, this message translates to:
  /// **'블루투스 오류'**
  String get bleStatusError;

  /// No description provided for @bleStatusErrorShort.
  ///
  /// In ko, this message translates to:
  /// **'오류'**
  String get bleStatusErrorShort;

  /// No description provided for @signalVeryStrong.
  ///
  /// In ko, this message translates to:
  /// **'신호 매우 강함'**
  String get signalVeryStrong;

  /// No description provided for @signalStrong.
  ///
  /// In ko, this message translates to:
  /// **'신호 강함'**
  String get signalStrong;

  /// No description provided for @signalMedium.
  ///
  /// In ko, this message translates to:
  /// **'신호 보통'**
  String get signalMedium;

  /// No description provided for @signalWeak.
  ///
  /// In ko, this message translates to:
  /// **'신호 약함'**
  String get signalWeak;

  /// No description provided for @signalVeryWeak.
  ///
  /// In ko, this message translates to:
  /// **'신호 매우 약함'**
  String get signalVeryWeak;

  /// Semantic label for peer tile
  ///
  /// In ko, this message translates to:
  /// **'{nickname}, {status}'**
  String peerSemantic(String nickname, String status);

  /// Semantic label for peer tile with signal info
  ///
  /// In ko, this message translates to:
  /// **'{nickname}, {status}, 신호 {signal}'**
  String peerSemanticWithSignal(String nickname, String status, String signal);

  /// No description provided for @closeBarrierLabel.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get closeBarrierLabel;

  /// Semantic label for message sender avatar
  ///
  /// In ko, this message translates to:
  /// **'{nickname} 프로필'**
  String profileSemanticLabel(String nickname);

  /// No description provided for @noChannelsTitle.
  ///
  /// In ko, this message translates to:
  /// **'채널이 없습니다'**
  String get noChannelsTitle;

  /// No description provided for @noChannelsSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'+ 버튼을 눌러 채널을 만들어 보세요'**
  String get noChannelsSubtitle;

  /// No description provided for @reportSubmitted.
  ///
  /// In ko, this message translates to:
  /// **'신고가 접수되었습니다.'**
  String get reportSubmitted;

  /// No description provided for @saveFailed.
  ///
  /// In ko, this message translates to:
  /// **'설정 저장에 실패했습니다 — 잠시 후 다시 시도해 주세요'**
  String get saveFailed;

  /// No description provided for @dataDeleteFailed.
  ///
  /// In ko, this message translates to:
  /// **'데이터를 모두 삭제하지 못했습니다. 다시 시도해 주세요'**
  String get dataDeleteFailed;

  /// No description provided for @defaultNickname.
  ///
  /// In ko, this message translates to:
  /// **'재난톡 사용자'**
  String get defaultNickname;

  /// No description provided for @reportTypeProfanity.
  ///
  /// In ko, this message translates to:
  /// **'욕설'**
  String get reportTypeProfanity;

  /// No description provided for @reportTypeSpam.
  ///
  /// In ko, this message translates to:
  /// **'스팸'**
  String get reportTypeSpam;

  /// No description provided for @reportTypeThreat.
  ///
  /// In ko, this message translates to:
  /// **'위협'**
  String get reportTypeThreat;

  /// No description provided for @reportTypeIllegal.
  ///
  /// In ko, this message translates to:
  /// **'불법 콘텐츠'**
  String get reportTypeIllegal;

  /// No description provided for @reportTypeOther.
  ///
  /// In ko, this message translates to:
  /// **'기타'**
  String get reportTypeOther;

  /// System message shown when a peer comes into range
  ///
  /// In ko, this message translates to:
  /// **'{nickname}님이 참여했습니다'**
  String peerJoined(String nickname);

  /// System message shown when a peer goes out of range
  ///
  /// In ko, this message translates to:
  /// **'{nickname}님이 나갔습니다'**
  String peerLeft(String nickname);

  /// No description provided for @reportFailed.
  ///
  /// In ko, this message translates to:
  /// **'신고를 저장하지 못했습니다 — 잠시 후 다시 시도해 주세요'**
  String get reportFailed;

  /// No description provided for @exportFailed.
  ///
  /// In ko, this message translates to:
  /// **'데이터를 내보내지 못했습니다 — 잠시 후 다시 시도해 주세요'**
  String get exportFailed;

  /// No description provided for @messageOptionsAction.
  ///
  /// In ko, this message translates to:
  /// **'메시지 옵션 열기'**
  String get messageOptionsAction;

  /// No description provided for @openInMaps.
  ///
  /// In ko, this message translates to:
  /// **'지도에서 열기'**
  String get openInMaps;

  /// No description provided for @mapsOpenFailed.
  ///
  /// In ko, this message translates to:
  /// **'지도 앱을 열 수 없습니다'**
  String get mapsOpenFailed;

  /// No description provided for @emergencyToolsTitle.
  ///
  /// In ko, this message translates to:
  /// **'긴급 도구'**
  String get emergencyToolsTitle;

  /// No description provided for @text119Action.
  ///
  /// In ko, this message translates to:
  /// **'119에 문자 신고'**
  String get text119Action;

  /// No description provided for @text119Description.
  ///
  /// In ko, this message translates to:
  /// **'내 위치가 담긴 신고 문자를 문자 앱에서 엽니다. 주변에 재난톡 사용자가 없어도 되지만 이동통신 신호가 필요합니다.'**
  String get text119Description;

  /// No description provided for @text119Failed.
  ///
  /// In ko, this message translates to:
  /// **'문자 앱을 열 수 없습니다. 119에 전화해 주세요.'**
  String get text119Failed;

  /// No description provided for @findMeAction.
  ///
  /// In ko, this message translates to:
  /// **'구조 신호 켜기'**
  String get findMeAction;

  /// No description provided for @findMeDescription.
  ///
  /// In ko, this message translates to:
  /// **'큰 사이렌 소리와 화면 깜빡임으로 구조대에게 내 위치를 알립니다.'**
  String get findMeDescription;

  /// No description provided for @findMeActiveTitle.
  ///
  /// In ko, this message translates to:
  /// **'구조 신호 작동 중'**
  String get findMeActiveTitle;

  /// No description provided for @findMeVolumeHint.
  ///
  /// In ko, this message translates to:
  /// **'사이렌은 기기 음량으로 재생됩니다. 음량 버튼으로 크게 올려 주세요.'**
  String get findMeVolumeHint;

  /// No description provided for @findMeStop.
  ///
  /// In ko, this message translates to:
  /// **'정지'**
  String get findMeStop;

  /// No description provided for @call119Action.
  ///
  /// In ko, this message translates to:
  /// **'119에 전화'**
  String get call119Action;

  /// No description provided for @call119Failed.
  ///
  /// In ko, this message translates to:
  /// **'이 기기에서는 전화를 걸 수 없습니다.'**
  String get call119Failed;

  /// No description provided for @findMeVolumeHintAndroid.
  ///
  /// In ko, this message translates to:
  /// **'사이렌은 알람 음량으로 재생됩니다. 소리가 작으면 소리 설정에서 알람 음량을 올려 주세요.'**
  String get findMeVolumeHintAndroid;

  /// No description provided for @sosDisplayLabel.
  ///
  /// In ko, this message translates to:
  /// **'[SOS] 구조 요청'**
  String get sosDisplayLabel;

  /// No description provided for @sosDisplayNoLocation.
  ///
  /// In ko, this message translates to:
  /// **'[SOS] 구조 요청 (위치 확인 불가)'**
  String get sosDisplayNoLocation;

  /// No description provided for @locationDisplayLabel.
  ///
  /// In ko, this message translates to:
  /// **'📍 내 위치'**
  String get locationDisplayLabel;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'ko', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
