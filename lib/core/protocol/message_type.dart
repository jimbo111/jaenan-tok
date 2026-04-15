/// 바이너리 프로토콜 메시지 유형
enum MessageType {
  announce(0x01, '알림'),
  keyExchange(0x02, '키 교환'),
  leave(0x03, '나가기'),
  message(0x04, '메시지'),
  fragmentStart(0x05, '분할 시작'),
  fragmentContinue(0x06, '분할 계속'),
  fragmentEnd(0x07, '분할 끝'),
  channelAnnounce(0x08, '채널 알림'),
  channelRetention(0x09, '채널 보존'),
  deliveryAck(0x0A, '전달 확인'),
  deliveryStatusRequest(0x0B, '전달 상태 요청'),
  readReceipt(0x0C, '읽음 확인');

  final int value;
  final String description;
  const MessageType(this.value, this.description);

  static MessageType? fromValue(int value) {
    for (final type in MessageType.values) {
      if (type.value == value) return type;
    }
    return null;
  }
}
