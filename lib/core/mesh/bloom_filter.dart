import 'dart:math';
import 'dart:typed_data';
import 'dart:convert';
import 'package:crypto/crypto.dart' as crypto_lib;

/// 메시지 중복 방지를 위한 블룸 필터
class BloomFilter {
  late Uint8List _bitArray;
  final int _size;
  final int _hashCount;
  int _insertCount = 0;
  final int _expectedSize;

  BloomFilter({
    required int expectedSize,
    double falsePositiveRate = 0.01,
  })  : _expectedSize = expectedSize,
        _size = _optimalSize(expectedSize, falsePositiveRate),
        _hashCount = _optimalHashCount(
            _optimalSize(expectedSize, falsePositiveRate), expectedSize) {
    _bitArray = Uint8List((_size / 8).ceil());
  }

  /// 요소 추가
  void add(String element) {
    final hashes = _getHashes(element);
    for (final hash in hashes) {
      final index = hash % _size;
      _bitArray[index ~/ 8] |= (1 << (index % 8));
    }
    _insertCount++;
  }

  /// 요소 존재 여부 확인 (false positive 가능)
  bool contains(String element) {
    final hashes = _getHashes(element);
    for (final hash in hashes) {
      final index = hash % _size;
      if ((_bitArray[index ~/ 8] & (1 << (index % 8))) == 0) {
        return false;
      }
    }
    return true;
  }

  /// 다수 요소 일괄 추가
  void bulkAdd(Iterable<String> elements) {
    for (final element in elements) {
      add(element);
    }
  }

  /// 회전 필요 여부
  bool get needsRotation => _insertCount > _expectedSize;

  List<int> _getHashes(String element) {
    final data = utf8.encode(element);
    final hash1 = crypto_lib.sha256.convert(data);
    final hash2 = crypto_lib.sha256.convert([...data, 0x01]);

    final h1 = _bytesToInt(hash1.bytes.sublist(0, 4));
    final h2 = _bytesToInt(hash2.bytes.sublist(0, 4));

    return List.generate(
        _hashCount, (i) => ((h1 + i * h2) & 0x7FFFFFFF));
  }

  int _bytesToInt(List<int> bytes) {
    return (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
  }

  static int _optimalSize(int expectedSize, double falsePositiveRate) {
    return (-(expectedSize * log(falsePositiveRate)) / (log(2) * log(2)))
        .ceil();
  }

  static int _optimalHashCount(int size, int expectedSize) {
    return max(1, ((size / expectedSize) * log(2)).round());
  }
}
