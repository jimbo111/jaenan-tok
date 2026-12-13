import 'dart:typed_data';
import 'package:crypto/crypto.dart' as crypto_lib;
import 'package:convert/convert.dart';

import '../constants.dart';
import 'message_type.dart';

/// BLE 메시 전송을 위한 바이너리 프로토콜 패킷
///
/// 패킷 레이아웃:
/// ```
/// [1 byte]   version (0x01)
/// [1 byte]   type (MessageType)
/// [1 byte]   ttl
/// [8 bytes]  timestamp (uint64 ms since epoch, big-endian)
/// [1 byte]   flags (bit 0: hasRecipient, bit 1: hasSignature, bit 2: isCompressed)
/// [2 bytes]  payload length (uint16 big-endian)
/// [8 bytes]  senderID
/// [8 bytes]  recipientID (optional)
/// [N bytes]  payload (variable)
/// [64 bytes] signature (optional, Ed25519)
/// ```
class MeshPacket {
  final int version = MeshConstants.protocolVersion;
  final MessageType type;
  final int ttl;
  final int timestamp;
  final Uint8List senderId;
  final Uint8List? recipientId;
  final Uint8List payload;
  final Uint8List? signature;
  final bool isCompressed;

  MeshPacket({
    required this.type,
    int? ttl,
    int? timestamp,
    required this.senderId,
    this.recipientId,
    required this.payload,
    this.signature,
    this.isCompressed = false,
  })  : ttl = ttl ?? MeshConstants.defaultTtl,
        timestamp = timestamp ??
            DateTime.now().millisecondsSinceEpoch;

  int get flags {
    int f = 0;
    if (recipientId != null) f |= 0x01;
    if (signature != null) f |= 0x02;
    if (isCompressed) f |= 0x04;
    return f;
  }

  /// 고유 메시지 식별자 (SHA256 해시)
  ///
  /// Computed once and cached: the receive path reads it for both the dedup
  /// check and the dedup mark, and every field it covers is final.
  late final String messageId = _computeMessageId();

  String _computeMessageId() {
    final data = BytesBuilder();
    data.addByte(type.value);
    data.add(senderId);
    data.add(_int64BigEndian(timestamp));
    data.add(payload);
    final hash = crypto_lib.sha256.convert(data.toBytes());
    return hex.encode(hash.bytes);
  }

  /// Identifier of this exact signed packet: every signed field plus the
  /// signature. Two packets share it only if signature verification gives
  /// the same result for both, so a forged or tampered copy (same
  /// [messageId], different signature or recipient) gets its own id and
  /// cannot stand in for the genuine packet in dedup.
  late final String signedId = _computeSignedId();

  String _computeSignedId() {
    final data = BytesBuilder();
    data.add(dataToSign);
    if (signature != null) data.add(signature!);
    return hex.encode(crypto_lib.sha256.convert(data.toBytes()).bytes);
  }

  /// 패킷을 바이너리 데이터로 변환
  Uint8List? toBinaryData() {
    // The header stores ttl in one byte and the payload length in two.
    // Writing larger values would silently keep only the low bits and
    // produce a packet that every receiver mis-parses.
    if (ttl < 0 || ttl > 0xFF) return null;
    if (payload.length > MeshConstants.maxPayloadSize) return null;

    final builder = BytesBuilder();

    builder.addByte(version);
    builder.addByte(type.value);
    builder.addByte(ttl);
    builder.add(_int64BigEndian(timestamp));
    builder.addByte(flags);
    builder.add(_uint16BigEndian(payload.length));

    if (senderId.length != MeshConstants.peerIdLength) return null;
    builder.add(senderId);

    if (recipientId != null) {
      if (recipientId!.length != MeshConstants.peerIdLength) return null;
      builder.add(recipientId!);
    }

    builder.add(payload);

    if (signature != null) {
      if (signature!.length != MeshConstants.signatureLength) return null;
      builder.add(signature!);
    }

    return builder.toBytes();
  }

