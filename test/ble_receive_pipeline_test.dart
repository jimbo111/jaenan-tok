import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/ble/ble_mesh_service.dart';
import 'package:jaenan_tok/core/crypto/encryption_service.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/protocol/message_type.dart';
import 'package:jaenan_tok/core/safety/rate_limiter.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/protocol/payload_codec.dart';
import 'package:jaenan_tok/models/bluetooth_state.dart';
import 'package:jaenan_tok/models/channel.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/models/peer.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingDelegate implements BleMeshDelegate {
  final List<MeshMessage> messages = [];
  final List<MeshPeer> connected = [];
  final List<String> disconnected = [];

  @override
  void onMessageReceived(MeshMessage message) => messages.add(message);
  @override
  void onPeerConnected(MeshPeer peer) => connected.add(peer);
  @override
  void onPeerDisconnected(String peerId) => disconnected.add(peerId);
  @override
  void onPeerListUpdated(List<MeshPeer> peers) {}
  @override
  void onChannelAnnounced(MeshChannel channel) {}
  @override
  void onBluetoothStateChanged(BleMeshBluetoothState state) {}
}

/// A remote peer with its own Ed25519 identity.
class _RemotePeer {
  _RemotePeer(this.idBytes, this.keyPair, this.signingPublicKey);

  final Uint8List idBytes;
  final SimpleKeyPair keyPair;
  final Uint8List signingPublicKey;

  String get id => hex.encode(idBytes);

  static Future<_RemotePeer> create(List<int> id) async {
    final keyPair = await Ed25519().newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    return _RemotePeer(
      Uint8List.fromList(id),
      keyPair,
      Uint8List.fromList(publicKey.bytes),
    );
  }

  Future<MeshPacket> sign(MeshPacket packet) async {
    final sig = await Ed25519().sign(packet.dataToSign, keyPair: keyPair);
    return packet.withSignature(Uint8List.fromList(sig.bytes));
  }

  MeshPacket announce(
      {String nickname = 'remote',
      Uint8List? signingKey,
      Uint8List? staticKey,
      int? timestamp}) {
    return MeshPacket(
      type: MessageType.announce,
      senderId: idBytes,
      timestamp: timestamp,
      payload: PayloadCodec.encodeAnnounce(
        nickname: nickname,
        publicKey: staticKey ?? Uint8List(32),
        signingPublicKey: signingKey ?? signingPublicKey,
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = BleMeshService.instance;
  late _RecordingDelegate delegate;
  var nextId = 1;

  Future<_RemotePeer> newPeer() =>
      _RemotePeer.create([0xA0, 0, 0, 0, 0, 0, 0, nextId++]);

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await IdentityService.instance.initialize();
  });

  setUp(() {
    delegate = _RecordingDelegate();
    service.delegate = delegate;
    // Budgets are process-wide and time-based; start each test with full ones.
    RateLimiter.instance.debugReset();
  });

  group('announce', () {
    test('signed announce registers the peer', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      expect(delegate.connected.map((p) => p.id), [peer.id]);
      expect(service.activePeers[peer.id]?.signingPublicKey,
          peer.signingPublicKey);
    });

    test('unsigned announce is rejected', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(peer.announce());

      expect(delegate.connected, isEmpty);
      expect(service.activePeers.containsKey(peer.id), isFalse);
    });

    test('announce signed by a key other than the one it carries is rejected',
        () async {
      final peer = await newPeer();
      final other = await newPeer();
      final forged = await other.sign(peer.announce());
      await service.debugProcessPacket(forged);

      expect(service.activePeers.containsKey(peer.id), isFalse);
    });

    test('a known peer ID cannot be re-announced with a different key',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      // Same peer ID, attacker's own key pair, correctly self-signed.
      final attacker = await _RemotePeer.create(peer.idBytes);
      await service.debugProcessPacket(
          await attacker.sign(attacker.announce(nickname: 'evil')));

      final tracked = service.activePeers[peer.id]!;
      expect(tracked.signingPublicKey, peer.signingPublicKey);
      expect(tracked.nickname, 'remote');
    });

