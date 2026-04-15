/// 채널 유형
enum ChannelType {
  lobby,
  userCreated,
  privateChat,
  emergency,
}

/// 메시 네트워크 채널 모델
class MeshChannel {
  final String id;
  final ChannelType type;
  Set<String> participants;
  bool isPasswordProtected;
  String? creatorId;
  int messageCount;
  DateTime lastActivity;

  MeshChannel({
    required this.id,
    required this.type,
    Set<String>? participants,
    this.isPasswordProtected = false,
    this.creatorId,
    this.messageCount = 0,
    DateTime? lastActivity,
  })  : participants = participants ?? {},
        lastActivity = lastActivity ?? DateTime.now();

  String get displayName {
    switch (type) {
      case ChannelType.lobby:
        return '로비';
      case ChannelType.userCreated:
        return id;
      case ChannelType.privateChat:
        return id.replaceAll('@', '');
      case ChannelType.emergency:
        return '긴급: $id';
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is MeshChannel && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
