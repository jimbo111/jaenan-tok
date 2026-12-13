import 'package:uuid/uuid.dart';

/// 메시지 전달 상태
enum DeliveryStatus {
  sending,
  sent,
  delivered,
  read,
  failed,
  partiallyDelivered,
}

/// 메시지 콘텐츠 유형
enum ContentType {
  text,
  announce,
  system,
  command,
}

/// 메시 네트워크 메시지 모델
class MeshMessage {
  final String id;
  final String channelId;
  final String senderId;
  final String senderNickname;
  final String content;
  final DateTime timestamp;
  final String? recipientId;
  // Final so a status change replaces the message (see copyWith) instead of
  // mutating an instance already handed to the UI in an earlier snapshot.
  final DeliveryStatus deliveryStatus;
  final ContentType messageType;

  MeshMessage({
    String? id,
    required this.channelId,
    required this.senderId,
    required this.senderNickname,
    required this.content,
    DateTime? timestamp,
    this.recipientId,
    this.deliveryStatus = DeliveryStatus.sending,
    this.messageType = ContentType.text,
  })  : id = id ?? const Uuid().v4(),
        timestamp = timestamp ?? DateTime.now();

  /// Sender IDs of local join/leave system messages. Their content is the
  /// peer's nickname; the UI words the sentence in its own language.
  static const String systemJoinId = 'system:join';
  static const String systemLeaveId = 'system:leave';

  bool get isPrivate =>
      recipientId != null && recipientId != 'FFFFFFFFFFFFFFFF';

  bool get isBroadcast =>
      recipientId == null || recipientId == 'FFFFFFFFFFFFFFFF';

  MeshMessage copyWith({
    String? channelId,
    String? content,
    DeliveryStatus? deliveryStatus,
  }) {
    return MeshMessage(
      id: id,
      channelId: channelId ?? this.channelId,
      senderId: senderId,
      senderNickname: senderNickname,
      content: content ?? this.content,
      timestamp: timestamp,
      recipientId: recipientId,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      messageType: messageType,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is MeshMessage && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
