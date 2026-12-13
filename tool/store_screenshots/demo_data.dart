import 'package:jaenan_tok/core/safety/dm_consent_service.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';

/// Demo content for the store screenshots, in the screenshot's language.
///
/// Only what a real session could show: the SOS text is the app's wire
/// format (always Korean, whatever the UI language), peers carry an RSSI
/// and nothing the peer list does not display.
class DemoData {
  DemoData._(this.ko);

  factory DemoData.forLanguage(String languageCode) =>
      DemoData._(languageCode == 'ko');

  final bool ko;

  static const myPeerId = '0A1B2C3D4E5F6071';
  static const emergency = '#긴급';
  static const lobby = 'lobby';

  String _t(String korean, String english) => ko ? korean : english;

  String get myNickname => _t('지호', 'Jiho');

  String get shelterChannel => _t('#대피소-3구역', '#shelter-zone-3');
  String get waterChannel => _t('#급수-배급', '#water-supply');
  String get volunteerChannel => _t('#자원봉사-운영', '#volunteer-staff');

  late final seoyeon = _peer('5E0A11C29B7D4F01', _t('이서연', 'Seoyeon Lee'), -52);
  late final doyun = _peer('D0A7B3E94C125F02', _t('박도윤', 'Doyun Park'), -64);
  late final rescue =
      _peer('4E5C0E7A1D3B9F03', _t('구조대 한정우', 'Rescue · J. Han'), -68);
  late final yuna = _peer('7B2A9C4D8E6F1004', _t('최유나', 'Yuna Choi'), -74);
  late final minjun = _peer('C3D1F5A7092B4E05', _t('김민준', 'Minjun Kim'), -79);
  late final haeun = _peer('9F8E7D6C5B4A3006', _t('정하은', 'Haeun Jung'), -86);
  late final taeyang = _peer('1A3C5E7092B4D607', _t('오태양', 'Taeyang Oh'), -92);

  late final List<MeshPeer> peers = [
    seoyeon,
    doyun,
    rescue,
    yuna,
    minjun,
    haeun,
    taeyang,
  ];

  String get dmChannel => '@${seoyeon.id}';

  Set<String> get joinedChannels =>
      {lobby, emergency, shelterChannel};

  /// channelId -> password protected
  Map<String, bool> get discoveredChannels =>
      {waterChannel: false, volunteerChannel: true};

  Map<String, DmConsentEntry> get dmConversations => {
        seoyeon.id: DmConsentEntry(
          peerId: seoyeon.id,
          nickname: seoyeon.nickname,
          state: DmConsentState.accepted,
        ),
      };

  late final List<MeshMessage> messages = [
    _from(minjun, lobby, 9, 12,
        _t('지하철 2호선 운행 중단이래요', 'Subway Line 2 is suspended')),
    _from(yuna, lobby, 9, 27,
        _t('편의점 앞에서 휴대폰 충전할 수 있어요', 'Phone charging outside the corner store')),
    _from(rescue, shelterChannel, 9, 30,
        _t('저녁 6시에 식사 배급합니다', 'Dinner is handed out at 6 pm')),

    // Emergency channel
    _from(seoyeon, emergency, 9, 34,
        _t('3층 계단이 막혔어요. 동쪽 출구로 나오세요.', 'The 3rd floor stairs are blocked. Use the east exit.')),
    _from(doyun, emergency, 9, 38, '[SOS] 구조 요청 37.566535,126.977969 ±15m'),
    _from(doyun, emergency, 9, 38, _t('🔒 갇혔습니다', '🔒 I am trapped')),
    _mine(emergency, 9, 39,
        _t('위치 확인했습니다. 두 명이 가고 있어요.', 'Got your location. Two of us are on the way.')),
    _from(rescue, emergency, 9, 40,
        _t('구조대 3분 안에 도착합니다.', 'Rescue team arrives in 3 minutes.')),

    // Encrypted DM
    _from(seoyeon, dmChannel, 9, 20,
        _t('지호야, 어디야? 괜찮아?', 'Jiho, where are you? Are you OK?'),
        recipientId: myPeerId),
    _mine(dmChannel, 9, 21,
        _t('나 괜찮아. 시청역 2번 출구 쪽이야.', "I'm fine. I'm near City Hall station, exit 2."),
        recipientId: seoyeon.id),
    _from(seoyeon, dmChannel, 9, 22,
        _t('엄마랑 체육관 대피소야. 전화가 안 돼.', "At the gym shelter with Mom. Calls won't connect."),
        recipientId: myPeerId),
    _mine(dmChannel, 9, 23,
        _t('20분 안에 그쪽으로 갈게. 거기 있어.', "I'll be there in 20 minutes. Stay put."),
        recipientId: seoyeon.id),
    _from(seoyeon, dmChannel, 9, 24,
        _t('응, 조심해서 와. 배터리 아껴.', 'OK, be careful. Save your battery.'),
        recipientId: myPeerId),
  ];

  bool _inEmergency(MeshMessage m) => m.channelId == emergency;

  /// The preview opens on the emergency channel with only its first
  /// message; the rest arrive on camera.
  List<MeshMessage> get previewOpening => [
        for (final m in messages)
          if (!_inEmergency(m) || m == messages.firstWhere(_inEmergency)) m,
      ];

  List<MeshMessage> get previewArrivals =>
      messages.where(_inEmergency).skip(1).take(4).toList();

  static MeshPeer _peer(String id, String nickname, int rssi) =>
      MeshPeer(id: id, nickname: nickname, rssi: rssi, isConnected: true);

  static DateTime _today(int hour, int minute) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  int _seq = 0;

  MeshMessage _from(MeshPeer peer, String channelId, int hour, int minute,
          String content, {String? recipientId}) =>
      MeshMessage(
        id: 'demo-${_seq++}',
        channelId: channelId,
        senderId: peer.id,
        senderNickname: peer.nickname,
        content: content,
        timestamp: _today(hour, minute),
        recipientId: recipientId,
        deliveryStatus: DeliveryStatus.delivered,
      );

  MeshMessage _mine(String channelId, int hour, int minute, String content,
          {String? recipientId}) =>
      MeshMessage(
        id: 'demo-${_seq++}',
        channelId: channelId,
        senderId: myPeerId,
        senderNickname: myNickname,
        content: content,
        timestamp: _today(hour, minute),
        recipientId: recipientId,
        deliveryStatus: DeliveryStatus.delivered,
      );
}