    test('announce that changes the pinned static key is rejected', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      // Correct signing key, different X25519 static key.
      final changed = Uint8List(32)..[0] = 1;
      await service.debugProcessPacket(await peer
          .sign(peer.announce(nickname: 'renamed', staticKey: changed)));

      final tracked = service.activePeers[peer.id]!;
      expect(tracked.publicKey, Uint8List(32));
      expect(tracked.nickname, 'remote');
      expect(delegate.connected, hasLength(1));
    });

    test('our own announce looped back by a relay is ignored', () async {
      final identity = IdentityService.instance;
      final packet = MeshPacket(
        type: MessageType.announce,
        senderId: identity.myPeerIdBytes,
        payload: PayloadCodec.encodeAnnounce(
          nickname: identity.myNickname,
          publicKey: identity.staticPublicKey,
          signingPublicKey: identity.signingPublicKey,
        ),
      );
      final signed =
          packet.withSignature(await identity.sign(packet.dataToSign));
      await service.debugProcessPacket(signed, viaLink: 'somelink');

      expect(delegate.connected, isEmpty);
      expect(service.activePeers.containsKey(identity.myPeerId), isFalse);
    });
  });

  group('message', () {
    test('signed channel message from a known peer is delivered once',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      final packet = await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('hello', 'lobby'),
      ));
      // Same packet on both paths (Central notify + Peripheral write).
      await Future.wait([
        service.debugProcessPacket(packet, viaLink: peer.id),
        service.debugProcessPacket(packet),
      ]);

      expect(delegate.messages.map((m) => m.content), ['hello']);
      expect(delegate.messages.single.senderId, peer.id);
    });

    test('a sender without a nickname is shown by its peer ID prefix',
        () async {
      final peer = await newPeer();
      await service
          .debugProcessPacket(await peer.sign(peer.announce(nickname: '')));
      await service.debugProcessPacket(await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('hello', 'lobby'),
      )));

      expect(delegate.messages.single.senderNickname, peer.id.substring(0, 8));
    });

    test('message with a bad signature from a known peer is dropped',
        () async {
      final peer = await newPeer();
      final other = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      final forged = await other.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('forged', 'lobby'),
      ));
      await service.debugProcessPacket(forged);

      expect(delegate.messages, isEmpty);
    });

    test('DM-addressed packet is never accepted as plaintext', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      final identity = IdentityService.instance;
      final packet = await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        recipientId: identity.myPeerIdBytes,
        payload: PayloadCodec.encodeTextMessage(
            'plaintext dm', '@${identity.myPeerId}'),
      ));
      await service.debugProcessPacket(packet);

      expect(delegate.messages, isEmpty);
    });

    test('DM addressed to another peer is not delivered', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      final packet = await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        recipientId: Uint8List.fromList([9, 9, 9, 9, 9, 9, 9, 9]),
        payload: PayloadCodec.encodeTextMessage('not for us', 'lobby'),
      ));
      await service.debugProcessPacket(packet);

      expect(delegate.messages, isEmpty);
    });
  });

  group('unknown-key senders', () {
    MeshPacket text(_RemotePeer peer, String body, {int? timestamp}) =>
        MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          timestamp: timestamp,
          payload: PayloadCodec.encodeTextMessage(body, 'lobby'),
        );

    test('message is held, then delivered once the announce verifies it',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(text(peer, 'early')));
      expect(delegate.messages, isEmpty);

      await service.debugProcessPacket(await peer.sign(peer.announce()));
      expect(delegate.messages.map((m) => m.content), ['early']);
    });

    test('one sender can hold only a few packets; the newest are kept',
        () async {
      final peer = await newPeer();
      for (var i = 0; i < 10; i++) {
        await service.debugProcessPacket(await peer.sign(text(peer, 'm$i')));
      }
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      expect(delegate.messages.map((m) => m.content),
          [for (var i = 10 - BleMeshService.maxHeldPerSender; i < 10; i++) 'm$i']);
    });

    test('a full hold evicts from the senders holding the most', () async {
      final quiet = await newPeer();
      await service.debugProcessPacket(await quiet.sign(text(quiet, 'kept')));

      // More than fills the hold, each sender at its own cap.
      final senders = BleMeshService.maxUnverifiedHold ~/
              BleMeshService.maxHeldPerSender +
          2;
      for (var s = 0; s < senders; s++) {
        final loud = await newPeer();
        for (var i = 0; i < BleMeshService.maxHeldPerSender; i++) {
          await service.debugProcessPacket(await loud.sign(text(loud, 'x$i')));
        }
      }

      await service.debugProcessPacket(await quiet.sign(quiet.announce()));
      expect(delegate.messages.map((m) => m.content), ['kept']);
    });

    test('forged message under a never-announced ID is never delivered',
        () async {
      final victim = await newPeer();
      final attacker = await newPeer();
      // Signed with the attacker's key but claiming the victim's ID.
      await service
          .debugProcessPacket(await attacker.sign(text(victim, 'forged')));
      expect(delegate.messages, isEmpty);

      await service.debugProcessPacket(await victim.sign(victim.announce()));
      expect(delegate.messages, isEmpty);
    });
  });

  group('replay and dedup', () {
    for (final (label, skew) in [
      ('ahead', const Duration(minutes: 5)),
      ('behind', const Duration(minutes: -5)),
    ]) {
      test('a sender whose clock is 5 minutes $label is still delivered',
          () async {
        final peer = await newPeer();
        final theirNow = DateTime.now().add(skew).millisecondsSinceEpoch;
        await service.debugProcessPacket(
            await peer.sign(peer.announce(timestamp: theirNow)));
        await service.debugProcessPacket(await peer.sign(MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          timestamp: theirNow,
          payload: PayloadCodec.encodeTextMessage('SOS', 'lobby'),
        )));

        expect(delegate.messages.map((m) => m.content), ['SOS']);
      });
    }

    test('message older than the dedup expiry or from the future is dropped',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      final now = DateTime.now().millisecondsSinceEpoch;

      for (final ts in [now - 2 * 3600 * 1000, now + 20 * 60 * 1000]) {
        await service.debugProcessPacket(await peer.sign(MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          timestamp: ts,
          payload: PayloadCodec.encodeTextMessage('replayed', 'lobby'),
        )));
      }
      expect(delegate.messages, isEmpty);
    });

    test('a copy with a bad signature does not block the genuine packet',
        () async {
      final peer = await newPeer();
      final other = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      final packet = MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('genuine', 'lobby'),
      );
      // Same id (the id does not cover the signature), wrong signature.
      await service.debugProcessPacket(await other.sign(packet));
      expect(delegate.messages, isEmpty);

      await service.debugProcessPacket(await peer.sign(packet));
      expect(delegate.messages.map((m) => m.content), ['genuine']);
    });

    test('a forged copy held under an unannounced ID does not block the '
        'genuine packet', () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      final packet = MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('genuine', 'lobby'),
      );
      // Same message id, attacker's signature, sender key not known yet.
      await service.debugProcessPacket(await attacker.sign(packet));
      await service.debugProcessPacket(await peer.sign(packet));
      expect(delegate.messages, isEmpty);

      await service.debugProcessPacket(await peer.sign(peer.announce()));
      expect(delegate.messages.map((m) => m.content), ['genuine']);
    });

    test('a held packet received on both paths is delivered once', () async {
      final peer = await newPeer();
      final packet = await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('both paths', 'lobby'),
      ));
      await Future.wait([
        service.debugProcessPacket(packet, viaLink: peer.id),
        service.debugProcessPacket(packet),
      ]);

      await service.debugProcessPacket(await peer.sign(peer.announce()));
      expect(delegate.messages.map((m) => m.content), ['both paths']);
    });

    test('a copy arriving after verified delivery is not delivered again',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      final packet = await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('once', 'lobby'),
      ));
      await service.debugProcessPacket(packet);
      // Relayed copy (lower TTL) and a copy with a different signature.
      await service.debugProcessPacket(packet.decrementTtl());
      final other = await newPeer();
      await service.debugProcessPacket(await other.sign(packet));

      expect(delegate.messages.map((m) => m.content), ['once']);
    });

    test('a tampered copy carrying the genuine signature does not block the '
        'genuine packet', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      final packet = await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage('untampered', 'lobby'),
      ));
      // Same message id and signature, but a recipient was added: the
      // signature covers the recipient, so this copy fails verification.
      await service.debugProcessPacket(MeshPacket(
        type: packet.type,
        timestamp: packet.timestamp,
        senderId: packet.senderId,
        recipientId: IdentityService.instance.myPeerIdBytes,
        payload: packet.payload,
        signature: packet.signature,
      ));
      expect(delegate.messages, isEmpty);

      await service.debugProcessPacket(packet);
      expect(delegate.messages.map((m) => m.content), ['untampered']);
    });

    test('plaintext broadcast carrying a DM channel ID is dropped', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      await service.debugProcessPacket(await peer.sign(MeshPacket(
        type: MessageType.message,
        senderId: peer.idBytes,
        payload: PayloadCodec.encodeTextMessage(
            'fake dm', '@${IdentityService.instance.myPeerId}'),
      )));
      expect(delegate.messages, isEmpty);
    });
  });

  group('channel binding', () {
    final encryption = EncryptionService.instance;
    late _RemotePeer peer;

    setUpAll(() async {
      await encryption.deriveChannelKey('pw', '#secret');
    });
    tearDownAll(() => encryption.removeChannelKey('#secret'));

    setUp(() async {
      peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
    });

    Future<void> receive(Uint8List payload) async =>
        service.debugProcessPacket(await peer.sign(MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          payload: payload,
        )));

    test('message encrypted with the channel key is delivered', () async {
      await receive((await encryption.encryptForChannel(
          PayloadCodec.encodeTextMessage('hi', '#secret'), '#secret'))!);
      expect(delegate.messages.single.channelId, '#secret');
    });

    test('ciphertext that names a different channel inside is dropped',
        () async {
      await receive((await encryption.encryptForChannel(
          PayloadCodec.encodeTextMessage('moved', 'lobby'), '#secret'))!);
      expect(delegate.messages, isEmpty);
    });

    test('plaintext claiming a password-protected channel is dropped',
        () async {
      await receive(PayloadCodec.encodeTextMessage('injected', '#secret'));
      expect(delegate.messages, isEmpty);
    });
  });

  group('rate limit', () {
    MeshPacket text(_RemotePeer peer, String body) => MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          payload: PayloadCodec.encodeTextMessage(body, 'lobby'),
        );

    test('forged packets under a peer ID do not blacklist that peer',
        () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      for (var i = 0; i < 40; i++) {
        await service
            .debugProcessPacket(await attacker.sign(text(peer, 'forged $i')));
      }
      await service.debugProcessPacket(await peer.sign(text(peer, 'SOS')));

      expect(delegate.messages.map((m) => m.content), ['SOS']);
    });

    test('a flood on one link does not delay a genuine packet on another',
        () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      // Forged under the very ID of the genuine sender, but arriving over
      // the attacker's own link.
      for (var i = 0; i < 400; i++) {
        await service.debugProcessPacket(
            await attacker.sign(text(peer, 'forged $i')),
            viaLink: 'link-l');
      }
      await service.debugProcessPacket(await peer.sign(text(peer, 'SOS')),
          viaLink: 'link-m');

      expect(delegate.messages.map((m) => m.content), ['SOS']);
    });

    test('a forged announce flood on one link does not stop a heartbeat on '
        'another', () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()),
          viaLink: 'link-m');

      // Each carries the peer's real key, so it passes the pin and costs a
      // signature check.
      for (var i = 0; i < 400; i++) {
        await service.debugProcessPacket(
            await attacker.sign(peer.announce(nickname: 'n$i')),
            viaLink: 'link-l');
      }
      // The flood was cut off at its own link's budget.
      expect(RateLimiter.instance.allowVerification('c:link-l'), isFalse);

      await service.debugProcessPacket(
          await peer.sign(peer.announce(nickname: 'still here')),
          viaLink: 'link-m');
      expect(service.activePeers[peer.id]!.nickname, 'still here');
    });

    test('a packet over the verification budget is deferred, not lost',
        () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      for (var i = 0; i < 200; i++) {
        await service
            .debugProcessPacket(await attacker.sign(text(peer, 'forged $i')));
      }
      final genuine = await peer.sign(text(peer, 'late'));
      await service.debugProcessPacket(genuine);
      expect(delegate.messages, isEmpty);

      // Verified when the sender's next announce gets through; here it
      // arrives over a link that is not being flooded.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await service.debugProcessPacket(await peer.sign(peer.announce()),
          viaLink: 'link-m');
      expect(delegate.messages.map((m) => m.content), ['late']);
    });

    test('a held packet pushed out by a flood is accepted when seen again',
        () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      final genuine = await peer.sign(text(peer, 'again'));
      await service.debugProcessPacket(genuine);

      // Unknown sender IDs fill the hold and evict the genuine packet.
      for (var i = 0; i < BleMeshService.maxUnverifiedHold; i++) {
        final ghost = _RemotePeer(
            Uint8List.fromList([0xB0, 0, 0, 0, 0, 0, i, nextId++]),
            attacker.keyPair,
            attacker.signingPublicKey);
        await service.debugProcessPacket(await attacker.sign(text(ghost, 'x')));
      }
      // Another relay delivers the same bytes again.
      await service.debugProcessPacket(genuine);

      await service.debugProcessPacket(await peer.sign(peer.announce()));
      expect(delegate.messages.map((m) => m.content), ['again']);
    });

    test('an announce refused by the cap is accepted when received again',
        () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      for (var i = 0; i < 300; i++) {
        await service.debugProcessPacket(
            await attacker.sign(peer.announce(nickname: 'n$i')));
      }
      final announce = await peer.sign(peer.announce());
      await service.debugProcessPacket(announce);
      expect(service.activePeers.containsKey(peer.id), isFalse);

      RateLimiter.instance.debugReset(); // the window has passed
      await service.debugProcessPacket(announce);
      expect(service.activePeers.containsKey(peer.id), isTrue);
    });

    test('announces with the wrong key for a known ID cost no signature check',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      final attacker = await _RemotePeer.create(peer.idBytes);
      for (var i = 0; i < 100; i++) {
        await service.debugProcessPacket(
            await attacker.sign(attacker.announce(nickname: 'n$i')));
      }
      // The peer's own budget is untouched: its packet is verified at once.
      await service.debugProcessPacket(await peer.sign(text(peer, 'now')));

      expect(delegate.messages.map((m) => m.content), ['now']);
    });

    test('a peer flooding verified packets is still limited', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));

      for (var i = 0; i < 40; i++) {
        await service.debugProcessPacket(await peer.sign(text(peer, 'm$i')));
      }

      expect(delegate.messages, hasLength(30));
    });
  });

  group('DM handshake initiation', () {
    // IDs chosen so the local (random) peer ID sorts above the remote one.
    Future<_RemotePeer> lowerPeer() =>
        _RemotePeer.create([0, 0, 0, 0, 0, 0, 0, nextId++]);

    tearDown(() {
      BleMeshService.handshakeFallbackDelay = const Duration(seconds: 20);
    });

    test('higher-ID side does not initiate right away', () async {
      final peer = await lowerPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Nothing pending yet, so a handshake can still be started.
      expect(await EncryptionService.instance.initiateHandshake(peer.id),
          isNotNull);
    });

    test('higher-ID side initiates when no session completed in time',
        () async {
      BleMeshService.handshakeFallbackDelay = const Duration(milliseconds: 20);
      final peer = await lowerPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      await Future<void>.delayed(const Duration(milliseconds: 200));

      // A handshake is already in progress, so a second start is refused.
      expect(
          await EncryptionService.instance.initiateHandshake(peer.id), isNull);
    });
  });

  group('relay', () {
    late List<MeshPacket> relayed;

    setUp(() {
      relayed = [];
      service.relayEnabled = true;
      service.debugRelaySink = relayed.add;
    });
    tearDown(() {
      service.relayEnabled = false;
      service.debugRelaySink = null;
    });

    MeshPacket text(_RemotePeer peer, String body) => MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          payload: PayloadCodec.encodeTextMessage(body, 'lobby'),
        );

    test('a packet is relayed once with its TTL lowered', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      relayed.clear();

      final packet = await peer.sign(text(peer, 'hop'));
      await service.debugProcessPacket(packet);
      await service.debugProcessPacket(packet);

      expect(relayed.map((p) => p.signedId), [packet.signedId]);
      expect(relayed.single.ttl, packet.ttl - 1);
    });

    test('a held packet pushed out and received again is not relayed twice',
        () async {
      final peer = await newPeer();
      final attacker = await newPeer();
      final packet = await peer.sign(text(peer, 'loop'));
      await service.debugProcessPacket(packet);

      for (var i = 0; i < BleMeshService.maxUnverifiedHold; i++) {
        final ghost = _RemotePeer(
            Uint8List.fromList([0xB1, 0, 0, 0, 0, 0, i, nextId++]),
            attacker.keyPair,
            attacker.signingPublicKey);
        await service.debugProcessPacket(await attacker.sign(text(ghost, 'x')));
      }
      // Evicted from the hold, so it is processed again...
      await service.debugProcessPacket(packet);

      // ...but it goes out on the air only once.
      expect(relayed.where((p) => p.signedId == packet.signedId), hasLength(1));
      // It can still be delivered.
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      expect(delegate.messages.map((m) => m.content), ['loop']);
    });
  });

  group('stop', () {
    MeshPacket text(_RemotePeer peer, String body) => MeshPacket(
          type: MessageType.message,
          senderId: peer.idBytes,
          payload: PayloadCodec.encodeTextMessage(body, 'lobby'),
        );

    test('an announce still being verified when the service stops adds no '
        'peer and releases nothing', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(text(peer, 'held')));
      final announce = await peer.sign(peer.announce());

      // Runs up to the signature check, then stop() lands before it ends.
      final inFlight = service.debugProcessPacket(announce);
      final stopped = service.stop();
      await inFlight;
      await stopped;

      expect(service.activePeers.containsKey(peer.id), isFalse);
      expect(delegate.messages, isEmpty);
    });

    test('a message still being verified when the service stops is not '
        'delivered or relayed', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      final relayed = <MeshPacket>[];
      service.relayEnabled = true;
      service.debugRelaySink = relayed.add;
      addTearDown(() {
        service.relayEnabled = false;
        service.debugRelaySink = null;
      });
      relayed.clear();

      final inFlight =
          service.debugProcessPacket(await peer.sign(text(peer, 'late')));
      final stopped = service.stop();
      await inFlight;
      await stopped;

      expect(delegate.messages, isEmpty);
      expect(relayed, isEmpty);
    });
  });

  group('untrusted input', () {
    test('leave from an unknown sender is ignored', () async {
      final stranger = await newPeer();
      final packet = await stranger.sign(MeshPacket(
        type: MessageType.leave,
        senderId: stranger.idBytes,
        payload: Uint8List(0),
      ));
      await service.debugProcessPacket(packet);

      expect(delegate.disconnected, isEmpty);
    });

    test('key exchange for another recipient or with garbage does not throw',
        () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      final identity = IdentityService.instance;

      final forSomeoneElse = MeshPacket(
        type: MessageType.keyExchange,
        senderId: peer.idBytes,
        recipientId: Uint8List.fromList([9, 9, 9, 9, 9, 9, 9, 9]),
        payload: Uint8List.fromList(List.filled(32, 7)),
      );
      final garbageForUs = MeshPacket(
        type: MessageType.keyExchange,
        senderId: peer.idBytes,
        recipientId: identity.myPeerIdBytes,
        payload: Uint8List.fromList([1, 2, 3]),
      );
      final noRecipient = MeshPacket(
        type: MessageType.keyExchange,
        senderId: peer.idBytes,
        payload: Uint8List(0),
      );

      await service.debugProcessPacket(forSomeoneElse);
      await service.debugProcessPacket(garbageForUs);
      await service.debugProcessPacket(noRecipient);

      expect(service.hasDmSession(peer.id), isFalse);
    });
  });

  group('connect backoff', () {
    test('follows 2s, 5s, 10s, 30s and then stays at 60s', () {
      expect(
        [for (var i = 0; i < 7; i++) BleMeshService.connectBackoffSeconds(i)],
        [2, 5, 10, 30, 60, 60, 60],
      );
    });

    test('negative attempt is clamped to the first delay', () {
      expect(BleMeshService.connectBackoffSeconds(-1), 2);
    });
  });
}
