// Fragmentation of packets that do not fit one BLE write.
//
// Design
//
// The unit that is split is the complete, signed inner packet exactly as it
// would have gone out in one write. Each piece travels as the payload of an
// ordinary MeshPacket of type fragmentStart / fragmentContinue / fragmentEnd:
//
//   [8 bytes] set id   first 8 bytes of SHA-256(inner packet bytes, with
//                      the TTL byte set to zero)
//   [1 byte]  index    0-based
//   [1 byte]  total    2..maxFragments
//   [N bytes] chunk    1..chunkSize bytes of the inner packet
//
// The fragment packet carries the origin's sender ID, the inner packet's
// timestamp, no recipient, and the origin's own signature.
//
// Why each fragment is signed by the origin: v1.0.1 nodes parse the three
// fragment types (the enum already had them), drop any non-announce,
// non-keyExchange packet without a signature, verify the signature against
// the claimed sender's key when they know it, ignore the content, and then
// relay the packet like any other. A signed fragment therefore crosses
// v1.0.1 relays; an unsigned one stops at the first. Only the origin can
// produce that signature, so only the origin fragments: a relay forwards
// fragments as they are and never splits a packet itself.
//
// Why 182 bytes: a link to a v1.0.1 Android peer may sit at ATT MTU 185,
// which carries 182 bytes per write. A fragment has to fit the smallest
// link on its whole path, not just the first hop, so every fragment is
// sized for that. 182 - 86 (header, sender, signature) - 10 (fragment
// header) leaves 86 bytes of inner packet per fragment.
//
// Why the set id is a hash of the inner bytes: the reassembler can check
// the result without trusting any single fragment, and two different
// packets from one sender cannot share a set. The TTL byte is left out of
// the hash because it is the one byte a relay changes: a node that received
// the packet whole (over large-MTU links) computes the same set id and does
// not collect the fragments again.
//
// What the receiver trusts: nothing in the fragment layer, and it does not
// check fragment signatures as they arrive. A 1,500-byte message is about
// 20 fragments, and a check for each would use up the signature-check
// budget of a link after a handful of long messages. Instead:
// - The reassembled bytes must hash to the set id, and then go through the
//   normal receive pipeline as one packet. The inner packet's own
//   signature decides delivery: one check per message.
// - Anyone can send a fragment carrying a genuine set id and junk, and
//   relays pass it on. So a set is not thrown away when its bytes do not
//   hash: each index keeps up to two different candidates, and completion
//   tries the combinations (bounded) until one hashes to the set id.
// - Only when a fragment differs from what is already stored for its index,
//   and the sender's key is known, is its signature checked. A valid one
//   replaces the candidates and pins the index; an invalid one is dropped.
//   Forgeries thus cost a check each at most, never the genuine traffic.
// What is left: for a sender whose key is not known yet (or with the check
// budget spent), two forged fragments for one index that both arrive before
// the genuine one, or forgeries on more than four indices, still stop that
// set here. The inner packet could not be verified in that state either.
//
// The three types are redundant with index/total and are validated against
// them; they are used because they are the types reserved for this.

import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart' as crypto_lib;

import '../constants.dart';
import 'message_type.dart';
import 'packet.dart';

/// Sizes and the split itself.
class Fragmentation {
  Fragmentation._();

  /// Largest packet sent in one piece, and the size no fragment exceeds.
  static const int maxFrameSize = MeshConstants.defaultMtu;

  /// Bytes of a signed, recipient-less packet that are not payload.
  static const int _packetOverhead = MeshConstants.headerSize +
      MeshConstants.peerIdLength +
      MeshConstants.signatureLength;

  /// Inner packet bytes per fragment.
  static const int chunkSize =
      maxFrameSize - _packetOverhead - Fragment.headerSize;

  /// Most fragments in one set.
  static const int maxFragments = 24;

  /// Largest inner packet that can be fragmented (2064 bytes). Room for the
  /// chat box limit of 500 Korean characters (about 1,500 bytes of UTF-8)
  /// with packet, channel and encryption overhead.
  static const int maxInnerSize = chunkSize * maxFragments;

  static bool isFragment(MessageType type) =>
      type == MessageType.fragmentStart ||
      type == MessageType.fragmentContinue ||
      type == MessageType.fragmentEnd;

  static MessageType _typeFor(int index, int total) => index == 0
      ? MessageType.fragmentStart
      : index == total - 1
          ? MessageType.fragmentEnd
          : MessageType.fragmentContinue;

  /// Offset of the TTL byte in a serialized packet.
  static const int _ttlOffset = 2;

  static Uint8List _setIdOf(Uint8List inner) {
    final hashed = Uint8List.fromList(inner);
    if (hashed.length > _ttlOffset) hashed[_ttlOffset] = 0;
    return Uint8List.fromList(crypto_lib.sha256
        .convert(hashed)
        .bytes
        .sublist(0, Fragment.setIdLength));
  }

