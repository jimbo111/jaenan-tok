import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/ble/ble_mesh_service.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/protocol/fragmentation.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/safety/rate_limiter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'frag_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = BleMeshService.instance;
  late RecordingDelegate delegate;
  late List<MeshPacket> relayed;
  var nextId = 1;

  Future<RemotePeer> newPeer() =>
      RemotePeer.create([0xF0, 0, 0, 0, 0, 0, 0, nextId++]);

  Future<RemotePeer> knownPeer() async {
    final peer = await newPeer();
    await service.debugProcessPacket(await peer.sign(peer.announce()));
    relayed.clear();
    return peer;
  }

  // About 1,500 bytes of UTF-8, the chat box limit.
  final longText = '가나다라마' * 100;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await IdentityService.instance.initialize();
  });

  setUp(() async {
    await service.stop(); // drops sets left over from the test before
    delegate = RecordingDelegate();
    service.delegate = delegate;
    RateLimiter.instance.debugReset();
    relayed = [];
    service.relayEnabled = true;
    service.debugRelaySink = relayed.add;
  });
  tearDown(() {
    service.relayEnabled = false;
    service.debugRelaySink = null;
  });

  Future<void> feed(Iterable<MeshPacket> packets, {String? viaLink}) async {
    for (final p in packets) {
      await service.debugProcessPacket(p, viaLink: viaLink);
    }
  }

  test('a fragmented message is delivered exactly once via both paths',
      () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);
    expect(message.fragments.length, greaterThan(16));

    // Every fragment arrives on the Central and the Peripheral path at once.
    for (final f in message.fragments) {
      await Future.wait([
        service.debugProcessPacket(f, viaLink: peer.id),
        service.debugProcessPacket(f),
      ]);
    }
    // And the whole set once more.
    await feed(message.fragments);

    expect(delegate.messages.map((m) => m.content), [longText]);
    expect(delegate.messages.single.senderId, peer.id);
    expect(service.debugPendingFragmentSets, 0);
  });

  test('fragments split over the two paths and out of order complete',
      () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);
    final reversed = message.fragments.reversed.toList();

    await feed(reversed.where((f) => reversed.indexOf(f).isEven),
        viaLink: peer.id);
    await feed(reversed.where((f) => reversed.indexOf(f).isOdd));

    expect(delegate.messages.map((m) => m.content), [longText]);
  });

  test('the largest supported inner packet is delivered', () async {
    final peer = await knownPeer();
    // Signed packet overhead 86, channel id field 2 + 5.
    final text = 'x' * (Fragmentation.maxInnerSize - 86 - 2 - 5);
    final message = await peer.fragmented(text);
    expect(message.inner.toBinaryData()!.length, Fragmentation.maxInnerSize);
    expect(message.fragments.length, Fragmentation.maxFragments);

    await feed(message.fragments);
    expect(delegate.messages.single.content, text);
  });

  test('each fragment is relayed once with its TTL lowered', () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);

    await feed(message.fragments, viaLink: peer.id);
    await feed(message.fragments);

    final fragments =
        relayed.where((p) => Fragmentation.isFragment(p.type)).toList();
    expect(fragments.map((p) => p.signedId),
        message.fragments.map((p) => p.signedId));
    expect(
        fragments.every((p) => p.ttl == MeshConstants.defaultTtl - 1), isTrue);
    expect(delegate.messages, hasLength(1));
  });

  test('the reassembled packet is also relayed whole, once, with the hops '
      'its fragments have left', () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);
    // Three hops away: the fragments arrive with a TTL of 4.
    MeshPacket hops(MeshPacket p) =>
        p.decrementTtl().decrementTtl().decrementTtl();

    await feed(message.fragments.map(hops));
    // The whole packet turning up later over another path changes nothing.
    await service.debugProcessPacket(message.inner.decrementTtl());

    final whole = relayed.where((p) => p.signedId == message.inner.signedId);
    expect(whole, hasLength(1));
    expect(whole.single.ttl, MeshConstants.defaultTtl - 4);
    expect(whole.single.toBinaryData()!.length,
        greaterThan(Fragmentation.maxFrameSize));
    expect(delegate.messages, hasLength(1));
  });

  test('fragments count against the relay budget', () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);
    RateLimiter.instance.debugReset(); // the announce used one relay
    for (var i = 0; i < RateLimiter.maxRelaysPerMinute - 3; i++) {
      RateLimiter.instance.allowRelay();
    }

    await feed(message.fragments);

    // The first three fragments; nothing is left for the whole packet.
    expect(relayed.map((p) => p.signedId),
        message.fragments.take(3).map((p) => p.signedId));
    // Still delivered here.
    expect(delegate.messages, hasLength(1));
  });

  test('a set from a sender without a known key is held, then delivered '
      'once its announce arrives', () async {
    final peer = await newPeer();
    final message = await peer.fragmented(longText);

    await feed(message.fragments);
    expect(delegate.messages, isEmpty);
    // Relayed all the same, like any packet that cannot be checked yet.
    expect(relayed.where((p) => Fragmentation.isFragment(p.type)),
        hasLength(message.fragments.length));

    await service.debugProcessPacket(await peer.sign(peer.announce()));
    expect(delegate.messages.map((m) => m.content), [longText]);
  });

  test('the whole packet and its fragments deliver once, in either order',
      () async {
    final peer = await knownPeer();
    final first = await peer.fragmented('$longText 1');
    await service.debugProcessPacket(first.inner);
    await feed(first.fragments);

    final second = await peer.fragmented('$longText 2');
    await feed(second.fragments);
    await service.debugProcessPacket(second.inner);

    expect(delegate.messages.map((m) => m.content),
        ['$longText 1', '$longText 2']);
  });

  test('an unsigned fragment is dropped and not relayed', () async {
    final peer = await knownPeer();
    final inner = await peer.sign(peer.text(longText));
    final unsigned = Fragmentation.split(inner.toBinaryData()!,
        senderId: peer.idBytes, timestamp: inner.timestamp)!;

    await feed(unsigned);

    expect(delegate.messages, isEmpty);
    expect(relayed, isEmpty);
    expect(service.debugPendingFragmentSets, 0);
  });

  Future<MeshPacket> forgedCopy(RemotePeer signer, MeshPacket target,
          {int fill = 0xEE}) =>
      signer.sign(MeshPacket(
        type: target.type,
        senderId: target.senderId,
        timestamp: target.timestamp,
        payload: Uint8List.fromList([
          ...target.payload.sublist(0, Fragment.headerSize),
          ...List.filled(Fragmentation.chunkSize, fill),
        ]),
      ));

  test('one forged fragment does not stop delivery from a sender whose key '
      'is not known yet', () async {
    final peer = await newPeer();
    final attacker = await newPeer();
    final message = await peer.fragmented(longText);
    final forged = await forgedCopy(attacker, message.fragments[1]);

    await service.debugProcessPacket(message.fragments[0], viaLink: 'a');
    await service.debugProcessPacket(forged, viaLink: 'b');
    await feed(message.fragments.skip(1), viaLink: 'a');
    await service.debugProcessPacket(await peer.sign(peer.announce()));

    expect(delegate.messages.map((m) => m.content), [longText]);
  });

  test('forged fragments ahead of every genuine one do not stop delivery '
      'from a known sender, and cost a check only where they collide',
      () async {
    final peer = await knownPeer();
    final attacker = await newPeer();
    final message = await peer.fragmented(longText);
    RateLimiter.instance.debugReset();

    // Two forgeries per index, all before the genuine fragments.
    for (final target in message.fragments) {
      await service.debugProcessPacket(await forgedCopy(attacker, target));
      await service
          .debugProcessPacket(await forgedCopy(attacker, target, fill: 0xDD));
    }
    await feed(message.fragments);

    expect(delegate.messages.map((m) => m.content), [longText]);
  });

  test('a forged fragment that collides with a stored one from a known '
      'sender is dropped and not relayed', () async {
    final peer = await knownPeer();
    final attacker = await newPeer();
    final message = await peer.fragmented(longText);
    final forged = await forgedCopy(attacker, message.fragments[1]);

    await feed(message.fragments.take(2));
    await service.debugProcessPacket(forged);
    await feed(message.fragments.skip(2));

    expect(relayed.any((p) => p.signedId == forged.signedId), isFalse);
    expect(delegate.messages.map((m) => m.content), [longText]);
  });

  test('ten long messages from one neighbor do not hold its short messages',
      () async {
    final peer = await knownPeer();
    for (var i = 0; i < 10; i++) {
      await feed((await peer.fragmented('$longText $i')).fragments,
          viaLink: peer.id);
    }
    expect(delegate.messages, hasLength(10));

    await service.debugProcessPacket(await peer.sign(peer.text('short')),
        viaLink: peer.id);
    expect(delegate.messages.last.content, 'short');

    // One signature check per message, none per fragment.
    var left = 0;
    while (RateLimiter.instance.allowVerification('c:${peer.id}')) {
      left++;
    }
    // (The announce in knownPeer() arrived on the Peripheral path.)
    expect(left, RateLimiter.maxVerificationsPerLink - 11);
  });

  test('fragments of a packet that already arrived whole are not collected',
      () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);
    // Relayed whole over a large-MTU link: the TTL is lower by now.
    await service.debugProcessPacket(message.inner.decrementTtl());
    relayed.clear();

    await feed(message.fragments.take(5));
    expect(service.debugPendingFragmentSets, 0);
    // They are still passed on for peers behind small-MTU links.
    expect(relayed, hasLength(5));
    expect(delegate.messages, hasLength(1));
  });

  test('fragments of a set that completed are not collected again',
      () async {
    final peer = await knownPeer();
    final attacker = await newPeer();
    final message = await peer.fragmented(longText);
    await feed(message.fragments);

    await service
        .debugProcessPacket(await forgedCopy(attacker, message.fragments[1]));
    expect(service.debugPendingFragmentSets, 0);
  });

  test('fragments carrying another sender\'s packet deliver nothing',
      () async {
    final victim = await knownPeer();
    final wrapper = await knownPeer();
    final inner = await victim.sign(victim.text(longText));
    final fragments = [
      for (final f in Fragmentation.split(inner.toBinaryData()!,
          senderId: wrapper.idBytes, timestamp: inner.timestamp)!)
        await wrapper.sign(f),
    ];

    await feed(fragments);

    expect(delegate.messages, isEmpty);
  });

  test('reassembled bytes that are not a packet, or are a fragment again, '
      'are dropped without throwing', () async {
    final peer = await knownPeer();
    Future<List<MeshPacket>> wrap(Uint8List bytes) async => [
          for (final f in Fragmentation.split(bytes,
              senderId: peer.idBytes,
              timestamp: DateTime.now().millisecondsSinceEpoch)!)
            await peer.sign(f),
        ];

    await feed(await wrap(patternBytes(700)));

    final nested = await peer.sign(MeshPacket(
      type: MessageType.fragmentStart,
      senderId: peer.idBytes,
      payload: Uint8List.fromList(
          [...List.filled(Fragment.setIdLength, 1), 0, 2, ...patternBytes(300)]),
    ));
    await feed(await wrap(nested.toBinaryData()!));

    expect(delegate.messages, isEmpty);
    expect(service.debugPendingFragmentSets, 0);
  });

  test('fragments stamped outside the replay window are dropped', () async {
    final peer = await knownPeer();
    final old = DateTime.now().millisecondsSinceEpoch -
        (MeshConstants.messageExpirySeconds + 60) * 1000;
    final inner = await peer.sign(peer.text(longText, timestamp: old));
    final fragments = [
      for (final f in Fragmentation.split(inner.toBinaryData()!,
          senderId: peer.idBytes, timestamp: old)!)
        await peer.sign(f),
    ];

    await feed(fragments);

    expect(relayed, isEmpty);
    expect(service.debugPendingFragmentSets, 0);
  });

  test('one link cannot fill the reassembly buffers', () async {
    final attacker = await newPeer();
    for (var i = 0; i < Reassembler.maxSetsPerLink * 3; i++) {
      final message = await attacker.fragmented('$longText $i');
      await feed(message.fragments.skip(1), viaLink: 'flood');
    }
    expect(service.debugPendingFragmentSets, Reassembler.maxSetsPerLink);

    // A genuine message over another link still gets through.
    final peer = await knownPeer();
    await feed((await peer.fragmented(longText)).fragments, viaLink: peer.id);
    expect(delegate.messages.map((m) => m.content), [longText]);
  });

  test('stop() drops unfinished sets', () async {
    final peer = await knownPeer();
    final message = await peer.fragmented(longText);
    await feed(message.fragments.skip(1));
    expect(service.debugPendingFragmentSets, 1);

    await service.stop();
    expect(service.debugPendingFragmentSets, 0);

    await service.debugProcessPacket(message.fragments.first);
    expect(delegate.messages, isEmpty);
  });
}
