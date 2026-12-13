// Fragmentation of packets that do not fit one BLE write.
//
// Design
//
// The unit that is split is the complete, signed inner packet exactly as it
// would have gone out in one write. Each piece travels as the payload of an
// ordinary MeshPacket of type fragmentStart / fragmentContinue / fragmentEnd:
//
//   [8 bytes] set id   first 8 bytes of SHA-256(inner packet bytes)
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
// the result without trusting any single fragment, two different packets
// from one sender cannot share a set, and a retransmission of the same
// packet lands in the same set.
//
// What the receiver trusts: nothing in the fragment layer. A fragment's
// signature is checked when the sender's key is known and the check budget
// allows, which keeps a third party from poisoning a known sender's set,
// but reassembly does not depend on it. The reassembled bytes go through
// the normal receive pipeline as one packet, and it is the inner packet's
// own signature that decides delivery.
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

  static Uint8List _setIdOf(Uint8List inner) => Uint8List.fromList(
      crypto_lib.sha256.convert(inner).bytes.sublist(0, Fragment.setIdLength));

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
      : chunks = List<Uint8List?>.filled(total, null);

  /// Arrival link of the first fragment; the set counts against its cap.
  final String link;
  final int total;
  final DateTime startedAt;
  final List<Uint8List?> chunks;
  int received = 0;
  int bytes = 0;
}

/// Collects fragments into inner packets.
///
/// Input is untrusted, so everything is bounded: sets per arrival link,
/// sets in total, buffered bytes, fragments per set (by [Fragment.parse])
/// and the lifetime of a set. A set that would exceed a cap pushes out an
/// older one; a link that floods pushes out its own sets first.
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

  /// Sender ID + set id -> set, oldest first (insertion order).
  final Map<String, _FragmentSet> _sets = {};
  int _bufferedBytes = 0;

  int get pendingSets => _sets.length;
  int get bufferedBytes => _bufferedBytes;

  /// Adds [fragment] from [senderId], received over [link]. Returns the
  /// inner packet bytes when this fragment completes its set and the bytes
  /// hash to the set id, otherwise null.
  ///
  /// The first fragment stored for an index wins: a repeat or a different
  /// fragment for that index is ignored, as is one that disagrees with the
  /// set on the total.
  Uint8List? add(Fragment fragment, String senderId, String link) {
    sweep();
    final key = '$senderId:${fragment.setId}';
    var set = _sets[key];
    if (set == null) {
      if (_count(link) >= maxSetsPerLink) _evict(link: link);
      if (_sets.length >= maxSets) _evict();
      set = _sets[key] = _FragmentSet(link, fragment.total, _now());
    } else if (set.total != fragment.total ||
        set.chunks[fragment.index] != null) {
      return null;
    }
    final length = fragment.chunk.length;
    while (_bufferedBytes + length > maxBufferedBytes && _sets.length > 1) {
      _evict(keep: set);
    }

    set.chunks[fragment.index] = fragment.chunk;
    set.received++;
    set.bytes += length;
    _bufferedBytes += length;
    if (set.received < set.total) return null;

    _remove(key);
    final inner = BytesBuilder(copy: false);
    for (final chunk in set.chunks) {
      inner.add(chunk!);
    }
    final bytes = inner.toBytes();
    return hex.encode(Fragmentation._setIdOf(bytes)) == fragment.setId
        ? bytes
        : null;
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
}