  /// Sender ID and set id of the set that carries [packet], as hex joined
  /// by ':', or null when the packet fits one write and is never
  /// fragmented. The same for every relayed copy of the packet.
  static String? setKeyOf(MeshPacket packet) {
    final size = MeshConstants.headerSize +
        MeshConstants.peerIdLength * (packet.recipientId == null ? 1 : 2) +
        packet.payload.length +
        (packet.signature == null ? 0 : MeshConstants.signatureLength);
    if (size <= maxFrameSize) return null;
    final bytes = packet.toBinaryData();
    if (bytes == null) return null;
    return '${hex.encode(packet.senderId)}:${hex.encode(_setIdOf(bytes))}';
  }

  /// Splits the serialized signed packet [inner] into unsigned fragment
  /// packets, in order. The caller signs each one. Returns null when [inner]
  /// fits one write (send it as it is) or is larger than [maxInnerSize].
  static List<MeshPacket>? split(
    Uint8List inner, {
    required Uint8List senderId,
    required int timestamp,
  }) {
    if (inner.length <= maxFrameSize || inner.length > maxInnerSize) {
      return null;
    }
    final setId = _setIdOf(inner);
    final total = (inner.length + chunkSize - 1) ~/ chunkSize;
    return [
      for (var i = 0; i < total; i++)
        MeshPacket(
          type: _typeFor(i, total),
          senderId: senderId,
          timestamp: timestamp,
          payload: (BytesBuilder()
                ..add(setId)
                ..addByte(i)
                ..addByte(total)
                ..add(Uint8List.sublistView(inner, i * chunkSize,
                    i == total - 1 ? inner.length : (i + 1) * chunkSize)))
              .toBytes(),
        ),
    ];
  }
}

/// One parsed fragment.
class Fragment {
  Fragment._(this.setIdBytes, this.index, this.total, this.chunk);

  static const int setIdLength = 8;
  static const int headerSize = setIdLength + 2;

  final Uint8List setIdBytes;
  final int index;
  final int total;
  final Uint8List chunk;

  late final String setId = hex.encode(setIdBytes);

  /// Parses the payload of a fragment packet. Returns null for anything
  /// that is not a well-formed fragment; never throws.
  static Fragment? parse(MeshPacket packet) {
    if (!Fragmentation.isFragment(packet.type)) return null;
    if (packet.recipientId != null) return null;
    final payload = packet.payload;
    final chunkLength = payload.length - headerSize;
    if (chunkLength < 1 || chunkLength > Fragmentation.chunkSize) return null;
    final index = payload[setIdLength];
    final total = payload[setIdLength + 1];
    if (total < 2 || total > Fragmentation.maxFragments) return null;
    if (index >= total) return null;
    if (packet.type != Fragmentation._typeFor(index, total)) return null;
    return Fragment._(
      Uint8List.sublistView(payload, 0, setIdLength),
      index,
      total,
      Uint8List.sublistView(payload, headerSize),
    );
  }
}

class _FragmentSet {
  _FragmentSet(this.link, this.total, this.startedAt)
      : candidates = List.generate(total, (_) => <Uint8List>[]),
        pinned = List.filled(total, false);

  /// Arrival link of the first fragment; the set counts against its cap.
  final String link;
  final int total;
  final DateTime startedAt;

  /// Different chunks seen for each index, at most
  /// [Reassembler.maxCandidatesPerIndex]. Exactly one for a pinned index.
  final List<List<Uint8List>> candidates;

  /// Indices whose chunk came from a fragment with a verified signature.
  final List<bool> pinned;
  int bytes = 0;
}

