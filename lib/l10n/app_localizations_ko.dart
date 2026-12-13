// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get cancel => '취소';

  @override
  String get save => '저장';

  @override
  String get delete => '삭제';

  @override
  String get close => '닫기';

  @override
  String get retry => '다시 시도';

  @override
  String get join => '참여';

  @override
  String get leave => '나가기';

  @override
  String get accept => '수락';

  @override
  String get decline => '거절';

  @override
  String get create => '만들기';

  @override
  String get block => '차단';

  @override
  String get unblock => '해제';

  @override
  String get copy => '복사';

  @override
  String get report => '신고';

  @override
  String get view => '보기';

  @override
  String get prev => '이전';

  @override
  String get next => '다음';

  @override
  String get start => '시작하기';

  @override
  String get continue_ => '계속';

  @override
  String get openSettings => '설정 열기';

  @override
  String get appTitle => '재난톡';

  @override
  String get appTagline => '인터넷 없이 블루투스로 소통하세요';

  @override
  String get initFailed => '초기화 실패';

  @override
  String get loadSettingsError => '설정을 불러올 수 없습니다';

  @override
  String sosToastTitle(String senderNickname) {
    return '$senderNickname님이 구조 요청을 보냈습니다';
  }

  @override
  String get sosToastSubtitle => '탭하여 긴급 채널로 이동';

  @override
  String get settingsTooltip => '설정';

  @override
  String get chatTab => '채팅';

  @override
  String get peersTab => '주변 사용자';

  @override
  String get createChannelTooltip => '채널 만들기';

  @override
  String get createChannelTitle => '채널 만들기';

  @override
  String get channelNameHint => '채널 이름 입력';

  @override
  String get channelPasswordHint => '비밀번호 (선택)';

  @override
  String get invalidChannelName => '사용할 수 없는 채널 이름입니다';

  @override
  String get channelProtectedWarning =>
      '주변의 누군가가 이 채널을 비밀번호 보호 채널로 알렸습니다. 비밀번호 없이 참여하면 메시지가 암호화되지 않습니다. 비밀번호를 입력하거나 그대로 참여하세요.';

  @override
  String get joinAnyway => '그대로 참여';

  @override
  String get channelProtectedHint => '다른 사용자가 이 채널을 비밀번호 보호 채널로 알리고 있습니다.';

  @override
  String get enterPasswordAction => '비밀번호 입력';

  @override
  String get channelJoinFailed => '채널에 참여하지 못했습니다. 다시 시도해 주세요';

  @override
  String get sosDrawerTitle => 'SOS 구조 요청';

  @override
  String get sosDrawerDescription =>
      '긴급 채널에 구조 요청과 현재 GPS 위치를 전송합니다. 주변 재난톡 사용자에게 즉시 전파됩니다.';

  @override
  String get sosSendButton => 'SOS 전송';

  @override
  String get sosSentWithLocation => 'SOS 구조 요청과 위치를 주변 기기에 전송했습니다';

  @override
  String get sosSentNoLocation => 'SOS 구조 요청을 전송했습니다 (위치 확인 불가)';

  @override
  String get sosNoPeers => '주변에 재난톡 사용자가 없습니다 — 기기가 감지되면 다시 시도해 주세요';

  @override
  String get sosSendFailed => 'SOS 전송 실패 — 잠시 후 다시 시도해 주세요';

  @override
  String get joinedChannelsHeader => '참여 중인 채널';

  @override
  String get discoveredChannelsHeader => '주변에서 발견된 채널';

  @override
  String get dmHeader => 'DM';

  @override
  String get lobbyChannelName => '로비 (공개)';

  @override
  String get emergencyChannelName => '긴급 채널';

  @override
  String get discoveredChannelSubtitle => '근처 사용자가 만든 채널 — 탭하여 참여';

  @override
  String get lobbyChannelSubtitle => '모든 사용자가 참여할 수 있는 공개 채널';

  @override
  String get emergencyChannelSubtitle => '재난 긴급 메시지 채널';

  @override
  String get privateChannelSubtitle => '비공개 채널';

  @override
  String get leaveChannelTitle => '채널 나가기';

  @override
  String get leaveChannelContent => '채널을 나가시겠습니까?';

  @override
  String get channelPasswordTitle => '채널 비밀번호';

  @override
  String get enterPasswordHint => '비밀번호를 입력하세요';

  @override
  String get dmPendingSubtitle => 'DM 요청 · 탭하여 수락 또는 거절';

  @override
  String get dmDeclinedSubtitle => '거절됨 · 탭하여 다시 확인';

  @override
  String get dmAcceptedSubtitle => '1:1 메시지';

  @override
  String get dmConsentQuestion => '이 사용자의 메시지를 받으시겠습니까?';

  @override
  String dmConsentId(String shortId) {
    return 'ID: $shortId';
  }

  @override
  String get dmAcceptFailed => 'DM 수락 실패 · 다시 시도해 주세요';

  @override
  String get emergencyBanner => '이 채널은 재난 긴급 메시지 전용 채널입니다';

  @override
  String get soloModeBanner => '주변에서 재난톡 사용자를 검색 중...';

  @override
  String get emptyMessagesTitle => '메시지가 없습니다';

  @override
  String get emptyMessagesSubtitle => '인터넷 없이 블루투스로 메시지를 보내보세요';

  @override
  String get newMessageLabel => '새 메시지';

  @override
  String get quickMsgHelp => '🆘 도움이 필요합니다';

  @override
  String get quickMsgInjured => '🤕 부상당했습니다';

  @override
  String get quickMsgTrapped => '🔒 갇혔습니다';

  @override
  String get quickMsgMedical => '💊 의료 지원 필요';

  @override
  String get quickMsgLocation => '📍 이곳에 있습니다';

  @override
  String get quickMsgSafe => '✅ 안전합니다';

  @override
  String get messageInputHint => '메시지를 입력하세요...';

  @override
  String get sendMessageTooltip => '메시지 보내기';

  @override
  String get blockUserTitle => '사용자 차단';

  @override
  String blockUserContent(String nickname) {
    return '$nickname님을 차단하시겠습니까?\n차단된 사용자의 메시지는 더 이상 표시되지 않습니다.';
  }

  @override
  String blockedToast(String nickname) {
    return '$nickname님을 차단했습니다';
  }

  @override
  String get dmSessionNotReady => '암호화 세션을 준비하는 중입니다 · 잠시 후 다시 시도해 주세요';

  @override
  String get sendFailed => '전송 실패 — 잠시 후 다시 시도해 주세요';

  @override
  String get locationUnavailable => '위치를 확인할 수 없습니다';

  @override
  String get dateSeparatorToday => '오늘';

  @override
  String get dateSeparatorYesterday => '어제';

  @override
  String dateSeparatorMonthDay(int month, int day) {
    return '$month월 $day일';
  }

  @override
  String get shareLocationLabel => '위치 공유';

  @override
  String get lobbyTitle => '로비';

  @override
  String get emergencyTitle => '긴급 채널';

  @override
  String get connectionErrorTitle => '연결 오류';

  @override
  String get connectionErrorSubtitle => '블루투스 상태를 확인한 뒤 다시 시도해 주세요';

  @override
  String get noPeersTitle => '주변에 사용자가 없습니다';

  @override
  String get noPeersSubtitle => '재난톡을 실행 중인 사용자가 근처에 있으면\n자동으로 연결됩니다';

  @override
  String get bleSearchingSubtitle => '블루투스 검색 중...';

  @override
  String peerCountChip(int count) {
    return '$count명의 사용자가 근처에 있습니다';
  }

  @override
  String get peerStatusLabel => '상태';

  @override
  String get peerConnected => '연결됨';

  @override
  String get peerDisconnected => '연결 끊김';

  @override
  String get signalStrengthLabel => '신호 강도';

  @override
  String get estimatedDistanceLabel => '추정 거리';

  @override
  String get idLabel => 'ID';

  @override
  String get sendDmButton => 'DM 보내기';

  @override
  String get dmStartFailed => 'DM 시작 실패 · 다시 시도해 주세요';

  @override
  String get settingsTitle => '설정';

  @override
  String get appIntroDescription =>
      '인터넷 없이 블루투스만으로 주변 사람들과 긴급 메시지를 주고받는 재난 대비 앱입니다.';

  @override
  String get nicknameSection => '닉네임 변경';

  @override
  String get nicknameLabel => '닉네임';

  @override
  String get nicknameHint => '표시될 이름을 입력하세요';

  @override
  String get nicknameEmpty => '닉네임을 입력해 주세요.';

  @override
  String get nicknameTooLong => '닉네임은 20자 이하로 입력해 주세요.';

  @override
  String get nicknameSaved => '닉네임이 저장되었습니다.';

  @override
  String get nicknameSaveFailed => '닉네임 저장에 실패했습니다 — 잠시 후 다시 시도해 주세요';

  @override
  String get relaySection => '릴레이 설정';

  @override
  String get relayToggleTitle => '메시지 릴레이 참여';

  @override
  String get relayEnabledSubtitle =>
      '내 기기가 주변 사용자의 암호화된 메시지를 전달 중입니다.\n메시지 내용은 해독되지 않습니다.';

  @override
  String get relayDisabledSubtitle => '메시지를 전달하지 않습니다.\n주변 네트워크가 약해질 수 있습니다.';

  @override
  String get relayStatusOn => '켜짐';

  @override
  String get relayStatusOff => '꺼짐';

  @override
  String get settingsLoadFailed => '설정을 불러오지 못했습니다.';

  @override
  String get myInfoSection => '내 정보';

  @override
  String get peerIdLabel => '피어 ID';

  @override
  String get copyTooltip => '복사';

  @override
  String get peerIdCopied => '피어 ID가 클립보드에 복사되었습니다.';

  @override
  String get bleStatusLabel => 'BLE 상태';

  @override
  String connectedPeersCount(int count) {
    return '연결된 피어: $count명';
  }

  @override
  String get appInfoSection => '앱 정보';

  @override
  String get versionLabel => '버전';

  @override
  String get privacyPolicyLabel => '개인정보 처리방침';

  @override
  String get termsLabel => '이용약관';

  @override
  String get communityGuidelinesLabel => '커뮤니티 가이드라인';

  @override
  String get safetySection => '안전';

  @override
  String get blockedUsersLabel => '차단 사용자 관리';

  @override
  String get exportReportsLabel => '신고 내역 내보내기';

  @override
  String get exportReportsSubtitle => '신고 내역을 개발자에게 이메일로 전송합니다';

  @override
  String get dataSection => '데이터 관리';

  @override
  String get exportDataLabel => '내 데이터 내보내기';

  @override
  String get dangerZoneSection => '위험 영역';

  @override
  String get deleteAllDataLabel => '모든 데이터 삭제';

  @override
  String get deleteAllDataSubtitle => '닉네임, 키, 메시지가 모두 영구 삭제됩니다';

  @override
  String get deleteAllDataDialogTitle => '모든 데이터 삭제';

  @override
  String get deleteAllDataDialogContent =>
      '닉네임, 피어 ID, 암호화 키, 메시지 등 모든 데이터가 삭제됩니다.\n이 작업은 되돌릴 수 없습니다.';

  @override
  String get dataDeletedToast => '채팅 데이터가 삭제되었습니다. 앱을 재시작해 주세요.';

  @override
  String get noDataToExport => '내보낼 데이터가 없습니다.';

  @override
  String messagesCopied(int count) {
    return '$count개 메시지가 클립보드에 복사되었습니다.';
  }

  @override
  String get noReports => '신고 내역이 없습니다.';

  @override
  String reportsCopied(int count) {
    return '$count건의 신고 내역이 클립보드에 복사되었습니다.\ncontact@example.com으로 보내주세요.';
  }

  @override
  String get languageSection => '언어 설정';

  @override
  String get languageLabel => '언어';

  @override
  String get languageKorean => '한국어';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSystem => '시스템 언어';

  @override
  String get onboardingFeatureNoInternetTitle => '인터넷 불필요';

  @override
  String get onboardingFeatureNoInternetDesc => '전파·인터넷이 끊겨도 사용 가능합니다';

  @override
  String get onboardingFeatureE2ETitle => '종단간 암호화';

  @override
  String get onboardingFeatureE2EDesc => '메시지는 Noise XX 프로토콜로 암호화됩니다';

  @override
  String get onboardingFeatureMeshTitle => '메시 네트워크';

  @override
  String get onboardingFeatureMeshDesc => '릴레이를 통해 도달 거리를 확장합니다';

  @override
  String get onboardingSetNicknameTitle => '닉네임을 설정해 주세요';

  @override
  String get onboardingSetNicknameDesc =>
      '채팅 화면에서 다른 사용자에게 표시될 이름입니다.\n나중에 설정에서 변경할 수 있습니다.';

  @override
  String get nicknameExampleHint => '예: 홍길동';

  @override
  String get nicknameMaxLengthHint => '최대 20자, 공백 불포함 권장';

  @override
  String get onboardingTermsTitle => '약관에 동의해 주세요';

  @override
  String get onboardingTermsDesc => '재난톡 사용을 위해 아래 약관에 모두 동의해 주세요.';

  @override
  String get agreeAll => '전체 동의';

  @override
  String get agreeTerms => '이용약관 (필수)';

  @override
  String get agreePrivacy => '개인정보 처리방침 (필수)';

  @override
  String get agreeGuidelines => '커뮤니티 가이드라인 (필수)';

  @override
  String get mustAgreeAll => '모든 항목에 동의해야 시작할 수 있습니다.';

  @override
  String get permissionHeader => '앱 사용을 위해 권한이 필요합니다';

  @override
  String get permissionSubtitle => '블루투스 권한이 필요합니다';

  @override
  String get permissionDescription =>
      '재난톡은 인터넷 없이 블루투스 메시 네트워크를 통해 주변 사람들과 긴급 메시지를 주고받습니다.\n\n지진, 홍수, 정전 등 재난 상황에서 인터넷이 끊겨도 최대 수백 미터 반경의 사람들과 통신할 수 있습니다.';

  @override
  String get permBtScan => '블루투스 검색';

  @override
  String get permBtScanDesc => '주변 기기를 탐색합니다';

  @override
  String get permBtAdvertise => '블루투스 광고';

  @override
  String get permBtAdvertiseDesc => '내 기기를 다른 사람에게 알립니다';

  @override
  String get permBtConnect => '블루투스 연결';

  @override
  String get permBtConnectDesc => '주변 기기와 통신합니다';

  @override
  String get permNotification => '알림';

  @override
  String get permNotificationDesc => '백그라운드 메시 연결 유지 알림 (Android 13+)';

  @override
  String get permDeniedError => '블루투스 권한이 거부되었습니다.\n설정에서 직접 권한을 허용해 주세요.';

  @override
  String get blockedUsersTitle => '차단 사용자 관리';

  @override
  String get noBlockedUsersTitle => '차단된 사용자가 없습니다';

  @override
  String get noBlockedUsersSubtitle => '차단한 사용자가 있으면 여기에 표시됩니다';

  @override
  String get unblockTitle => '차단 해제';

  @override
  String unblockContent(String nickname) {
    return '$nickname님의 차단을 해제하시겠습니까?';
  }

  @override
  String get swipeToUnblockHint => '← 왼쪽으로 밀어 해제';

  @override
  String get privacyPolicyTitle => '개인정보 처리방침';

  @override
  String get termsTitle => '이용약관';

  @override
  String get guidelinesTitle => '커뮤니티 가이드라인';

  @override
  String get legalFallbackTitle => '법적 고지';

  @override
  String get reportDialogTitle => '메시지 신고';

  @override
  String reportDialogSubtitle(String nickname) {
    return '$nickname님의 메시지를 신고합니다';
  }

  @override
  String get reportReasonHint => '신고 사유를 선택해주세요';

  @override
  String get copyOption => '복사';

  @override
  String get reportOption => '신고';

  @override
  String get blockOption => '차단하기';

  @override
  String get copiedToast => '복사되었습니다';

  @override
  String get deliverySending => '전송 중';

  @override
  String get deliverySent => '전송됨';

  @override
  String get deliveryDelivered => '전달됨';

  @override
  String get deliveryRead => '읽음';

  @override
  String get deliveryFailed => '전송 실패';

  @override
  String get deliveryPartial => '일부 전달됨';

  @override
  String bleStatusSemantic(String text) {
    return '블루투스 상태: $text';
  }

  @override
  String get enableBluetooth => '설정에서 블루투스를 켜세요';

  @override
  String peersConnectedCount(int count) {
    return '$count명 연결됨';
  }

  @override
  String get bleStatusSearching => '검색 중...';

  @override
  String get bleStatusOff => '블루투스 꺼짐';

  @override
  String get bleStatusPermRequired => '권한 필요';

  @override
  String get bleStatusUnsupported => '지원 안 됨';

  @override
  String get bleStatusInitializing => '초기화 중...';

  @override
  String get bleStatusIdle => '대기 중';

  @override
  String get bleStatusError => '블루투스 오류';

  @override
  String get bleStatusErrorShort => '오류';

  @override
  String get signalVeryStrong => '신호 매우 강함';

  @override
  String get signalStrong => '신호 강함';

  @override
  String get signalMedium => '신호 보통';

  @override
  String get signalWeak => '신호 약함';

  @override
  String get signalVeryWeak => '신호 매우 약함';

  @override
  String peerSemantic(String nickname, String status) {
    return '$nickname, $status';
  }

  @override
  String peerSemanticWithSignal(String nickname, String status, String signal) {
    return '$nickname, $status, 신호 $signal';
  }

  @override
  String get closeBarrierLabel => '닫기';

  @override
  String profileSemanticLabel(String nickname) {
    return '$nickname 프로필';
  }

  @override
  String get noChannelsTitle => '채널이 없습니다';

  @override
  String get noChannelsSubtitle => '+ 버튼을 눌러 채널을 만들어 보세요';

  @override
  String get reportSubmitted => '신고가 접수되었습니다.';

  @override
  String get saveFailed => '설정 저장에 실패했습니다 — 잠시 후 다시 시도해 주세요';

  @override
  String get dataDeleteFailed => '데이터를 모두 삭제하지 못했습니다. 다시 시도해 주세요';

  @override
  String get defaultNickname => '재난톡 사용자';

  @override
  String get reportTypeProfanity => '욕설';

  @override
  String get reportTypeSpam => '스팸';

  @override
  String get reportTypeThreat => '위협';

  @override
  String get reportTypeIllegal => '불법 콘텐츠';

  @override
  String get reportTypeOther => '기타';

  @override
  String peerJoined(String nickname) {
    return '$nickname님이 참여했습니다';
  }

  @override
  String peerLeft(String nickname) {
    return '$nickname님이 나갔습니다';
  }

  @override
  String get reportFailed => '신고를 저장하지 못했습니다 — 잠시 후 다시 시도해 주세요';

  @override
  String get exportFailed => '데이터를 내보내지 못했습니다 — 잠시 후 다시 시도해 주세요';

  @override
  String get messageOptionsAction => '메시지 옵션 열기';

  @override
  String get openInMaps => '지도에서 열기';

  @override
  String get mapsOpenFailed => '지도 앱을 열 수 없습니다';

  @override
  String get emergencyToolsTitle => '긴급 도구';

  @override
  String get text119Action => '119에 문자 신고';

  @override
  String get text119Description =>
      '내 위치가 담긴 신고 문자를 문자 앱에서 엽니다. 주변에 재난톡 사용자가 없어도 되지만 이동통신 신호가 필요합니다.';

  @override
  String get text119Failed => '문자 앱을 열 수 없습니다. 119에 전화해 주세요.';

  @override
  String get findMeAction => '구조 신호 켜기';

  @override
  String get findMeDescription => '큰 사이렌 소리와 화면 깜빡임으로 구조대에게 내 위치를 알립니다.';

  @override
  String get findMeActiveTitle => '구조 신호 작동 중';

  @override
  String get findMeVolumeHint => '사이렌은 기기 음량으로 재생됩니다. 음량 버튼으로 크게 올려 주세요.';

  @override
  String get findMeStop => '정지';

  @override
  String get call119Action => '119에 전화';

  @override
  String get call119Failed => '이 기기에서는 전화를 걸 수 없습니다.';

  @override
  String get findMeVolumeHintAndroid =>
      '사이렌은 알람 음량으로 재생됩니다. 소리가 작으면 소리 설정에서 알람 음량을 올려 주세요.';

  @override
  String get sosDisplayLabel => '[SOS] 구조 요청';

  @override
  String get sosDisplayNoLocation => '[SOS] 구조 요청 (위치 확인 불가)';

  @override
  String get locationDisplayLabel => '📍 내 위치';
}
