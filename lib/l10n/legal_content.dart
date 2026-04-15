/// Locale-specific legal document content.
///
/// Keyed by [languageCode] → type ('privacy'|'terms'|'guidelines').
/// Falls back to English if locale not found.
String getLegalContent(String type, String languageCode) {
  final map = switch (languageCode) {
    'ko' => _ko,
    'ja' => _ja,
    'zh' => _zh,
    _ => _en,
  };
  return map[type] ?? '';
}

// ─────────────────────────────────────────────
// Korean
// ─────────────────────────────────────────────

const _ko = {
  'privacy': '''
# 개인정보 처리방침

최종 수정일: 2026년 3월 27일

상호: JaenanTok · 대표: [개발자] · 연락처: contact@example.com

## 제1조 총칙

재난톡(이하 "앱")은 인터넷 없이 블루투스 메시 네트워크만을 이용하는 긴급 메시징 애플리케이션입니다. 앱은 외부 서버와 일절 통신하지 않으며, 모든 데이터는 사용자의 기기 내부에만 저장됩니다. 개인정보 처리에 관한 책임자는 상기 대표자입니다.

## 제2조 수집하는 개인정보 항목

앱이 수집·처리하는 정보는 다음과 같습니다.

- **닉네임**: 사용자가 직접 입력한 표시 이름입니다. 메시지 전송 시 수신 측에 표시됩니다.
- **피어 ID**: 앱 최초 실행 시 기기에서 무작위로 생성되는 16자리 고유 식별자입니다. 외부 서버로 전송되지 않으며, 근거리 BLE 연결 식별에만 사용됩니다.
- **메시지**: 사용자가 입력한 텍스트 메시지는 종단간 암호화(E2E Encryption)된 상태로 BLE를 통해 전송됩니다. 메시지는 기기 로컬 스토리지에 저장되며 외부로 전송되지 않습니다.
- **암호화 키**: X25519 정적 DH 키 및 Ed25519 서명 키가 기기 내에 안전하게 저장됩니다. 이 키는 절대 기기 외부로 전송되지 않습니다.

## 제3조 개인정보의 수집 및 이용 목적

- **닉네임**: 채팅 화면에서 발신자 식별 표시
- **피어 ID**: BLE 메시 네트워크에서 기기 식별
- **메시지**: 재난 상황에서의 근거리 긴급 통신

## 제4조 개인정보의 보유 및 이용 기간

모든 데이터는 사용자가 앱을 삭제하거나 "모든 데이터 삭제" 기능을 실행할 때까지 기기 로컬에 보관됩니다. 앱 삭제 시 운영체제 정책에 따라 앱 관련 모든 데이터가 삭제됩니다.

## 제5조 개인정보의 파기 절차 및 방법

- **절차**: 사용자가 데이터 삭제를 요청하거나 앱을 삭제하면 즉시 파기됩니다.
- **방법**: SharedPreferences 및 SQLite 데이터베이스 전체 초기화를 통한 로컬 데이터 삭제

## 제6조 개인정보의 제3자 제공

재난톡은 어떠한 외부 서버도 운영하지 않으므로 제3자에게 개인정보를 제공하거나 공유하지 않습니다.

## 제7조 개인정보 처리의 위탁

재난톡은 개인정보 처리 업무를 외부에 위탁하지 않습니다.

## 제8조 이용자 및 법정대리인의 권리와 행사 방법

이용자는 다음과 같은 권리를 갖습니다.

- **개인정보 열람 요청**: 설정 화면의 "내 정보" 섹션에서 직접 확인
- **개인정보 정정**: 설정 화면에서 닉네임 직접 수정
- **개인정보 삭제**: 설정 화면의 "모든 데이터 삭제"를 통해 즉시 파기
- **처리 정지 요청**: 앱 삭제로 즉시 처리 정지

## 제9조 블루투스(BLE) 메시 네트워크 동작 방식

재난톡은 Noise XX 프로토콜을 기반으로 한 종단간 암호화를 제공합니다.

- BLE 광고 및 스캔을 통해 근거리(약 10~100m) 기기를 탐색합니다.
- 메시지는 암호화된 상태로만 전송되며, 중간 릴레이 기기도 메시지 내용을 해독할 수 없습니다.
- 릴레이 기능에 동의한 경우, 내 기기는 다른 사용자의 암호화된 메시지를 주변 기기로 전달하는 역할을 수행합니다. 릴레이 시에도 메시지 내용은 해독되지 않습니다.

## 제10조 개인정보 보호 관련 법령 준수

본 앱은 「개인정보 보호법(PIPA, Personal Information Protection Act)」을 준수합니다.

## 제11조 개인정보 처리방침 변경

본 처리방침은 앱 업데이트 시 변경될 수 있으며, 변경 사항은 앱 내 공지를 통해 안내합니다.

## 제12조 개인정보 보호책임자

성명: [개발자] · 소속: JaenanTok · 이메일: contact@example.com

개인정보 관련 문의, 열람·정정·삭제 요청은 위 연락처로 접수해 주시면 신속하게 처리하겠습니다.
''',
  'terms': '''
# 이용약관 (EULA)

최종 수정일: 2026년 3월 27일

상호: JaenanTok · 대표: [개발자] · 연락처: contact@example.com

## 제1조 목적

본 약관은 재난톡 앱(이하 "앱")의 이용과 관련하여 JaenanTok(이하 "제공자")와 이용자 사이의 권리·의무 및 책임 사항을 규정함을 목적으로 합니다.

## 제2조 서비스 설명

재난톡은 인터넷 연결 없이 블루투스 저에너지(BLE) 메시 네트워크를 통해 근거리 사용자 간 긴급 메시지를 전송하는 앱입니다. 앱은 외부 서버와 연결되지 않으며, 모든 통신은 기기 간 직접 이루어집니다.

## 제3조 면책 조항

① 재난톡은 긴급 통신 수단을 보완하는 보조 도구로서 제공되며, 재난 상황에서의 통신을 보장하지 않습니다.

② 블루투스 도달 거리, 기기 수, 배터리 상태, 물리적 장애물 등 다양한 요인에 의해 통신 품질이 저하될 수 있습니다.

③ 제공자는 앱 사용 중 발생한 통신 실패, 데이터 손실, 신체적·재산적 피해에 대해 어떠한 법적 책임도 지지 않습니다.

④ 119, 112 등 공식 긴급 구조 서비스를 대체하는 수단으로 사용할 수 없습니다. 실제 재난 상황에서는 반드시 공식 구조 요청을 최우선으로 하십시오.

⑤ 앱은 현재 상태 그대로(AS-IS) 제공되며, 특정 목적에의 적합성이나 서비스 연속성을 보증하지 않습니다.

## 제4조 이용 제한

이용자는 다음 행위를 해서는 안 됩니다.

① 타인을 위협·협박하거나 명예를 훼손하는 행위
② 허위 긴급 정보를 유포하는 행위
③ 음란물, 아동 성 착취물, 기타 불법 콘텐츠를 전송하는 행위
④ 앱을 역공학(Reverse Engineering), 변조, 복제하는 행위
⑤ 메시 네트워크를 의도적으로 교란·남용하는 행위
⑥ 대한민국 관련 법령을 위반하는 일체의 행위

## 제4조의2 무관용 정책 (Zero Tolerance Policy)

재난톡은 다음 행위에 대해 무관용(Zero Tolerance) 정책을 적용합니다.

① 아동 성 착취물(CSAM)을 포함하거나 이를 암시하는 콘텐츠의 전송
② 타인에 대한 직접적 폭력 위협
③ 테러 또는 극단주의 관련 콘텐츠 유포

위 행위가 신고될 경우 해당 사용자는 앱 내 차단(Block) 조치되며, 관할 수사 기관에 신고됩니다.

## 제5조 지적 재산권

앱의 소스 코드, 디자인, 상표 등 일체의 지적 재산권은 제공자에게 귀속됩니다.

## 제6조 서비스 변경 및 종료

제공자는 서비스 내용을 변경하거나 서비스를 중단할 수 있으며, 이에 대해 별도의 보상을 제공하지 않습니다.

## 제7조 준거법 및 관할

본 약관은 대한민국 법령에 따라 해석되며, 분쟁 발생 시 제공자 소재지를 관할하는 법원을 전속 관할 법원으로 합니다.

## 제8조 약관의 변경

제공자는 약관을 변경할 수 있으며, 변경된 약관은 앱 내 공지를 통해 효력이 발생합니다.
''',
  'guidelines': '''
# 커뮤니티 가이드라인

재난톡은 재난 상황에서 서로를 돕기 위한 긴급 통신 앱입니다. 모든 이용자가 안전하고 신뢰할 수 있는 환경에서 앱을 사용할 수 있도록 아래 가이드라인을 준수해 주세요.

## 1. 기본 원칙

재난톡은 생명과 안전을 지키기 위한 도구입니다. 모든 통신은 상호 존중과 배려를 바탕으로 이루어져야 합니다.

## 2. 금지 행위

**① 위협 및 협박** — 타인의 신체적 안전, 재산, 명예를 해치겠다고 위협하거나 협박하는 메시지 전송

**② 욕설 및 혐오 표현** — 특정 개인 또는 집단에 대한 욕설, 비하, 차별적 표현

**③ 스팸 및 반복 발송** — 메시 네트워크를 교란하는 반복 메시지 전송

**④ 허위 긴급 정보 유포** — 거짓 재난 경보, 허위 위치 정보, 조작된 긴급 상황 전파

**⑤ 불법 콘텐츠 전송** — 음란물, 아동 성 착취 관련 콘텐츠, 저작권 침해 자료 전송

**⑥ 개인정보 침해** — 타인의 동의 없이 개인 식별 정보, 위치 정보 수집·공유

**⑦ 앱 악용** — 메시 네트워크를 의도적으로 공격하거나 서비스 가용성 방해

## 2-1. 무관용 정책 (Zero Tolerance)

아동 성 착취, 직접적 폭력 위협, 테러/극단주의 콘텐츠에 대해 무관용 정책을 적용합니다. 해당 행위는 사전 경고 없이 즉시 차단되며, 관할 수사 기관에 신고됩니다.

## 3. 위반 시 조치

위 가이드라인을 위반하는 경우 앱 내 차단(Block) 기능을 통해 해당 피어를 메시지 수신 목록에서 제외할 수 있습니다.

신고 접수 이메일: contact@example.com

## 4. 재난 상황에서의 우선순위

- 긴급 구조 요청 정보는 항상 다른 메시지보다 우선합니다.
- 부상자 위치, 탈출 경로, 구조 상황 등 생존에 필요한 정보를 공유하는 데 앱을 활용해 주세요.
- 네트워크 혼잡을 방지하기 위해 불필요한 메시지 발송을 자제해 주세요.

## 5. 가이드라인 변경

커뮤니티 가이드라인은 앱 업데이트를 통해 변경될 수 있습니다.
''',
};

