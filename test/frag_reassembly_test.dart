import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/protocol/fragmentation.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';

import 'frag_support.dart';

final _sender = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
const _senderId = '0102030405060708';

List<MeshPacket> _split(Uint8List inner) =>
    Fragmentation.split(inner, senderId: _sender, timestamp: 1000)!;

List<Fragment> _fragments(Uint8List inner) =>
    [for (final p in _split(inner)) Fragment.parse(p)!];

MeshPacket _raw(MessageType type, List<int> payload) => MeshPacket(
    type: type, senderId: _sender, payload: Uint8List.fromList(payload));

void main() {
  group('split', () {
    test('round trip at several sizes up to the cap', () {
      for (final size in [
        Fragmentation.maxFrameSize + 1,
        Fragmentation.chunkSize * 3,
        500,
        1000,
        1777,
        Fragmentation.maxInnerSize,
      ]) {
        final inner = patternBytes(size, size);
        final packets = _split(inner);
        final reassembler = Reassembler();

        Uint8List? out;
        for (final packet in packets) {
          expect(out, isNull, reason: 'completed early at $size');
          out = reassembler.add(Fragment.parse(packet)!, _senderId, 'c:a');
        }
        expect(out, inner, reason: 'size $size');
        expect(reassembler.pendingSets, 0);
        expect(reassembler.bufferedBytes, 0);
      }
    });

    test('every signed fragment fits one v1.0.1-sized write', () {
      final packets = _split(patternBytes(Fragmentation.maxInnerSize));
      expect(packets.length, Fragmentation.maxFragments);
      for (final packet in packets) {
        final signed = packet.withSignature(Uint8List(64));
        expect(signed.toBinaryData()!.length,
            lessThanOrEqualTo(MeshConstants.defaultMtu));
        expect(packet.recipientId, isNull);
        expect(packet.timestamp, 1000);
      }
      expect(packets.first.type, MessageType.fragmentStart);
      expect(packets.last.type, MessageType.fragmentEnd);
      expect(
          packets
              .sublist(1, packets.length - 1)
              .every((p) => p.type == MessageType.fragmentContinue),
          isTrue);
    });

    test('refuses a packet that fits one write or exceeds the cap', () {
      Object? split(int size) => Fragmentation.split(patternBytes(size),
          senderId: _sender, timestamp: 1);
      expect(split(Fragmentation.maxFrameSize), isNull);
      expect(split(Fragmentation.maxInnerSize + 1), isNull);
      expect(split(0), isNull);
    });
  });

  group('parse', () {
    final setId = List.filled(Fragment.setIdLength, 9);

    test('accepts a well-formed fragment', () {
      final f = Fragment.parse(
          _raw(MessageType.fragmentContinue, [...setId, 1, 3, 42]))!;
      expect((f.index, f.total), (1, 3));
      expect(f.chunk, [42]);
    });

    test('rejects malformed fragments without throwing', () {
      final bad = <MeshPacket>[
        _raw(MessageType.message, [...setId, 0, 2, 1]),
        _raw(MessageType.fragmentStart, []),
        _raw(MessageType.fragmentStart, [...setId, 0, 2]), // no chunk
        _raw(MessageType.fragmentStart, [...setId, 0, 1, 1]), // total < 2
        _raw(MessageType.fragmentStart, [...setId, 0, 0, 1]),
        _raw(MessageType.fragmentContinue, [...setId, 5, 3, 1]), // index
        _raw(MessageType.fragmentStart, [...setId, 1, 3, 1]), // type/index
        _raw(MessageType.fragmentContinue, [...setId, 0, 3, 1]),
        _raw(MessageType.fragmentContinue, [...setId, 2, 3, 1]),
        _raw(MessageType.fragmentEnd, [...setId, 1, 3, 1]),
        _raw(MessageType.fragmentStart,
            [...setId, 0, Fragmentation.maxFragments + 1, 1]),
        _raw(MessageType.fragmentStart,
            [...setId, 0, 2, ...List.filled(Fragmentation.chunkSize + 1, 0)]),
        MeshPacket(
          type: MessageType.fragmentStart,
          senderId: _sender,
          recipientId: _sender,
          payload: Uint8List.fromList([...setId, 0, 2, 1]),
        ),
      ];
      for (final packet in bad) {
        expect(Fragment.parse(packet), isNull);
      }
    });
  });

  group('Reassembler', () {
    late DateTime now;
    late Reassembler reassembler;

    setUp(() {
      now = DateTime(2026);
      reassembler = Reassembler(now: () => now);
    });

    Uint8List? addAll(Iterable<Fragment> fragments, {String link = 'c:a'}) {
      Uint8List? out;
      for (final f in fragments) {
        out = reassembler.add(f, _senderId, link) ?? out;
      }
      return out;
    }

    test('out-of-order and duplicated fragments still complete once', () {
      final inner = patternBytes(900);
      final fragments = _fragments(inner);
      final shuffled = [
        ...fragments.reversed.take(4),
        ...fragments.reversed.take(4), // duplicates
        ...fragments,
      ];

      final completions = [
        for (final f in shuffled) reassembler.add(f, _senderId, 'c:a'),
      ].whereType<Uint8List>().toList();

      // The set completes once; what is fed after that starts a new set
      // that never completes (the pipeline's dedup keeps those out anyway).
      expect(completions, [inner]);
    });

    test('a set with a missing fragment times out', () {
      final fragments = _fragments(patternBytes(600));
      addAll(fragments.skip(1));
      expect(reassembler.pendingSets, 1);

      now = now.add(const Duration(seconds: Reassembler.timeoutSeconds - 1));
      reassembler.sweep();
      expect(reassembler.pendingSets, 1);

      now = now.add(const Duration(seconds: 2));
      reassembler.sweep();
      expect(reassembler.pendingSets, 0);
      expect(reassembler.bufferedBytes, 0);

      // The straggler alone completes nothing.
      expect(reassembler.add(fragments.first, _senderId, 'c:a'), isNull);
    });

    test('the timeout runs from the first fragment, not the latest', () {
      final fragments = _fragments(patternBytes(600));
      for (final f in fragments.take(fragments.length - 1)) {
        reassembler.add(f, _senderId, 'c:a');
        now = now.add(const Duration(seconds: 7));
      }
      expect(reassembler.add(fragments.last, _senderId, 'c:a'), isNull);
    });

    test('a set whose bytes do not hash to its id is dropped', () {
      final fragments = _fragments(patternBytes(600));
      final bad = Fragment.parse(_raw(MessageType.fragmentContinue, [
        ...fragments.first.setIdBytes,
        1,
        fragments.length,
        ...List.filled(Fragmentation.chunkSize, 0xEE),
      ]))!;
      expect(bad.setId, fragments.first.setId);

      expect(addAll([fragments[0], bad, ...fragments.skip(2)]), isNull);
      expect(reassembler.pendingSets, 0);
      expect(reassembler.bufferedBytes, 0);
    });

    test('a conflicting fragment for a filled index is rejected', () {
      final inner = patternBytes(600);
      final fragments = _fragments(inner);
      final conflicting = Fragment.parse(_raw(MessageType.fragmentContinue, [
        ...fragments.first.setIdBytes,
        1,
        fragments.length,
        ...List.filled(Fragmentation.chunkSize, 0xEE),
      ]))!;

      reassembler.add(fragments[0], _senderId, 'c:a');
      reassembler.add(fragments[1], _senderId, 'c:a');
      final before = reassembler.bufferedBytes;
      reassembler.add(conflicting, _senderId, 'c:b');
      expect(reassembler.bufferedBytes, before);

      expect(addAll(fragments.skip(2)), inner);
    });

    test('a fragment that disagrees on the total is rejected', () {
      final inner = patternBytes(600);
      final fragments = _fragments(inner);
      final wrongTotal = Fragment.parse(_raw(MessageType.fragmentContinue, [
        ...fragments.first.setIdBytes,
        1,
        fragments.length + 1,
        ...fragments[1].chunk,
      ]))!;

      reassembler.add(fragments[0], _senderId, 'c:a');
      reassembler.add(wrongTotal, _senderId, 'c:a');
      expect(addAll(fragments.skip(1)), inner);
    });

    test('the same set id under two senders is two sets', () {
      final inner = patternBytes(600);
      final fragments = _fragments(inner);
      reassembler.add(fragments[0], 'aa', 'c:a');
      reassembler.add(fragments[0], 'bb', 'c:a');
      expect(reassembler.pendingSets, 2);
    });

    test('fragments of one set may arrive over different links', () {
      final inner = patternBytes(600);
      final fragments = _fragments(inner);
      reassembler.add(fragments[0], _senderId, 'c:a');
      expect(addAll(fragments.skip(1), link: 'p:b'), inner);
    });

    test('one link can hold only a few sets; its oldest goes first', () {
      final sets = [
        for (var i = 0; i <= Reassembler.maxSetsPerLink; i++)
          _fragments(patternBytes(600, i)),
      ];
      final quiet = _fragments(patternBytes(600, 99));
      reassembler.add(quiet[0], _senderId, 'c:quiet');
      for (final set in sets) {
        reassembler.add(set[0], _senderId, 'c:flood');
      }
      expect(reassembler.pendingSets, Reassembler.maxSetsPerLink + 1);

      // The flooding link lost its own oldest set, not the quiet link's.
      expect(addAll(sets.first.skip(1), link: 'c:flood'), isNull);
      expect(addAll(quiet.skip(1), link: 'c:quiet'), isNotNull);
      expect(addAll(sets.last.skip(1), link: 'c:flood'), isNotNull);
    });

    test('the total is capped; the link holding the most loses a set', () {
      final quiet = _fragments(patternBytes(600, 99));
      reassembler.add(quiet[0], _senderId, 'c:quiet');
      var seed = 0;
      for (var link = 0; reassembler.pendingSets < Reassembler.maxSets; link++) {
        for (var i = 0; i < Reassembler.maxSetsPerLink; i++) {
          reassembler.add(
              _fragments(patternBytes(600, seed++))[0], _senderId, 'c:$link');
        }
      }
      expect(reassembler.pendingSets, Reassembler.maxSets);

      final late = _fragments(patternBytes(600, 98));
      reassembler.add(late[0], _senderId, 'c:late');
      expect(reassembler.pendingSets, Reassembler.maxSets);
      expect(addAll(quiet.skip(1), link: 'c:quiet'), isNotNull);
      expect(addAll(late.skip(1), link: 'c:late'), isNotNull);
    });

    test('buffered bytes are capped', () {
      // Every set is one fragment short of complete.
      for (var i = 0; i < Reassembler.maxSets * 2; i++) {
        final fragments =
            _fragments(patternBytes(Fragmentation.maxInnerSize, i));
        addAll(fragments.skip(1), link: 'c:${i % Reassembler.maxSets}');
        expect(reassembler.bufferedBytes,
            lessThanOrEqualTo(Reassembler.maxBufferedBytes));
        expect(reassembler.pendingSets, lessThanOrEqualTo(Reassembler.maxSets));
      }
      expect(reassembler.pendingSets, greaterThan(1));
    });

    test('clear drops everything', () {
      addAll(_fragments(patternBytes(600)).skip(1));
      reassembler.clear();
      expect(reassembler.pendingSets, 0);
      expect(reassembler.bufferedBytes, 0);
    });
  });
}
