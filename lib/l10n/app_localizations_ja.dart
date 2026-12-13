// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get cancel => 'キャンセル';

  @override
  String get save => '保存';

  @override
  String get delete => '削除';

  @override
  String get close => '閉じる';

  @override
  String get retry => '再試行';

  @override
  String get join => '参加';

  @override
  String get leave => '退出';

  @override
  String get accept => '承諾';

  @override
  String get decline => '拒否';

  @override
  String get create => '作成';

  @override
  String get block => 'ブロック';

  @override
  String get unblock => '解除';

  @override
  String get copy => 'コピー';

  @override
  String get report => '通報';

  @override
  String get view => '表示';

  @override
  String get prev => '戻る';

  @override
  String get next => '次へ';

  @override
  String get start => 'はじめる';

  @override
  String get continue_ => '続ける';

  @override
  String get openSettings => '設定を開く';

  @override
  String get appTitle => '재난톡';

  @override
  String get appTagline => 'インターネットなしでBluetoothで通信';

  @override
  String get initFailed => '初期化失敗';

  @override
  String get loadSettingsError => '設定を読み込めません';

  @override
  String sosToastTitle(String senderNickname) {
    return '$senderNicknameが救助要請を送信しました';
  }

  @override
  String get sosToastSubtitle => 'タップして緊急チャンネルへ移動';

  @override
  String get settingsTooltip => '設定';

  @override
  String get chatTab => 'チャンネル';

  @override
  String get peersTab => '近くのユーザー';

  @override
  String get createChannelTooltip => 'チャンネル作成';

  @override
  String get createChannelTitle => 'チャンネル作成';

  @override
  String get channelNameHint => 'チャンネル名を入力';

  @override
  String get channelPasswordHint => 'パスワード（任意）';

  @override
  String get invalidChannelName => '使用できないチャンネル名です';

  @override
  String get channelProtectedWarning =>
      '近くの誰かがこのチャンネルをパスワード保護付きとして通知しました。パスワードなしで参加すると、メッセージは暗号化されません。パスワードを入力するか、そのまま参加してください。';

  @override
  String get joinAnyway => 'そのまま参加';

  @override
  String get channelProtectedHint => '他のユーザーがこのチャンネルをパスワード保護付きとして通知しています。';

  @override
  String get enterPasswordAction => 'パスワードを入力';

  @override
  String get channelJoinFailed => 'チャンネルに参加できませんでした。もう一度お試しください';

  @override
  String get sosDrawerTitle => 'SOS救助要請';

  @override
  String get sosDrawerDescription => '緊急チャンネルに救助要請と現在地を送信します。近くのユーザーに即座に伝わります。';

  @override
  String get sosSendButton => 'SOS送信';

  @override
  String get sosSentWithLocation => 'SOS救助要請と位置情報を近くの端末に送信しました';

  @override
  String get sosSentNoLocation => 'SOS救助要請を送信しました（位置情報取得不可）';

  @override
  String get sosNoPeers => '近くにユーザーがいません — デバイスが検出されたら再試行してください';

  @override
  String get sosSendFailed => 'SOS送信失敗 — しばらくしてから再試行してください';

  @override
  String get joinedChannelsHeader => '参加中のチャンネル';

  @override
  String get discoveredChannelsHeader => '近くで見つかったチャンネル';

  @override
  String get dmHeader => 'DM';

  @override
  String get lobbyChannelName => 'ロビー（公開）';

  @override
  String get emergencyChannelName => '緊急チャンネル';

  @override
  String get discoveredChannelSubtitle => '近くのユーザーが作成したチャンネル — タップして参加';

  @override
  String get lobbyChannelSubtitle => 'すべてのユーザーが参加できる公開チャンネル';

  @override
  String get emergencyChannelSubtitle => '災害緊急メッセージチャンネル';

  @override
  String get privateChannelSubtitle => 'プライベートチャンネル';

  @override
  String get leaveChannelTitle => 'チャンネルを退出';

  @override
  String get leaveChannelContent => 'このチャンネルを退出しますか？';

  @override
  String get channelPasswordTitle => 'チャンネルパスワード';

  @override
  String get enterPasswordHint => 'パスワードを入力';

  @override
  String get dmPendingSubtitle => 'DMリクエスト · タップして承諾か拒否';

  @override
  String get dmDeclinedSubtitle => '拒否済み · タップして再確認';

  @override
  String get dmAcceptedSubtitle => 'ダイレクトメッセージ';

  @override
  String get dmConsentQuestion => 'このユーザーからのメッセージを受け取りますか？';

  @override
  String dmConsentId(String shortId) {
    return 'ID: $shortId';
  }

  @override
  String get dmAcceptFailed => 'DM承諾失敗 · 再試行してください';

  @override
  String get emergencyBanner => 'このチャンネルは災害緊急メッセージ専用です';

  @override
  String get soloModeBanner => '近くのユーザーを検索中...';

  @override
  String get emptyMessagesTitle => 'メッセージがありません';

  @override
  String get emptyMessagesSubtitle => 'インターネットなしでBluetoothでメッセージを送りましょう';

  @override
  String get newMessageLabel => '新着メッセージ';

  @override
  String get quickMsgHelp => '🆘 助けてください';

  @override
  String get quickMsgInjured => '🤕 けがをしています';

  @override
  String get quickMsgTrapped => '🔒 閉じ込められています';

  @override
  String get quickMsgMedical => '💊 医療支援が必要です';

  @override
  String get quickMsgLocation => '📍 ここにいます';

  @override
  String get quickMsgSafe => '✅ 安全です';

  @override
  String get messageInputHint => 'メッセージを入力...';

  @override
  String get sendMessageTooltip => 'メッセージを送信';

  @override
  String get blockUserTitle => 'ユーザーをブロック';

  @override
  String blockUserContent(String nickname) {
    return '$nicknameをブロックしますか？\nこのユーザーのメッセージは表示されなくなります。';
  }

  @override
  String blockedToast(String nickname) {
    return '$nicknameをブロックしました';
  }

  @override
  String get dmSessionNotReady => '暗号化セッションを準備中です · しばらくしてから再試行してください';

  @override
  String get sendFailed => '送信失敗 — しばらくしてから再試行してください';

  @override
  String get locationUnavailable => '位置情報を取得できません';

  @override
  String get dateSeparatorToday => '今日';

  @override
  String get dateSeparatorYesterday => '昨日';

  @override
  String dateSeparatorMonthDay(int month, int day) {
    return '$month月$day日';
  }

  @override
  String get shareLocationLabel => '位置情報を共有';

  @override
  String get lobbyTitle => 'ロビー';

  @override
  String get emergencyTitle => '緊急';

  @override
  String get connectionErrorTitle => '接続エラー';

  @override
  String get connectionErrorSubtitle => 'Bluetoothの状態を確認して再試行してください';

  @override
  String get noPeersTitle => '近くにユーザーがいません';

  @override
  String get noPeersSubtitle => 'このアプリを実行中のユーザーが近くにいると\n自動的に接続されます';

  @override
  String get bleSearchingSubtitle => 'Bluetoothで検索中...';

  @override
  String peerCountChip(int count) {
    return '$count人のユーザーが近くにいます';
  }

  @override
  String get peerStatusLabel => 'ステータス';

  @override
  String get peerConnected => '接続済み';

  @override
  String get peerDisconnected => '切断済み';

  @override
  String get signalStrengthLabel => '信号強度';

  @override
  String get estimatedDistanceLabel => '推定距離';

  @override
  String get idLabel => 'ID';

  @override
  String get sendDmButton => 'DMを送る';

  @override
  String get dmStartFailed => 'DM開始失敗 · 再試行してください';

  @override
  String get settingsTitle => '設定';

  @override
  String get appIntroDescription =>
      'インターネットなしでBluetoothだけで近くの人々と緊急メッセージをやり取りする防災アプリです。';

  @override
  String get nicknameSection => 'ニックネーム変更';

  @override
  String get nicknameLabel => 'ニックネーム';

  @override
  String get nicknameHint => '表示される名前を入力してください';

  @override
  String get nicknameEmpty => 'ニックネームを入力してください。';

  @override
  String get nicknameTooLong => 'ニックネームは20文字以内で入力してください。';

  @override
  String get nicknameSaved => 'ニックネームが保存されました。';

  @override
  String get nicknameSaveFailed => 'ニックネームの保存に失敗しました — しばらくしてから再試行してください';

  @override
  String get relaySection => 'リレー設定';

  @override
  String get relayToggleTitle => 'メッセージリレーに参加';

  @override
  String get relayEnabledSubtitle =>
      '自分のデバイスが近くのユーザーの暗号化されたメッセージを転送中です。\nメッセージの内容は解読されません。';

  @override
  String get relayDisabledSubtitle => 'メッセージを転送しません。\n近くのネットワークが弱くなる可能性があります。';

  @override
  String get relayStatusOn => 'ON';

  @override
  String get relayStatusOff => 'OFF';

  @override
  String get settingsLoadFailed => '設定を読み込めませんでした。';

  @override
  String get myInfoSection => '自分の情報';

  @override
  String get peerIdLabel => 'ピアID';

  @override
  String get copyTooltip => 'コピー';

  @override
  String get peerIdCopied => 'ピアIDがクリップボードにコピーされました。';

  @override
  String get bleStatusLabel => 'BLEステータス';

  @override
  String connectedPeersCount(int count) {
    return '接続済みピア: $count人';
  }

  @override
  String get appInfoSection => 'アプリ情報';

  @override
  String get versionLabel => 'バージョン';

  @override
  String get privacyPolicyLabel => 'プライバシーポリシー';

  @override
  String get termsLabel => '利用規約';

  @override
  String get communityGuidelinesLabel => 'コミュニティガイドライン';

  @override
  String get safetySection => '安全';

  @override
  String get blockedUsersLabel => 'ブロックユーザー管理';

  @override
  String get exportReportsLabel => '申告履歴のエクスポート';

  @override
  String get exportReportsSubtitle => '申告履歴を開発者にメールで送信します';

  @override
  String get dataSection => 'データ管理';

  @override
  String get exportDataLabel => '自分のデータをエクスポート';

  @override
  String get dangerZoneSection => '危険ゾーン';

  @override
  String get deleteAllDataLabel => 'すべてのデータを削除';

  @override
  String get deleteAllDataSubtitle => 'ニックネーム、鍵、メッセージがすべて完全に削除されます';

  @override
  String get deleteAllDataDialogTitle => 'すべてのデータを削除';

  @override
  String get deleteAllDataDialogContent =>
      'ニックネーム、ピアID、暗号化キー、メッセージなどすべてのデータが削除されます。\nこの操作は元に戻せません。';

  @override
  String get dataDeletedToast => 'チャットデータが削除されました。アプリを再起動してください。';

  @override
  String get noDataToExport => 'エクスポートするデータがありません。';

  @override
  String messagesCopied(int count) {
    return '$count件のメッセージがクリップボードにコピーされました。';
  }

  @override
  String get noReports => '申告履歴がありません。';

  @override
  String reportsCopied(int count) {
    return '$count件の申告履歴がクリップボードにコピーされました。\ncontact@example.comに送ってください。';
  }

  @override
  String get languageSection => '言語';

  @override
  String get languageLabel => '言語';

  @override
  String get languageKorean => '한국어';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSystem => 'システム言語';

  @override
  String get onboardingFeatureNoInternetTitle => 'インターネット不要';

  @override
  String get onboardingFeatureNoInternetDesc => '通信・インターネットが切れても使用できます';

  @override
  String get onboardingFeatureE2ETitle => 'エンドツーエンド暗号化';

  @override
  String get onboardingFeatureE2EDesc => 'メッセージはNoise XXプロトコルで暗号化されます';

  @override
  String get onboardingFeatureMeshTitle => 'メッシュネットワーク';

  @override
  String get onboardingFeatureMeshDesc => 'リレーを通じて到達距離を拡張します';

  @override
  String get onboardingSetNicknameTitle => 'ニックネームを設定してください';

  @override
  String get onboardingSetNicknameDesc =>
      'チャット画面で他のユーザーに表示される名前です。\n後で設定から変更できます。';

  @override
  String get nicknameExampleHint => '例: 山田太郎';

  @override
  String get nicknameMaxLengthHint => '最大20文字、スペースなし推奨';

  @override
  String get onboardingTermsTitle => '利用規約に同意してください';

  @override
  String get onboardingTermsDesc => 'このアプリを使用するために以下の規約にすべて同意してください。';

  @override
  String get agreeAll => 'すべてに同意';

  @override
  String get agreeTerms => '利用規約（必須）';

  @override
  String get agreePrivacy => 'プライバシーポリシー（必須）';

  @override
  String get agreeGuidelines => 'コミュニティガイドライン（必須）';

  @override
  String get mustAgreeAll => 'すべての項目に同意する必要があります。';

  @override
  String get permissionHeader => '権限が必要です';

  @override
  String get permissionSubtitle => 'Bluetooth権限が必要です';

  @override
  String get permissionDescription =>
      'このアプリはインターネットなしでBluetoothメッシュネットワークを通じて近くの人と緊急メッセージをやり取りします。\n\n地震、洪水、停電などの災害時でもインターネットが切れても数百メートル以内の人と通信できます。';

  @override
  String get permBtScan => 'Bluetooth検索';

  @override
  String get permBtScanDesc => '近くのデバイスを検出します';

  @override
  String get permBtAdvertise => 'Bluetoothアドバタイジング';

  @override
  String get permBtAdvertiseDesc => '自分のデバイスを他の人に知らせます';

  @override
  String get permBtConnect => 'Bluetooth接続';

  @override
  String get permBtConnectDesc => '近くのデバイスと通信します';

  @override
  String get permNotification => '通知';

  @override
  String get permNotificationDesc => 'バックグラウンドメッシュ接続維持通知（Android 13+）';

  @override
  String get permDeniedError => 'Bluetooth権限が拒否されました。\n設定から直接権限を許可してください。';

  @override
  String get blockedUsersTitle => 'ブロックユーザー管理';

  @override
  String get noBlockedUsersTitle => 'ブロックされたユーザーがいません';

  @override
  String get noBlockedUsersSubtitle => 'ブロックしたユーザーがここに表示されます';

  @override
  String get unblockTitle => 'ブロック解除';

  @override
  String unblockContent(String nickname) {
    return '$nicknameのブロックを解除しますか？';
  }

  @override
  String get swipeToUnblockHint => '← 左にスワイプして解除';

  @override
  String get privacyPolicyTitle => 'プライバシーポリシー';

  @override
  String get termsTitle => '利用規約';

  @override
  String get guidelinesTitle => 'コミュニティガイドライン';

  @override
  String get legalFallbackTitle => '法的通知';

  @override
  String get reportDialogTitle => 'メッセージを報告';

  @override
  String reportDialogSubtitle(String nickname) {
    return '$nicknameのメッセージを報告します';
  }

  @override
  String get reportReasonHint => '報告理由を選択してください';

  @override
  String get copyOption => 'コピー';

  @override
  String get reportOption => '通報';

  @override
  String get blockOption => 'ブロック';

  @override
  String get copiedToast => 'コピーしました';

  @override
  String get deliverySending => '送信中';

  @override
  String get deliverySent => '送信済み';

  @override
  String get deliveryDelivered => '配信済み';

  @override
  String get deliveryRead => '既読';

  @override
  String get deliveryFailed => '送信失敗';

  @override
  String get deliveryPartial => '一部配信済み';

  @override
  String bleStatusSemantic(String text) {
    return 'Bluetooth状態: $text';
  }

  @override
  String get enableBluetooth => '設定でBluetoothをオンにしてください';

  @override
  String peersConnectedCount(int count) {
    return '$count人接続中';
  }

  @override
  String get bleStatusSearching => '検索中...';

  @override
  String get bleStatusOff => 'Bluetoothオフ';

  @override
  String get bleStatusPermRequired => '権限が必要';

  @override
  String get bleStatusUnsupported => '非対応';

  @override
  String get bleStatusInitializing => '初期化中...';

  @override
  String get bleStatusIdle => '待機中';

  @override
  String get bleStatusError => 'Bluetoothエラー';

  @override
  String get bleStatusErrorShort => 'エラー';

  @override
  String get signalVeryStrong => '信号が非常に強い';

  @override
  String get signalStrong => '信号が強い';

  @override
  String get signalMedium => '信号が普通';

  @override
  String get signalWeak => '信号が弱い';

  @override
  String get signalVeryWeak => '信号が非常に弱い';

  @override
  String peerSemantic(String nickname, String status) {
    return '$nickname、$status';
  }

  @override
  String peerSemanticWithSignal(String nickname, String status, String signal) {
    return '$nickname、$status、信号が$signal';
  }

  @override
  String get closeBarrierLabel => '閉じる';

  @override
  String profileSemanticLabel(String nickname) {
    return '$nicknameのプロフィール';
  }

  @override
  String get noChannelsTitle => 'チャンネルがありません';

  @override
  String get noChannelsSubtitle => '+ をタップしてチャンネルを作成してください';

  @override
  String get reportSubmitted => '報告が受け付けられました。';

  @override
  String get saveFailed => '設定の保存に失敗しました — しばらくしてから再試行してください';

  @override
  String get dataDeleteFailed => 'データをすべて削除できませんでした。もう一度お試しください';

  @override
  String get defaultNickname => '匿名ユーザー';

  @override
  String get reportTypeProfanity => '暴言';

  @override
  String get reportTypeSpam => 'スパム';

  @override
  String get reportTypeThreat => '脅迫';

  @override
  String get reportTypeIllegal => '違法コンテンツ';

  @override
  String get reportTypeOther => 'その他';

  @override
  String peerJoined(String nickname) {
    return '$nicknameさんが参加しました';
  }

  @override
  String peerLeft(String nickname) {
    return '$nicknameさんが退出しました';
  }

  @override
  String get reportFailed => '通報を保存できませんでした — しばらくしてから再試行してください';

  @override
  String get exportFailed => 'データをエクスポートできませんでした — しばらくしてから再試行してください';

  @override
  String get messageOptionsAction => 'メッセージオプションを開く';

  @override
  String get openInMaps => '地図で開く';

  @override
  String get mapsOpenFailed => '地図アプリを開けませんでした';

  @override
  String get emergencyToolsTitle => '緊急ツール';

  @override
  String get text119Action => '119番にSMSで通報';

  @override
  String get text119Description =>
      '位置情報を含む韓国の119番への通報文をメッセージアプリで開きます。近くにユーザーがいなくても使えますが、携帯電話の電波が必要です。';

  @override
  String get text119Failed => 'メッセージアプリを開けませんでした。119番に電話してください。';

  @override
  String get findMeAction => '救助シグナルを開始';

  @override
  String get findMeDescription => '大きなサイレン音と画面の点滅で、救助者に居場所を知らせます。';

  @override
  String get findMeActiveTitle => '救助シグナル作動中';

  @override
  String get findMeVolumeHint => 'サイレンは端末の音量で再生されます。音量ボタンで大きくしてください。';

  @override
  String get findMeStop => '停止';

  @override
  String get call119Action => '119番に電話';

  @override
  String get call119Failed => 'この端末では電話をかけられません。';

  @override
  String get findMeVolumeHintAndroid =>
      'サイレンはアラーム音量で再生されます。音が小さい場合は、サウンド設定でアラーム音量を上げてください。';

  @override
  String get sosDisplayLabel => 'SOS · 救助要請';

  @override
  String get sosDisplayNoLocation => 'SOS · 救助要請（位置情報なし）';

  @override
  String get locationDisplayLabel => '📍 現在地';
}