// ─────────────────────────────────────────────
// English
// ─────────────────────────────────────────────

const _en = {
  'privacy': '''
# Privacy Policy

Last updated: March 27, 2026

Company: JaenanTok · Developer: [Developer] · Contact: contact@example.com

## Article 1 — Overview

This app (hereinafter "the App") is an emergency messaging application that operates exclusively over Bluetooth mesh networking without any internet connection. The App does not communicate with any external servers, and all data is stored solely on the user's device.

## Article 2 — Information Collected

The App collects and processes the following information:

- **Nickname**: A display name entered by the user. It is shown to recipients when messages are sent.
- **Peer ID**: A randomly generated 16-character unique identifier created on the device at first launch. It is never transmitted to external servers and is used only for BLE connection identification.
- **Messages**: Text messages entered by the user are transmitted via BLE in end-to-end encrypted form. Messages are stored in local device storage and are never sent externally.
- **Encryption Keys**: X25519 static DH keys and Ed25519 signing keys are stored securely on the device and are never transmitted outside the device.

## Article 3 — Purpose of Collection and Use

- **Nickname**: Identify the sender in chat screens
- **Peer ID**: Identify devices in the BLE mesh network
- **Messages**: Short-range emergency communication during disasters

## Article 4 — Retention Period

All data is retained locally until the user deletes the app or uses the "Delete All Data" function. Upon app deletion, all app-related data is removed per the operating system's policy.

## Article 5 — Data Deletion

- **Procedure**: Data is immediately deleted when the user requests deletion or uninstalls the app.
- **Method**: Local data deletion via full reset of SharedPreferences and SQLite database.

## Article 6 — Third-Party Sharing

As the App operates no external servers, no personal information is provided to or shared with third parties.

## Article 7 — Data Processing Outsourcing

The App does not outsource any data processing to external parties.

## Article 8 — User Rights

Users have the following rights:

- **Access**: View personal information directly in the "My Info" section of Settings.
- **Correction**: Edit your nickname directly in Settings.
- **Deletion**: Immediately delete all data via "Delete All Data" in Settings.
- **Restriction**: Uninstall the app to immediately stop all data processing.

## Article 9 — Bluetooth (BLE) Mesh Network

The App provides end-to-end encryption based on the Noise XX protocol.

- BLE advertising and scanning is used to discover nearby devices (approx. 10–100 m).
- Messages are transmitted only in encrypted form; relay devices cannot decrypt message content.
- If relay is enabled, your device forwards other users' encrypted messages to nearby devices. Message content is not decrypted during relay.

## Article 10 — Legal Compliance

This App complies with applicable personal data protection laws.

## Article 11 — Policy Changes

This policy may be updated with app updates. Changes will be announced via in-app notices.

## Article 12 — Contact

Name: [Developer] · Organization: JaenanTok · Email: contact@example.com

For inquiries or requests regarding personal information, please contact us at the above email.
''',
  'terms': '''
# Terms of Service (EULA)

Last updated: March 27, 2026

Company: JaenanTok · Developer: [Developer] · Contact: contact@example.com

## Article 1 — Purpose

These terms govern the rights, obligations, and responsibilities between JaenanTok (hereinafter "Provider") and users in connection with the use of this app (hereinafter "App").

## Article 2 — Service Description

This App transmits emergency messages between nearby users via Bluetooth Low Energy (BLE) mesh networking without an internet connection. The App does not connect to external servers; all communication occurs directly between devices.

## Article 3 — Disclaimer

① This App is provided as a supplementary emergency communication tool and does not guarantee communication in disaster situations.

② Communication quality may be degraded by factors including Bluetooth range, number of devices, battery status, and physical obstacles.

③ The Provider assumes no legal liability for communication failures, data loss, or physical or property damage occurring during use of the App.

④ This App cannot replace official emergency services such as 911, 119, or 112. In an actual disaster, always prioritize official emergency requests first.

⑤ The App is provided "AS-IS" without warranties of fitness for a particular purpose or service continuity.

## Article 4 — Prohibited Conduct

Users must not:

① Threaten, intimidate, or defame others
② Spread false emergency information
③ Transmit obscene material, child sexual exploitation material, or other illegal content
④ Reverse engineer, modify, or reproduce the App
⑤ Intentionally disrupt or abuse the mesh network
⑥ Violate any applicable laws

## Article 4-2 — Zero Tolerance Policy

The App applies a Zero Tolerance Policy to:

① Transmission of content containing or implying child sexual abuse material (CSAM)
② Direct threats of violence against others
③ Distribution of terrorism or extremist content

Reported violations result in immediate in-app blocking and may be reported to law enforcement without prior warning.

## Article 5 — Intellectual Property

All intellectual property rights including source code, design, and trademarks belong to the Provider.

## Article 6 — Service Changes and Termination

The Provider may modify or discontinue the service without providing separate compensation.

## Article 7 — Governing Law and Jurisdiction

These terms are interpreted under applicable law. Disputes shall be resolved in the competent court having jurisdiction over the Provider's location.

## Article 8 — Changes to Terms

The Provider may modify these terms; changes take effect upon in-app notice.
''',
  'guidelines': '''
# Community Guidelines

This App is an emergency communication tool for helping each other during disasters. Please follow the guidelines below to ensure a safe and trustworthy environment for all users.

## 1. Core Principles

This App is a tool to protect life and safety. All communication must be based on mutual respect and consideration.

## 2. Prohibited Conduct

**① Threats and Intimidation** — Sending messages that threaten or intimidate others' physical safety, property, or reputation.

**② Hate Speech and Harassment** — Using abusive, derogatory, or discriminatory language against individuals or groups.

**③ Spam and Flooding** — Repeatedly sending identical or similar messages that disrupt the mesh network.

**④ False Emergency Information** — Spreading false disaster alerts, fake location data, or fabricated emergency situations.

**⑤ Illegal Content** — Transmitting obscene material, CSAM-related content, copyright-infringing material, or other illegal content.

**⑥ Privacy Violations** — Collecting or sharing others' personally identifiable information or location data without consent.

**⑦ App Abuse** — Intentionally attacking the mesh network or disrupting service availability.

## 2-1. Zero Tolerance Policy

A Zero Tolerance Policy applies to child sexual exploitation, direct threats of violence, and terrorism/extremism content. Such conduct results in immediate blocking without warning and may be reported to law enforcement.

## 3. Enforcement

Users who violate these guidelines may be blocked via the in-app Block function.

Report email: contact@example.com

## 4. Emergency Priorities

- Emergency rescue request information always takes priority over other messages.
- Use the App to share information critical to survival: injured locations, escape routes, rescue status.
- Avoid sending unnecessary messages to prevent network congestion.

## 5. Guideline Changes

Community Guidelines may be updated with app updates.
''',
};