  /// 바이너리 데이터에서 패킷 파싱
  static MeshPacket? fromBinaryData(Uint8List data) {
    if (data.length < MeshConstants.headerSize) return null;

    int offset = 0;

    final version = data[offset];
    offset += 1;
    if (version != MeshConstants.protocolVersion) return null;

    final typeRaw = data[offset];
    offset += 1;
    final type = MessageType.fromValue(typeRaw);
    if (type == null) return null;

    final ttl = data[offset];
    offset += 1;

    final timestamp = _readInt64BigEndian(data, offset);
    offset += 8;

    final flags = data[offset];
    offset += 1;
    final hasRecipient = (flags & 0x01) != 0;
    final hasSignature = (flags & 0x02) != 0;
    final isCompressed = (flags & 0x04) != 0;

    final payloadLength = _readUint16BigEndian(data, offset);
    offset += 2;

    if (data.length < offset + MeshConstants.peerIdLength) return null;
    final senderId =
        Uint8List.fromList(data.sublist(offset, offset + MeshConstants.peerIdLength));
    offset += MeshConstants.peerIdLength;

    Uint8List? recipientId;
    if (hasRecipient) {
      if (data.length < offset + MeshConstants.peerIdLength) return null;
      recipientId =
          Uint8List.fromList(data.sublist(offset, offset + MeshConstants.peerIdLength));
      offset += MeshConstants.peerIdLength;
    }

    if (data.length < offset + payloadLength) return null;
    final payload =
        Uint8List.fromList(data.sublist(offset, offset + payloadLength));
    offset += payloadLength;

    Uint8List? signature;
    if (hasSignature) {
      if (data.length < offset + MeshConstants.signatureLength) return null;
      signature = Uint8List.fromList(
          data.sublist(offset, offset + MeshConstants.signatureLength));
      offset += MeshConstants.signatureLength;
    }

    return MeshPacket(
      type: type,
      ttl: ttl,
      timestamp: timestamp,
      senderId: senderId,
      recipientId: recipientId,
      payload: payload,
      signature: signature,
      isCompressed: isCompressed,
    );
  }

  /// TTL을 1 감소시킨 새 패킷 반환
  MeshPacket decrementTtl() => withTtl(ttl > 0 ? ttl - 1 : 0);

  /// The same packet with another TTL (the TTL is not signed).
  MeshPacket withTtl(int ttl) {
    return MeshPacket(
      type: type,
      ttl: ttl,
      timestamp: timestamp,
      senderId: senderId,
      recipientId: recipientId,
      payload: payload,
      signature: signature,
      isCompressed: isCompressed,
    );
  }

  /// 서명할 데이터 생성
  Uint8List get dataToSign {
    final builder = BytesBuilder();
    builder.addByte(version);
    builder.addByte(type.value);
    builder.add(_int64BigEndian(timestamp));
    builder.add(senderId);
    if (recipientId != null) builder.add(recipientId!);
    builder.add(payload);
    return builder.toBytes();
  }

  /// 서명이 포함된 새 패킷 생성
  MeshPacket withSignature(Uint8List sig) {
    return MeshPacket(
      type: type,
      ttl: ttl,
      timestamp: timestamp,
      senderId: senderId,
      recipientId: recipientId,
      payload: payload,
      signature: sig,
      isCompressed: isCompressed,
    );
  }

  // -- 유틸리티 --

  static Uint8List _int64BigEndian(int value) {
    final data = ByteData(8);
    data.setInt64(0, value, Endian.big);
    return data.buffer.asUint8List();
  }

  static Uint8List _uint16BigEndian(int value) {
    final data = ByteData(2);
    data.setUint16(0, value, Endian.big);
    return data.buffer.asUint8List();
  }

  static int _readInt64BigEndian(Uint8List data, int offset) {
    final bd = ByteData.sublistView(data, offset, offset + 8);
    return bd.getInt64(0, Endian.big);
  }

  static int _readUint16BigEndian(Uint8List data, int offset) {
    final bd = ByteData.sublistView(data, offset, offset + 2);
    return bd.getUint16(0, Endian.big);
  }
}
