import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/crypto/encryption_service.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/crypto/noise_handshake.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crypto_legacy_noise_v101.dart';

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));

Future<SimpleKeyPair> _newStatic() => X25519().newKeyPair();

Future<Uint8List> _pub(SimpleKeyPair kp) async =>
    Uint8List.fromList((await kp.extractPublicKey()).bytes);

/// Runs a full XX handshake between fresh states and returns them.
Future<(NoiseHandshakeState, NoiseHandshakeState)> _handshake(
    SimpleKeyPair initStatic, SimpleKeyPair respStatic) async {
  final i = NoiseHandshakeState(
      role: NoiseRole.initiator, localStaticKeyPair: initStatic);
  final r = NoiseHandshakeState(
      role: NoiseRole.responder, localStaticKeyPair: respStatic);
  await i.initialize();
  await r.initialize();
  await r.readMessage(await i.writeMessage());
  await i.readMessage(await r.writeMessage());
  await r.readMessage(await i.writeMessage());
  return (i, r);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await IdentityService.instance.initialize();
  });

  group('NoiseHandshakeState', () {
    test('round trip authenticates both static keys and derives paired keys',
        () async {
      final a = await _newStatic();
      final b = await _newStatic();
      final (i, r) = await _handshake(a, b);

      expect(i.isComplete, isTrue);
      expect(r.isComplete, isTrue);
      expect(i.remoteStaticPublicKey!.bytes, await _pub(b));
      expect(r.remoteStaticPublicKey!.bytes, await _pub(a));

      final ti = await i.createTransportState();
      final tr = await r.createTransportState();
      expect(await tr.decrypt((await ti.encrypt(_bytes('i->r')))!),
          _bytes('i->r'));
      expect(await ti.decrypt((await tr.encrypt(_bytes('r->i')))!),
          _bytes('r->i'));
    });

    test('message sizes match the v1.0.1 wire format (32 / 94 / 62)',
        () async {
      final i = NoiseHandshakeState(
          role: NoiseRole.initiator, localStaticKeyPair: await _newStatic());
      final r = NoiseHandshakeState(
          role: NoiseRole.responder, localStaticKeyPair: await _newStatic());
      await i.initialize();
      await r.initialize();
      final m1 = await i.writeMessage();
      await r.readMessage(m1);
      final m2 = await r.writeMessage();
      await i.readMessage(m2);
      final m3 = await i.writeMessage();
      expect([m1.length, m2.length, m3.length], [32, 94, 62]);
    });

    test('tampered message 2 is rejected and state is rolled back', () async {
      final i = NoiseHandshakeState(
          role: NoiseRole.initiator, localStaticKeyPair: await _newStatic());
      final r = NoiseHandshakeState(
          role: NoiseRole.responder, localStaticKeyPair: await _newStatic());
      await i.initialize();
      await r.initialize();
      await r.readMessage(await i.writeMessage());
      final m2 = await r.writeMessage();

      final tampered = Uint8List.fromList(m2);
      tampered[60] ^= 0x01; // inside the encrypted static key
      await expectLater(
          i.readMessage(tampered), throwsA(isA<NoiseHandshakeException>()));
      expect(i.messageCount, 1);
      expect(i.remoteStaticPublicKey, isNull);

      // The genuine message still completes the handshake.
      await i.readMessage(m2);
      await r.readMessage(await i.writeMessage());
      expect(r.isComplete, isTrue);
    });

    test('out-of-turn reads and writes throw instead of emitting garbage',
        () async {
      final r = NoiseHandshakeState(
          role: NoiseRole.responder, localStaticKeyPair: await _newStatic());
      await r.initialize();
      // Responder cannot write before reading message 1.
      await expectLater(
          r.writeMessage(), throwsA(isA<NoiseHandshakeException>()));
      expect(r.messageCount, 0);

      // Short message 1 is rejected without advancing.
      await expectLater(r.readMessage(Uint8List(31)),
          throwsA(isA<NoiseHandshakeException>()));
      expect(r.messageCount, 0);

      // Trailing garbage after message 1 is rejected.
      await expectLater(r.readMessage(Uint8List(33)),
          throwsA(isA<NoiseHandshakeException>()));
      expect(r.messageCount, 0);

      final i = NoiseHandshakeState(
          role: NoiseRole.initiator, localStaticKeyPair: await _newStatic());
      await i.initialize();
      await i.writeMessage();
      await expectLater(
          i.writeMessage(), throwsA(isA<NoiseHandshakeException>()));
      expect(() => i.createTransportState(), throwsStateError);
    });

    test('interoperates with the v1.0.1 implementation in both roles',
        () async {
      // Legacy code always uses the IdentityService static key.
      final identityStatic = IdentityService.instance.staticKeyPair!;

      // New initiator <-> legacy responder
      final ni = NoiseHandshakeState(
          role: NoiseRole.initiator, localStaticKeyPair: identityStatic);
      final lr = LegacyNoiseHandshakeState(role: LegacyNoiseRole.responder);
      await ni.initialize();
      await lr.initialize();
      await lr.readMessage(await ni.writeMessage());
      await ni.readMessage(await lr.writeMessage());
      await lr.readMessage(await ni.writeMessage());
      expect(lr.isComplete, isTrue);
      final nt = await ni.createTransportState();
      final lt = await lr.createTransportState();
      expect(await lt.decrypt((await nt.encrypt(_bytes('new->old')))!),
          _bytes('new->old'));
      expect(await nt.decrypt((await lt.encrypt(_bytes('old->new')))!),
          _bytes('old->new'));

      // Legacy initiator <-> new responder
      final li = LegacyNoiseHandshakeState(role: LegacyNoiseRole.initiator);
      final nr = NoiseHandshakeState(
          role: NoiseRole.responder, localStaticKeyPair: identityStatic);
      await li.initialize();
      await nr.initialize();
      await nr.readMessage(await li.writeMessage());
      await li.readMessage(await nr.writeMessage());
      await nr.readMessage(await li.writeMessage());
      expect(nr.isComplete, isTrue);
      final lt2 = await li.createTransportState();
      final nt2 = await nr.createTransportState();
      expect(await nt2.decrypt((await lt2.encrypt(_bytes('a')))!), _bytes('a'));
      expect(await lt2.decrypt((await nt2.encrypt(_bytes('b')))!), _bytes('b'));
    });
  });

  group('NoiseTransportState', () {
    late NoiseTransportState sender;
    late NoiseTransportState receiver;

    setUp(() async {
      final (i, r) = await _handshake(await _newStatic(), await _newStatic());
      sender = await i.createTransportState();
      receiver = await r.createTransportState();
    });

    test('nonces are unique per message', () async {
      final c1 = (await sender.encrypt(_bytes('x')))!;
      final c2 = (await sender.encrypt(_bytes('x')))!;
      expect(c1.sublist(0, 12), isNot(c2.sublist(0, 12)));
      expect(c1, isNot(c2));
    });

    test('replayed ciphertext is rejected', () async {
      final c = (await sender.encrypt(_bytes('once')))!;
      expect(await receiver.decrypt(c), _bytes('once'));
      expect(await receiver.decrypt(c), isNull);
    });

    test('concurrent decrypts of the same ciphertext accept it once',
        () async {
      final c = (await sender.encrypt(_bytes('once')))!;
      final results =
          await Future.wait([receiver.decrypt(c), receiver.decrypt(c)]);
      expect(results.where((r) => r != null).length, 1);
    });

    test('out-of-order within the window is accepted, too-old is rejected',
        () async {
      final first = (await sender.encrypt(_bytes('0')))!;
      final ciphertexts = <Uint8List>[];
      for (var n = 1; n <= 1100; n++) {
        ciphertexts.add((await sender.encrypt(_bytes('$n')))!);
      }
      // Deliver a late message first, then an earlier one within the window.
      expect(await receiver.decrypt(ciphertexts[499]), _bytes('500'));
      expect(await receiver.decrypt(ciphertexts[9]), _bytes('10'));
      // Advance far ahead: nonce 0 is now outside the 1000-message window.
      expect(await receiver.decrypt(ciphertexts.last), _bytes('1100'));
      expect(await receiver.decrypt(first), isNull);
    });

    test('tampered ciphertext and negative nonces are rejected', () async {
      final c = (await sender.encrypt(_bytes('data')))!;
      final tampered = Uint8List.fromList(c)..[c.length - 1] ^= 1;
      expect(await receiver.decrypt(tampered), isNull);

      final negative = Uint8List.fromList(c)..[4] = 0x80;
      expect(await receiver.decrypt(negative), isNull);
      // The genuine message is still accepted after the failures.
      expect(await receiver.decrypt(c), _bytes('data'));
    });
  });

  group('EncryptionService sessions', () {
    final service = EncryptionService.instance;
    late Uint8List myStatic;
    var counter = 0;

    // The singleton service plays both sides: session `a` is the initiator's
    // view of its peer and session `b` the responder's view. Both sides use
    // the IdentityService static key, so each registers that key.
    String freshId() => 'test-${counter++}';

    setUpAll(() {
      myStatic = IdentityService.instance.staticPublicKey;
    });

    Future<void> completeHandshake(String toResponder, String toInitiator) async {
      service.registerPeer(toResponder, myStatic);
      service.registerPeer(toInitiator, myStatic);
      final m1 = (await service.initiateHandshake(toResponder))!;
      final m2 = (await service.processKeyExchange(m1, toInitiator))!;
      final m3 = (await service.processKeyExchange(m2, toResponder))!;
      expect(await service.processKeyExchange(m3, toInitiator), isNull);
    }

    test('full handshake through the service enables DM encryption', () async {
      final a = freshId(), b = freshId();
      await completeHandshake(a, b);
      expect(service.isHandshakeComplete(a), isTrue);
      expect(service.isHandshakeComplete(b), isTrue);
      final ct = (await service.encrypt(_bytes('hello'), a))!;
      expect(await service.decrypt(ct, b), _bytes('hello'));
      service.removeSession(a);
      service.removeSession(b);
    });

    test('registered key is pinned; a different key is refused', () async {
      final id = freshId();
      expect(service.registerPeer(id, myStatic), isTrue);
      expect(service.registerPeer(id, myStatic), isTrue);
      final other = await _pub(await _newStatic());
      expect(service.registerPeer(id, other), isFalse);
      expect(service.registerPeer(id, Uint8List(5)), isFalse);
      service.removeSession(id);
      expect(service.registerPeer(id, other), isTrue);
      service.removeSession(id);
    });

    test('initiator rejects a responder whose static key is not registered',
        () async {
      final a = freshId(), b = freshId();
      service.registerPeer(a, await _pub(await _newStatic())); // wrong key
      service.registerPeer(b, myStatic);
      final m1 = (await service.initiateHandshake(a))!;
      final m2 = (await service.processKeyExchange(m1, b))!;
      // Mismatch: no message 3 is sent and no session is established.
      expect(await service.processKeyExchange(m2, a), isNull);
      expect(service.isHandshakeComplete(a), isFalse);
      service.removeSession(a);
      service.removeSession(b);
    });

    test('junk during a handshake is ignored and the handshake still completes',
        () async {
      final a = freshId(), b = freshId();
      service.registerPeer(a, myStatic);
      service.registerPeer(b, myStatic);
      final m1 = (await service.initiateHandshake(a))!;
      final m2 = (await service.processKeyExchange(m1, b))!;

      // Forged/garbled messages for both sides of the pending handshake.
      expect(await service.processKeyExchange(Uint8List(94), a), isNull);
      expect(await service.processKeyExchange(Uint8List(62), b), isNull);
      expect(await service.processKeyExchange(Uint8List(5), b), isNull);

      final m3 = (await service.processKeyExchange(m2, a))!;
      expect(await service.processKeyExchange(m3, b), isNull);
      expect(service.isHandshakeComplete(a), isTrue);
      expect(service.isHandshakeComplete(b), isTrue);
      service.removeSession(a);
      service.removeSession(b);
    });

    test('duplicate concurrent message 2 yields exactly one message 3',
        () async {
      final a = freshId(), b = freshId();
      service.registerPeer(a, myStatic);
      service.registerPeer(b, myStatic);
      final m1 = (await service.initiateHandshake(a))!;
      final m2 = (await service.processKeyExchange(m1, b))!;
      final results = await Future.wait([
        service.processKeyExchange(m2, a),
        service.processKeyExchange(m2, a),
      ]);
      expect(results.whereType<Uint8List>().length, 1);
      expect(service.isHandshakeComplete(a), isTrue);
      service.removeSession(a);
      service.removeSession(b);
    });

    test('re-handshake keeps the old transport until the new one is verified',
        () async {
      final a = freshId(), b = freshId();
      await completeHandshake(a, b);
      final before = (await service.encrypt(_bytes('old'), a))!;

      // A forged message 1 for b starts a responder handshake, but the
      // established session keeps working because it never completes.
      final forged = NoiseHandshakeState(
          role: NoiseRole.initiator, localStaticKeyPair: await _newStatic());
      await forged.initialize();
      expect(await service.processKeyExchange(await forged.writeMessage(), b),
          isNotNull);
      expect(service.isHandshakeComplete(b), isTrue);
      expect(await service.decrypt(before, b), _bytes('old'));
      service.removeSession(a);
      service.removeSession(b);
    });
  });

  group('EncryptionService channels', () {
    final service = EncryptionService.instance;

    test('round trip, wrong password and tamper rejection', () async {
      expect(await service.deriveChannelKey('pw-1', '#ch'), isTrue);
      final ct = (await service.encryptForChannel(_bytes('hi'), '#ch'))!;
      final ct2 = (await service.encryptForChannel(_bytes('hi'), '#ch'))!;
      expect(ct.sublist(0, 12), isNot(ct2.sublist(0, 12)));
      expect(await service.decryptFromChannel(ct, '#ch'), _bytes('hi'));

      final tampered = Uint8List.fromList(ct)..[13] ^= 1;
      expect(await service.decryptFromChannel(tampered, '#ch'), isNull);

      expect(await service.deriveChannelKey('pw-2', '#other'), isTrue);
      expect(await service.decryptFromChannel(ct, '#other'), isNull);
      final any = await service.decryptFromAnyChannel(ct);
      expect(any?.channelId, '#ch');

      expect(await service.deriveChannelKey('', '#empty'), isFalse);
      service.removeChannelKey('#ch');
      service.removeChannelKey('#other');
      expect(await service.decryptFromChannel(ct, '#ch'), isNull);
    });

    test('key derivation is deterministic for the same password and channel',
        () async {
      await service.deriveChannelKey('same', '#det');
      final ct = (await service.encryptForChannel(_bytes('x'), '#det'))!;
      service.removeChannelKey('#det');
      await service.deriveChannelKey('same', '#det');
      expect(await service.decryptFromChannel(ct, '#det'), _bytes('x'));
      service.removeChannelKey('#det');
    });
  });

  group('IdentityService', () {
    test('verifySignature is default-deny on malformed input', () async {
      final id = IdentityService.instance;
      final data = _bytes('payload');
      final sig = await id.sign(data);
      expect(
          await id.verifySignature(
              signature: sig, data: data, publicKey: id.signingPublicKey),
          isTrue);
      expect(
          await id.verifySignature(
              signature: sig, data: _bytes('other'), publicKey: id.signingPublicKey),
          isFalse);
      expect(
          await id.verifySignature(
              signature: sig.sublist(1), data: data, publicKey: id.signingPublicKey),
          isFalse);
      expect(
          await id.verifySignature(
              signature: sig, data: data, publicKey: Uint8List(32)),
          isFalse);
    });
  });
}