// ─────────────────────────────────────────────
// Japanese
// ─────────────────────────────────────────────

const _ja = {
  'privacy': '''
# プライバシーポリシー

最終更新日: 2026年3月27日

会社名: JaenanTok · 代表者: [Developer] · 連絡先: contact@example.com

## 第1条 総則

本アプリはインターネットなしでBluetoothメッシュネットワークのみを使用する緊急メッセージングアプリケーションです。外部サーバーとは一切通信せず、すべてのデータはユーザーのデバイス内のみに保存されます。

## 第2条 収集する個人情報

本アプリが収集・処理する情報は以下の通りです。

- **ニックネーム**: ユーザーが入力した表示名。メッセージ送信時に受信側に表示されます。
- **ピアID**: アプリ初回起動時にデバイスでランダムに生成される16文字の固有識別子。外部サーバーには送信されず、近距離BLE接続の識別にのみ使用されます。
- **メッセージ**: 入力したテキストメッセージはエンドツーエンド暗号化された状態でBLEを通じて送信されます。デバイスのローカルストレージに保存され、外部には送信されません。
- **暗号化キー**: X25519静的DHキーおよびEd25519署名キーがデバイス内に安全に保存されます。このキーはデバイス外部に送信されることはありません。

## 第3条 収集及び利用目的

- **ニックネーム**: チャット画面での送信者識別
- **ピアID**: BLEメッシュネットワークでのデバイス識別
- **メッセージ**: 災害時の近距離緊急通信

## 第4条 保有及び利用期間

すべてのデータはユーザーがアプリを削除するか「すべてのデータを削除」機能を実行するまでデバイスローカルに保管されます。

## 第5条 廃棄手続き及び方法

- **手続き**: ユーザーがデータ削除を要求するかアプリを削除すると即座に廃棄されます。
- **方法**: SharedPreferencesおよびSQLiteデータベースの全初期化によるローカルデータ削除

## 第6条 第三者提供

本アプリは外部サーバーを一切運営しないため、第三者に個人情報を提供・共有することはありません。

## 第7条 委託

本アプリは個人情報処理業務を外部に委託しません。

## 第8条 ユーザーの権利

ユーザーは以下の権利を有します。

- **閲覧**: 設定画面の「自分の情報」セクションで直接確認
- **訂正**: 設定画面でニックネームを直接修正
- **削除**: 設定画面の「すべてのデータを削除」で即座に廃棄
- **処理停止**: アプリ削除で即座に処理停止

## 第9条 Bluetoothメッシュネットワーク

本アプリはNoise XXプロトコルに基づくエンドツーエンド暗号化を提供します。

- BLEアドバタイジングおよびスキャンで近距離（約10〜100m）のデバイスを検出します。
- メッセージは暗号化された状態でのみ送信され、中間リレーデバイスもメッセージ内容を解読できません。
- リレー機能に同意した場合、自分のデバイスは他のユーザーの暗号化されたメッセージを近くのデバイスに転送します。

## 第10条 法令遵守

本アプリは適用される個人情報保護法令を遵守します。

## 第11条 プライバシーポリシーの変更

本ポリシーはアプリ更新時に変更される場合があり、変更事項はアプリ内通知でお知らせします。

## 第12条 お問い合わせ

氏名: [Developer] · 所属: JaenanTok · メール: contact@example.com
''',
  'terms': '''
# 利用規約 (EULA)

最終更新日: 2026年3月27日

会社名: JaenanTok · 代表者: [Developer] · 連絡先: contact@example.com

## 第1条 目的

本規約は本アプリの利用に関してJaenanTok（以下「提供者」）とユーザーとの間の権利・義務及び責任事項を定めることを目的とします。

## 第2条 サービスの説明

本アプリはインターネット接続なしでBluetooth Low Energy（BLE）メッシュネットワークを通じて近距離ユーザー間で緊急メッセージを送信するアプリです。外部サーバーとは接続せず、すべての通信はデバイス間で直接行われます。

## 第3条 免責事項

① 本アプリは緊急通信手段を補完する補助ツールとして提供されており、災害時の通信を保証するものではありません。

② Bluetooth到達距離、デバイス数、バッテリー状態、物理的障害物等により通信品質が低下する場合があります。

③ 提供者はアプリ使用中に発生した通信失敗、データ損失、身体的・財産的損害について一切の法的責任を負いません。

④ 119、110等の公式緊急サービスの代替手段として使用することはできません。実際の災害時は必ず公式救助要請を最優先にしてください。

⑤ アプリは現状のまま（AS-IS）提供され、特定目的への適合性やサービス継続性を保証しません。

## 第4条 利用制限

ユーザーは以下の行為を行ってはなりません。

① 他者を脅迫・恐喝したり名誉を毀損する行為
② 虚偽の緊急情報を流布する行為
③ わいせつ物、児童性的虐待素材、その他の違法コンテンツを送信する行為
④ アプリをリバースエンジニアリング、改ざん、複製する行為
⑤ メッシュネットワークを意図的に妨害・悪用する行為
⑥ 適用法令に違反するすべての行為

## 第4条の2 ゼロトレランスポリシー

本アプリは以下の行為にゼロトレランスポリシーを適用します。

① 児童性的虐待素材（CSAM）を含む又はそれを示唆するコンテンツの送信
② 他者への直接的な暴力の脅迫
③ テロまたは過激主義関連コンテンツの配布

上記行為が報告された場合、当該ユーザーはアプリ内でブロックされ、所轄捜査機関に通報されます。

## 第5条 知的財産権

アプリのソースコード、デザイン、商標等一切の知的財産権は提供者に帰属します。

## 第6条 サービスの変更及び終了

提供者はサービス内容を変更したり、サービスを中断することができます。

## 第7条 準拠法及び管轄

本規約は適用法令に従って解釈され、紛争発生時は提供者の所在地を管轄する法院を専属管轄法院とします。

## 第8条 規約の変更

提供者は規約を変更することができ、変更された規約はアプリ内通知を通じて効力を発生します。
''',
  'guidelines': '''
# コミュニティガイドライン

本アプリは災害時に互いを助けるための緊急通信アプリです。すべてのユーザーが安全で信頼できる環境でアプリを使用できるよう、以下のガイドラインを遵守してください。

## 1. 基本原則

本アプリは生命と安全を守るためのツールです。すべての通信は相互尊重と配慮に基づいて行われなければなりません。

## 2. 禁止行為

**① 脅迫及び恫喝** — 他者の身体的安全、財産、名誉を脅かすメッセージの送信

**② 暴言及びヘイトスピーチ** — 特定の個人または集団に対する暴言、侮辱、差別的表現

**③ スパム及び反復送信** — メッシュネットワークを妨害する反復メッセージの送信

**④ 虚偽の緊急情報の流布** — 偽の災害警報、虚偽の位置情報、操作された緊急事態の流布

**⑤ 違法コンテンツの送信** — わいせつ物、CSAM関連コンテンツ、著作権侵害素材の送信

**⑥ プライバシー侵害** — 他者の同意なく個人識別情報、位置情報を収集・共有する行為

**⑦ アプリの悪用** — メッシュネットワークを意図的に攻撃したりサービス可用性を妨害する行為

## 2-1. ゼロトレランスポリシー

児童性的虐待、直接的な暴力の脅迫、テロ/過激主義コンテンツにゼロトレランスポリシーを適用します。該当行為は事前警告なしに即座にブロックされ、所轄捜査機関に通報されます。

## 3. 違反時の措置

上記ガイドラインに違反する場合、アプリ内のブロック機能を通じて該当ピアをメッセージ受信リストから除外できます。

報告先メール: contact@example.com

## 4. 災害時の優先事項

- 緊急救助要請情報は常に他のメッセージより優先されます。
- 負傷者の位置、脱出ルート、救助状況など生存に必要な情報の共有にアプリを活用してください。
- ネットワーク混雑を防ぐため、不必要なメッセージの送信を控えてください。

## 5. ガイドラインの変更

コミュニティガイドラインはアプリ更新を通じて変更される場合があります。
''',
};

