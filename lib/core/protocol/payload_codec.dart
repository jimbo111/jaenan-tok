import 'dart:convert';
import 'dart:typed_data';

/// 페이로드 인코딩/디코딩
///
/// 텍스트 메시지: [2B channelID length][channelID][message text]
/// 알림: [1B nickname length][nickname][32B public key][32B signing key]
/// 채널 알림: [2B channelID length][channelID][1B flags][optional key commitment]
class PayloadCodec {
  PayloadCodec._();

  // -- 인코딩 --

  /// 텍스트 메시지 페이로드 인코딩
  static Uint8List encodeTextMessage(String text, String channelId) {
    final builder = BytesBuilder();
    final channelData = utf8.encode(channelId);
    final bd = ByteData(2);
    bd.setUint16(0, channelData.length, Endian.big);
    builder.add(bd.buffer.asUint8List());
    builder.add(channelData);
    builder.add(utf8.encode(text));
    return builder.toBytes();
  }

  /// 알림 페이로드 인코딩
  static Uint8List encodeAnnounce({
    required String nickname,
    required Uint8List publicKey,
    required Uint8List signingPublicKey,
  }) {
    final builder = BytesBuilder();
    final nicknameData = utf8.encode(nickname);
    final truncated =
        nicknameData.length > 255 ? nicknameData.sublist(0, 255) : nicknameData;
    builder.addByte(truncated.length);
    builder.add(truncated);
    builder.add(publicKey);
    builder.add(signingPublicKey);
    return builder.toBytes();
  }

  /// 채널 알림 페이로드 인코딩
  static Uint8List encodeChannelAnnounce({
    required String channelId,
    required bool isProtected,
    Uint8List? keyCommitment,
  }) {
    final builder = BytesBuilder();
    final channelData = utf8.encode(channelId);
    final bd = ByteData(2);
    bd.setUint16(0, channelData.length, Endian.big);
    builder.add(bd.buffer.asUint8List());
    builder.add(channelData);
    int flags = 0;
    if (isProtected) flags |= 0x01;
    builder.addByte(flags);
    if (keyCommitment != null) {
      builder.add(keyCommitment);
    }
    return builder.toBytes();
  }

  // -- 디코딩 --

  /// 텍스트 메시지 페이로드 디코딩
  static ({String channelId, String text})? decodeTextMessage(Uint8List data) {
    try {
      if (data.length < 2) return null;
      int offset = 0;
      final bd = ByteData.sublistView(data, offset, offset + 2);
      final channelLength = bd.getUint16(0, Endian.big);
      offset += 2;
      if (data.length < offset + channelLength) return null;
      final channelId =
          utf8.decode(data.sublist(offset, offset + channelLength));
      offset += channelLength;
      final text = utf8.decode(data.sublist(offset));
      return (channelId: channelId, text: text);
    } catch (_) {
      return null; // 잘못된 UTF-8 또는 데이터 형식
    }
  }

  /// 알림 페이로드 디코딩
  static ({String nickname, Uint8List publicKey, Uint8List signingPublicKey})?
      decodeAnnounce(Uint8List data) {
    try {
      if (data.length < 65) return null;
      int offset = 0;
      final nicknameLength = data[offset];
      offset += 1;
      if (data.length < offset + nicknameLength + 64) return null;
      final nickname =
          utf8.decode(data.sublist(offset, offset + nicknameLength));
      offset += nicknameLength;
      final publicKey =
          Uint8List.fromList(data.sublist(offset, offset + 32));
      offset += 32;
      final signingPublicKey =
          Uint8List.fromList(data.sublist(offset, offset + 32));
      return (
        nickname: nickname,
        publicKey: publicKey,
        signingPublicKey: signingPublicKey,
      );
    } catch (_) {
      return null; // 잘못된 UTF-8 또는 데이터 형식
    }
  }

  /// 채널 알림 페이로드 디코딩
  static ({String channelId, bool isProtected})? decodeChannelAnnounce(
      Uint8List data) {
    try {
      if (data.length < 3) return null;
      int offset = 0;
      final bd = ByteData.sublistView(data, offset, offset + 2);
      final channelLength = bd.getUint16(0, Endian.big);
      offset += 2;
      if (data.length < offset + channelLength + 1) return null;
      final channelId =
          utf8.decode(data.sublist(offset, offset + channelLength));
      offset += channelLength;
      final flags = data[offset];
      final isProtected = (flags & 0x01) != 0;
      return (channelId: channelId, isProtected: isProtected);
    } catch (_) {
      return null;
    }
  }
}
