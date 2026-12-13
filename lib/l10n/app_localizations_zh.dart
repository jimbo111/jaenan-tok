// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get cancel => '取消';

  @override
  String get save => '保存';

  @override
  String get delete => '删除';

  @override
  String get close => '关闭';

  @override
  String get retry => '重试';

  @override
  String get join => '加入';

  @override
  String get leave => '退出';

  @override
  String get accept => '接受';

  @override
  String get decline => '拒绝';

  @override
  String get create => '创建';

  @override
  String get block => '屏蔽';

  @override
  String get unblock => '取消屏蔽';

  @override
  String get copy => '复制';

  @override
  String get report => '举报';

  @override
  String get view => '查看';

  @override
  String get prev => '返回';

  @override
  String get next => '下一步';

  @override
  String get start => '开始';

  @override
  String get continue_ => '继续';

  @override
  String get openSettings => '打开设置';

  @override
  String get appTitle => '재난톡';

  @override
  String get appTagline => '无需网络，蓝牙通信';

  @override
  String get initFailed => '初始化失败';

  @override
  String get loadSettingsError => '无法加载设置';

  @override
  String sosToastTitle(String senderNickname) {
    return '$senderNickname发送了求救请求';
  }

  @override
  String get sosToastSubtitle => '点击前往紧急频道';

  @override
  String get settingsTooltip => '设置';

  @override
  String get chatTab => '频道';

  @override
  String get peersTab => '附近用户';

  @override
  String get createChannelTooltip => '创建频道';

  @override
  String get createChannelTitle => '创建频道';

  @override
  String get channelNameHint => '输入频道名称';

  @override
  String get channelPasswordHint => '密码（可选）';

  @override
  String get invalidChannelName => '无效的频道名称';

  @override
  String get channelProtectedWarning =>
      '附近有人将此频道标记为受密码保护。不输入密码加入时，您的消息不会被加密。请输入密码，或直接加入。';

  @override
  String get joinAnyway => '仍然加入';

  @override
  String get channelProtectedHint => '其他用户将此频道标记为受密码保护。';

  @override
  String get enterPasswordAction => '输入密码';

  @override
  String get channelJoinFailed => '无法加入频道，请重试';

  @override
  String get sosDrawerTitle => 'SOS救援请求';

  @override
  String get sosDrawerDescription => '向紧急频道发送救援请求和当前GPS位置，立即向附近用户广播。';

  @override
  String get sosSendButton => '发送SOS';

  @override
  String get sosSentWithLocation => 'SOS救援请求和位置已发送至附近设备';

  @override
  String get sosSentNoLocation => 'SOS救援请求已发送（无法获取位置）';

  @override
  String get sosNoPeers => '附近没有用户——检测到设备后请重试';

  @override
  String get sosSendFailed => 'SOS发送失败——请稍后重试';

  @override
  String get joinedChannelsHeader => '已加入频道';

  @override
  String get discoveredChannelsHeader => '附近发现的频道';

  @override
  String get dmHeader => '私信';

  @override
  String get lobbyChannelName => '大厅（公开）';

  @override
  String get emergencyChannelName => '紧急频道';

  @override
  String get discoveredChannelSubtitle => '附近用户创建的频道——点击加入';

  @override
  String get lobbyChannelSubtitle => '所有用户均可加入的公开频道';

  @override
  String get emergencyChannelSubtitle => '灾难紧急消息频道';

  @override
  String get privateChannelSubtitle => '私密频道';

  @override
  String get leaveChannelTitle => '退出频道';

  @override
  String get leaveChannelContent => '确定要退出此频道吗？';

  @override
  String get channelPasswordTitle => '频道密码';

  @override
  String get enterPasswordHint => '输入密码';

  @override
  String get dmPendingSubtitle => '私信请求 · 点击接受或拒绝';

  @override
  String get dmDeclinedSubtitle => '已拒绝 · 点击重新查看';

  @override
  String get dmAcceptedSubtitle => '私信';

  @override
  String get dmConsentQuestion => '是否接收此用户的消息？';

  @override
  String dmConsentId(String shortId) {
    return 'ID: $shortId';
  }

  @override
  String get dmAcceptFailed => '私信接受失败 · 请重试';

  @override
  String get emergencyBanner => '此频道专用于灾难紧急消息';

  @override
  String get soloModeBanner => '正在搜索附近用户...';

  @override
  String get emptyMessagesTitle => '暂无消息';

  @override
  String get emptyMessagesSubtitle => '通过蓝牙发送消息，无需网络';

  @override
  String get newMessageLabel => '新消息';

  @override
  String get quickMsgHelp => '🆘 我需要帮助';

  @override
  String get quickMsgInjured => '🤕 我受伤了';

  @override
  String get quickMsgTrapped => '🔒 我被困了';

  @override
  String get quickMsgMedical => '💊 需要医疗援助';

  @override
  String get quickMsgLocation => '📍 我在这里';

  @override
  String get quickMsgSafe => '✅ 我很安全';

  @override
  String get messageInputHint => '输入消息...';

  @override
  String get sendMessageTooltip => '发送消息';

  @override
  String get blockUserTitle => '屏蔽用户';

  @override
  String blockUserContent(String nickname) {
    return '屏蔽$nickname？\n您将不再看到此用户的消息。';
  }

  @override
  String blockedToast(String nickname) {
    return '已屏蔽$nickname';
  }

  @override
  String get dmSessionNotReady => '正在准备加密会话 · 请稍后重试';

  @override
  String get sendFailed => '发送失败——请稍后重试';

  @override
  String get locationUnavailable => '无法获取位置';

  @override
  String get dateSeparatorToday => '今天';

  @override
  String get dateSeparatorYesterday => '昨天';

  @override
  String dateSeparatorMonthDay(int month, int day) {
    return '$month月$day日';
  }

  @override
  String get shareLocationLabel => '分享位置';

  @override
  String get lobbyTitle => '大厅';

  @override
  String get emergencyTitle => '紧急';

  @override
  String get connectionErrorTitle => '连接错误';

  @override
  String get connectionErrorSubtitle => '请检查蓝牙后重试';

  @override
  String get noPeersTitle => '附近没有用户';

  @override
  String get noPeersSubtitle => '附近正在运行此应用的用户\n将自动连接';

  @override
  String get bleSearchingSubtitle => '正在通过蓝牙搜索...';

  @override
  String peerCountChip(int count) {
    return '$count位用户在附近';
  }

  @override
  String get peerStatusLabel => '状态';

  @override
  String get peerConnected => '已连接';

  @override
  String get peerDisconnected => '已断开';

  @override
  String get signalStrengthLabel => '信号强度';

  @override
  String get estimatedDistanceLabel => '估计距离';

  @override
  String get idLabel => 'ID';

  @override
  String get sendDmButton => '发送私信';

  @override
  String get dmStartFailed => '启动私信失败 · 请重试';

  @override
  String get settingsTitle => '设置';

  @override
  String get appIntroDescription => '一款无需网络，仅通过蓝牙与附近人交换紧急消息的防灾应用。';

  @override
  String get nicknameSection => '修改昵称';

  @override
  String get nicknameLabel => '昵称';

  @override
  String get nicknameHint => '输入显示名称';

  @override
  String get nicknameEmpty => '请输入昵称。';

  @override
  String get nicknameTooLong => '昵称不能超过20个字符。';

  @override
  String get nicknameSaved => '昵称已保存。';

  @override
  String get nicknameSaveFailed => '保存昵称失败——请稍后重试';

  @override
  String get relaySection => '中继设置';

  @override
  String get relayToggleTitle => '参与消息中继';

  @override
  String get relayEnabledSubtitle => '我的设备正在转发附近用户的加密消息。\n消息内容不会被解密。';

  @override
  String get relayDisabledSubtitle => '不转发消息。\n附近网络可能会变弱。';

  @override
  String get relayStatusOn => '开';

  @override
  String get relayStatusOff => '关';

  @override
  String get settingsLoadFailed => '无法加载设置。';

  @override
  String get myInfoSection => '我的信息';

  @override
  String get peerIdLabel => '节点ID';

  @override
  String get copyTooltip => '复制';

  @override
  String get peerIdCopied => '节点ID已复制到剪贴板。';

  @override
  String get bleStatusLabel => 'BLE状态';

  @override
  String connectedPeersCount(int count) {
    return '已连接节点: $count';
  }

  @override
  String get appInfoSection => '应用信息';

  @override
  String get versionLabel => '版本';

  @override
  String get privacyPolicyLabel => '隐私政策';

  @override
  String get termsLabel => '服务条款';

  @override
  String get communityGuidelinesLabel => '社区准则';

  @override
  String get safetySection => '安全';

  @override
  String get blockedUsersLabel => '管理屏蔽用户';

  @override
  String get exportReportsLabel => '导出举报记录';

  @override
  String get exportReportsSubtitle => '通过电子邮件向开发者发送举报记录';

  @override
  String get dataSection => '数据管理';

  @override
  String get exportDataLabel => '导出我的数据';

  @override
  String get dangerZoneSection => '危险区域';

  @override
  String get deleteAllDataLabel => '删除所有数据';

  @override
  String get deleteAllDataSubtitle => '昵称、密钥和消息将被永久删除';

  @override
  String get deleteAllDataDialogTitle => '删除所有数据';

  @override
  String get deleteAllDataDialogContent =>
      '包括昵称、节点ID、加密密钥和消息在内的所有数据将被删除。\n此操作无法撤销。';

  @override
  String get dataDeletedToast => '聊天数据已删除。请重启应用。';

  @override
  String get noDataToExport => '没有可导出的数据。';

  @override
  String messagesCopied(int count) {
    return '$count条消息已复制到剪贴板。';
  }

  @override
  String get noReports => '没有举报记录。';

  @override
  String reportsCopied(int count) {
    return '$count条举报记录已复制到剪贴板。\n请发送至contact@example.com。';
  }

  @override
  String get languageSection => '语言';

  @override
  String get languageLabel => '语言';

  @override
  String get languageKorean => '한국어';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSystem => '系统语言';

  @override
  String get onboardingFeatureNoInternetTitle => '无需网络';

  @override
  String get onboardingFeatureNoInternetDesc => '即使没有信号或网络也可使用';

  @override
  String get onboardingFeatureE2ETitle => '端到端加密';

  @override
  String get onboardingFeatureE2EDesc => '消息使用Noise XX协议加密';

  @override
  String get onboardingFeatureMeshTitle => '网状网络';

  @override
  String get onboardingFeatureMeshDesc => '通过中继扩大覆盖范围';

  @override
  String get onboardingSetNicknameTitle => '设置昵称';

  @override
  String get onboardingSetNicknameDesc => '此名称将显示给聊天中的其他用户。\n您可以在设置中更改。';

  @override
  String get nicknameExampleHint => '例: 张三';

  @override
  String get nicknameMaxLengthHint => '最多20个字符，建议不含空格';

  @override
  String get onboardingTermsTitle => '请同意条款';

  @override
  String get onboardingTermsDesc => '请同意以下所有条款以使用此应用。';

  @override
  String get agreeAll => '全部同意';

  @override
  String get agreeTerms => '服务条款（必须）';

  @override
  String get agreePrivacy => '隐私政策（必须）';

  @override
  String get agreeGuidelines => '社区准则（必须）';

  @override
  String get mustAgreeAll => '您必须同意所有条款才能开始。';

  @override
  String get permissionHeader => '需要权限';

  @override
  String get permissionSubtitle => '需要蓝牙权限';

  @override
  String get permissionDescription =>
      '此应用通过蓝牙网状网络与附近的人交换紧急消息，无需网络。\n\n即使在地震、洪水或停电等灾难中，也可以与数百米内的人通信。';

  @override
  String get permBtScan => '蓝牙扫描';

  @override
  String get permBtScanDesc => '发现附近设备';

  @override
  String get permBtAdvertise => '蓝牙广播';

  @override
  String get permBtAdvertiseDesc => '向他人广播您的设备';

  @override
  String get permBtConnect => '蓝牙连接';

  @override
  String get permBtConnectDesc => '与附近设备通信';

  @override
  String get permNotification => '通知';

  @override
  String get permNotificationDesc => '后台网状连接维持通知（Android 13+）';

  @override
  String get permDeniedError => '蓝牙权限被拒绝。\n请在设置中手动允许权限。';

  @override
  String get blockedUsersTitle => '屏蔽用户管理';

  @override
  String get noBlockedUsersTitle => '没有屏蔽的用户';

  @override
  String get noBlockedUsersSubtitle => '屏蔽的用户将显示在这里';

  @override
  String get unblockTitle => '取消屏蔽';

  @override
  String unblockContent(String nickname) {
    return '取消对$nickname的屏蔽？';
  }

  @override
  String get swipeToUnblockHint => '← 向左滑动以取消屏蔽';

  @override
  String get privacyPolicyTitle => '隐私政策';

  @override
  String get termsTitle => '服务条款';

  @override
  String get guidelinesTitle => '社区准则';

  @override
  String get legalFallbackTitle => '法律公告';

  @override
  String get reportDialogTitle => '举报消息';

  @override
  String reportDialogSubtitle(String nickname) {
    return '举报来自$nickname的消息';
  }

  @override
  String get reportReasonHint => '请选择举报原因';

  @override
  String get copyOption => '复制';

  @override
  String get reportOption => '举报';

  @override
  String get blockOption => '屏蔽';

  @override
  String get copiedToast => '已复制';

  @override
  String get deliverySending => '发送中';

  @override
  String get deliverySent => '已发送';

  @override
  String get deliveryDelivered => '已送达';

  @override
  String get deliveryRead => '已读';

  @override
  String get deliveryFailed => '发送失败';

  @override
  String get deliveryPartial => '部分送达';

  @override
  String bleStatusSemantic(String text) {
    return '蓝牙状态: $text';
  }

  @override
  String get enableBluetooth => '请在设置中开启蓝牙';

  @override
  String peersConnectedCount(int count) {
    return '$count人已连接';
  }

  @override
  String get bleStatusSearching => '搜索中...';

  @override
  String get bleStatusOff => '蓝牙已关闭';

  @override
  String get bleStatusPermRequired => '需要权限';

  @override
  String get bleStatusUnsupported => '不支持';

  @override
  String get bleStatusInitializing => '初始化中...';

  @override
  String get bleStatusIdle => '空闲';

  @override
  String get bleStatusError => '蓝牙错误';

  @override
  String get bleStatusErrorShort => '错误';

  @override
  String get signalVeryStrong => '信号非常强';

  @override
  String get signalStrong => '信号强';

  @override
  String get signalMedium => '信号中等';

  @override
  String get signalWeak => '信号弱';

  @override
  String get signalVeryWeak => '信号非常弱';

  @override
  String peerSemantic(String nickname, String status) {
    return '$nickname，$status';
  }

  @override
  String peerSemanticWithSignal(String nickname, String status, String signal) {
    return '$nickname，$status，信号$signal';
  }

  @override
  String get closeBarrierLabel => '关闭';

  @override
  String profileSemanticLabel(String nickname) {
    return '$nickname的个人资料';
  }

  @override
  String get noChannelsTitle => '暂无频道';

  @override
  String get noChannelsSubtitle => '点击+创建频道';

  @override
  String get reportSubmitted => '举报已提交。';

  @override
  String get saveFailed => '保存设置失败——请稍后重试';

  @override
  String get dataDeleteFailed => '无法删除全部数据，请重试';

  @override
  String get defaultNickname => '匿名用户';

  @override
  String get reportTypeProfanity => '脏话';

  @override
  String get reportTypeSpam => '垃圾信息';

  @override
  String get reportTypeThreat => '威胁';

  @override
  String get reportTypeIllegal => '违法内容';

  @override
  String get reportTypeOther => '其他';

  @override
  String peerJoined(String nickname) {
    return '$nickname 已加入';
  }

  @override
  String peerLeft(String nickname) {
    return '$nickname 已离开';
  }

  @override
  String get reportFailed => '无法保存举报——请稍后重试';

  @override
  String get exportFailed => '无法导出数据——请稍后重试';

  @override
  String get messageOptionsAction => '打开消息选项';

  @override
  String get openInMaps => '在地图中打开';

  @override
  String get mapsOpenFailed => '无法打开地图应用';

  @override
  String get emergencyToolsTitle => '紧急工具';

  @override
  String get text119Action => '发短信给119';

  @override
  String get text119Description =>
      '在短信应用中打开发给韩国119的求救短信，其中包含您的位置。附近没有用户也可使用，但需要手机信号。';

  @override
  String get text119Failed => '无法打开短信应用。请直接拨打119。';

  @override
  String get findMeAction => '开启求救信号';

  @override
  String get findMeDescription => '通过响亮的警报声和屏幕闪烁，让救援人员找到您。';

  @override
  String get findMeActiveTitle => '求救信号已开启';

  @override
  String get findMeVolumeHint => '警报声按设备音量播放。请用音量键调大音量。';

  @override
  String get findMeStop => '停止';

  @override
  String get call119Action => '拨打119';

  @override
  String get call119Failed => '此设备无法拨打电话。';

  @override
  String get findMeVolumeHintAndroid => '警报声按闹钟音量播放。如果声音太小，请在声音设置中调高闹钟音量。';

  @override
  String get sosDisplayLabel => 'SOS · 求救';

  @override
  String get sosDisplayNoLocation => 'SOS · 求救（无法获取位置）';

  @override
  String get locationDisplayLabel => '📍 我的位置';
}