// ─────────────────────────────────────────────
// Chinese Simplified
// ─────────────────────────────────────────────

const _zh = {
  'privacy': '''
# 隐私政策

最后更新日期：2026年3月27日

公司名称：JaenanTok · 开发者：[Developer] · 联系方式：contact@example.com

## 第1条 概述

本应用是一款仅通过蓝牙网状网络运行、无需网络的紧急消息应用程序。应用不与任何外部服务器通信，所有数据仅存储在用户设备内部。

## 第2条 收集的个人信息

本应用收集和处理以下信息：

- **昵称**：用户输入的显示名称，发送消息时显示给接收方。
- **节点ID**：应用首次启动时在设备上随机生成的16位唯一标识符，不传输至外部服务器，仅用于近距离BLE连接识别。
- **消息**：用户输入的文字消息以端对端加密形式通过BLE传输，存储在设备本地存储中，不发送至外部。
- **加密密钥**：X25519静态DH密钥和Ed25519签名密钥安全存储在设备内，绝不传输至设备外部。

## 第3条 收集和使用目的

- **昵称**：在聊天界面识别发送者
- **节点ID**：在BLE网状网络中识别设备
- **消息**：灾难时的近距离紧急通信

## 第4条 保留期限

所有数据在用户删除应用或执行"删除所有数据"功能之前保存在设备本地。

## 第5条 数据删除

- **程序**：用户请求删除数据或删除应用时立即销毁。
- **方法**：通过完全重置SharedPreferences和SQLite数据库删除本地数据。

## 第6条 第三方共享

由于应用不运营任何外部服务器，不向第三方提供或共享个人信息。

## 第7条 数据处理委托

应用不将个人信息处理业务委托给外部方。

## 第8条 用户权利

用户享有以下权利：

- **查阅**：在设置界面"我的信息"部分直接查看
- **更正**：在设置界面直接修改昵称
- **删除**：通过设置界面"删除所有数据"立即销毁
- **停止处理**：删除应用即可立即停止所有数据处理

## 第9条 蓝牙网状网络工作方式

应用提供基于Noise XX协议的端对端加密。

- 通过BLE广播和扫描发现近距离（约10~100m）设备。
- 消息仅以加密状态传输，中间中继设备也无法解密消息内容。
- 开启中继功能后，设备将其他用户的加密消息转发至附近设备，中继时消息内容不会被解密。

## 第10条 法律合规

本应用遵守适用的个人信息保护法律法规。

## 第11条 隐私政策变更

本政策可能随应用更新而变更，变更内容将通过应用内公告通知用户。

## 第12条 联系方式

姓名：[Developer] · 所属：JaenanTok · 邮箱：contact@example.com
''',
  'terms': '''
# 服务条款（EULA）

最后更新日期：2026年3月27日

公司名称：JaenanTok · 开发者：[Developer] · 联系方式：contact@example.com

## 第1条 目的

本条款旨在规定JaenanTok（以下简称"提供方"）与用户之间就本应用使用相关的权利、义务及责任事项。

## 第2条 服务说明

本应用是一款无需网络连接，通过蓝牙低能耗（BLE）网状网络在近距离用户间传输紧急消息的应用。应用不连接外部服务器，所有通信直接在设备间进行。

## 第3条 免责声明

① 本应用作为紧急通信手段的补充工具提供，不保证灾难情况下的通信可靠性。

② 蓝牙覆盖范围、设备数量、电池状态、物理障碍物等各种因素可能导致通信质量下降。

③ 提供方对应用使用过程中发生的通信失败、数据丢失、人身或财产损失不承担任何法律责任。

④ 不得将本应用作为119、110等官方紧急救援服务的替代手段。实际灾难情况下，请务必优先拨打官方救援电话。

⑤ 应用按现状（AS-IS）提供，不保证对特定目的的适用性或服务连续性。

## 第4条 使用限制

用户不得进行以下行为：

① 威胁、恐吓他人或损害他人名誉
② 散布虚假紧急信息
③ 传输淫秽内容、儿童性剥削材料或其他非法内容
④ 对应用进行逆向工程、篡改或复制
⑤ 故意干扰或滥用网状网络
⑥ 违反适用法律法规的一切行为

## 第4条之2 零容忍政策

本应用对以下行为实施零容忍政策：

① 传输包含或暗示儿童性虐待材料（CSAM）的内容
② 对他人发出直接暴力威胁
③ 散布恐怖主义或极端主义相关内容

上述行为被举报后，相关用户将被应用内封锁，并可能被举报至相关执法机构，无需事先警告。

## 第5条 知识产权

应用的源代码、设计、商标等一切知识产权归提供方所有。

## 第6条 服务变更及终止

提供方可变更服务内容或中断服务，对此不提供单独补偿。

## 第7条 适用法律及管辖

本条款依据适用法律解释，争议发生时以提供方所在地有管辖权的法院为专属管辖法院。

## 第8条 条款变更

提供方可变更本条款，变更后的条款通过应用内公告生效。
''',
  'guidelines': '''
# 社区准则

本应用是灾难时互相帮助的紧急通信应用。请遵守以下准则，确保所有用户在安全可信赖的环境中使用本应用。

## 1. 基本原则

本应用是保护生命和安全的工具。所有通信必须建立在相互尊重和体谅的基础上。

## 2. 禁止行为

**① 威胁和恐吓** — 发送威胁或恐吓他人人身安全、财产或名誉的消息

**② 辱骂和仇恨言论** — 对特定个人或群体使用辱骂、贬低或歧视性表达

**③ 垃圾信息和重复发送** — 重复发送相同或相似消息，干扰网状网络

**④ 散布虚假紧急信息** — 传播虚假灾难警报、虚假位置信息、捏造的紧急情况

**⑤ 传输非法内容** — 传输淫秽内容、CSAM相关内容、侵权材料或其他非法内容

**⑥ 侵犯隐私** — 未经同意收集或共享他人个人识别信息或位置信息

**⑦ 滥用应用** — 故意攻击网状网络或妨碍服务可用性

## 2-1. 零容忍政策

对儿童性剥削、直接暴力威胁、恐怖主义/极端主义内容实施零容忍政策。相关行为将被无警告立即封锁，并可能被举报至相关执法机构。

## 3. 违规处理

违反上述准则的用户可通过应用内封锁功能将其从消息接收列表中移除。

举报邮箱：contact@example.com

## 4. 灾难情况下的优先事项

- 紧急救援请求信息始终优先于其他消息。
- 请利用应用分享伤者位置、撤离路线、救援情况等生存必需信息。
- 为防止网络拥塞，请避免发送不必要的消息。

## 5. 准则变更

社区准则可能随应用更新而变更。
''',
};