/// Collects fragments into inner packets.
///
/// Input is untrusted, so everything is bounded: sets per arrival link,
/// sets in total, buffered bytes, fragments per set (by [Fragment.parse]),
/// candidates per index, combinations tried and the lifetime of a set. A
/// set that would exceed a cap pushes out an older one; a link that floods
/// pushes out its own sets first.
class Reassembler {
  Reassembler({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// Unfinished sets whose first fragment arrived over one link.
  static const int maxSetsPerLink = 4;

  /// Unfinished sets over all links.
  static const int maxSets = 12;

  /// Chunk bytes buffered over all sets.
  static const int maxBufferedBytes = 16 * 1024;

  /// Lifetime of a set, counted from its first fragment. Not extended by
  /// later fragments, so a slow drip cannot keep a set alive.
  static const int timeoutSeconds = 30;

  /// Different unverified chunks kept for one index.
  static const int maxCandidatesPerIndex = 2;

  /// Most candidate combinations hashed when a fragment arrives (one
  /// SHA-256 over at most [Fragmentation.maxInnerSize] bytes each).
  static const int maxCombinations = 16;

  /// Sender ID + set id + total -> set, oldest first (insertion order). The
  /// total is part of the key so a fragment that lies about it lands in a
  /// set of its own and cannot claim the genuine one.
  final Map<String, _FragmentSet> _sets = {};
  int _bufferedBytes = 0;

  int get pendingSets => _sets.length;
  int get bufferedBytes => _bufferedBytes;

  static String _key(Fragment f, String senderId) =>
      '$senderId:${f.setId}:${f.total}';

  /// Whether a different chunk is already stored for [fragment]'s index and
  /// that index is not pinned: the case in which checking the fragment's
  /// signature settles which chunk is genuine.
  bool conflicts(Fragment fragment, String senderId) {
    final set = _sets[_key(fragment, senderId)];
    if (set == null || set.pinned[fragment.index]) return false;
    final candidates = set.candidates[fragment.index];
    return candidates.isNotEmpty &&
        !candidates.any((c) => _equal(c, fragment.chunk));
  }

  /// Adds [fragment] from [senderId], received over [link]. Returns the
  /// inner packet bytes when the set now has a chunk for every index and
  /// some combination of the stored candidates hashes to the set id,
  /// otherwise null. A set whose bytes do not hash is kept: a later
  /// fragment may bring the chunk that was missing.
  ///
  /// [verified] says the fragment's signature was checked against the
  /// sender's key. Its chunk then replaces every candidate for the index
  /// and the index accepts nothing else. An unverified fragment is stored
  /// as one more candidate if there is room and its index is not pinned.
  Uint8List? add(Fragment fragment, String senderId, String link,
      {bool verified = false}) {
    sweep();
    final key = _key(fragment, senderId);
    var set = _sets[key];
    if (set == null) {
      if (_count(link) >= maxSetsPerLink) _evict(link: link);
      if (_sets.length >= maxSets) _evict();
      set = _sets[key] = _FragmentSet(link, fragment.total, _now());
    }
    final candidates = set.candidates[fragment.index];
    if (set.pinned[fragment.index]) return null;
    if (verified) {
      for (final c in candidates) {
        set.bytes -= c.length;
        _bufferedBytes -= c.length;
      }
      candidates.clear();
      set.pinned[fragment.index] = true;
    } else if (candidates.length >= maxCandidatesPerIndex ||
        candidates.any((c) => _equal(c, fragment.chunk))) {
      return null;
    }
    final length = fragment.chunk.length;
    while (_bufferedBytes + length > maxBufferedBytes && _sets.length > 1) {
      _evict(keep: set);
    }
    candidates.add(fragment.chunk);
    set.bytes += length;
    _bufferedBytes += length;

    final bytes = _assemble(set, fragment.setId);
    if (bytes != null) _remove(key);
    return bytes;
  }

  /// The first combination of one candidate per index whose bytes hash to
  /// [setId], or null (an index is empty, there are more combinations than
  /// [maxCombinations], or none matches).
  static Uint8List? _assemble(_FragmentSet set, String setId) {
    var combinations = 1;
    for (final candidates in set.candidates) {
      combinations *= candidates.length;
      if (combinations == 0 || combinations > maxCombinations) return null;
    }
    for (var n = 0; n < combinations; n++) {
      final inner = BytesBuilder(copy: false);
      var pick = n;
      for (final candidates in set.candidates) {
        inner.add(candidates[pick % candidates.length]);
        pick ~/= candidates.length;
      }
      final bytes = inner.toBytes();
      if (hex.encode(Fragmentation._setIdOf(bytes)) == setId) return bytes;
    }
    return null;
  }

  /// Drops sets older than [timeoutSeconds].
  void sweep() {
    final now = _now();
    while (_sets.isNotEmpty &&
        now.difference(_sets.values.first.startedAt).inSeconds >=
            timeoutSeconds) {
      _remove(_sets.keys.first);
    }
  }

  void clear() {
    _sets.clear();
    _bufferedBytes = 0;
  }

  int _count(String link) => _sets.values.where((s) => s.link == link).length;

  /// Removes the oldest set of [link], or of the link holding the most sets
  /// when none is given. [keep] is never removed.
  void _evict({String? link, _FragmentSet? keep}) {
    var victim = link;
    if (victim == null) {
      final counts = <String, int>{};
      for (final s in _sets.values) {
        if (!identical(s, keep)) counts[s.link] = (counts[s.link] ?? 0) + 1;
      }
      var most = 0;
      counts.forEach((l, n) {
        if (n > most) {
          most = n;
          victim = l;
        }
      });
    }
    for (final entry in _sets.entries) {
      if (entry.value.link == victim && !identical(entry.value, keep)) {
        _remove(entry.key);
        return;
      }
    }
  }

  void _remove(String key) {
    final set = _sets.remove(key);
    if (set != null) _bufferedBytes -= set.bytes;
  }

  static bool _equal(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
