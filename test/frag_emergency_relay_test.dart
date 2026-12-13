import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/ble/ble_mesh_service.dart';
import 'package:jaenan_tok/core/constants.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/mesh/mesh_manager.dart';
import 'package:jaenan_tok/core/protocol/packet.dart';
import 'package:jaenan_tok/core/safety/rate_limiter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'frag_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RateLimiter emergency relay budget', () {
    late RateLimiter limiter;
    var now = 0;

    setUp(() {
      now = 0;
      limiter = RateLimiter.withClock(() => now);
    });

    void exhaustGeneral() {
      for (var i = 0; i < RateLimiter.maxRelaysPerMinute; i++) {
        expect(limiter.allowRelay(), isTrue);
      }
      expect(limiter.allowRelay(), isFalse);
    }

    test('holds while the general budget is exhausted', () {
      exhaustGeneral();

      var allowed = 0;
      for (var i = 0; i < RateLimiter.maxEmergencyRelaysPerMinute + 20; i++) {
        if (limiter.allowRelay(emergency: true)) allowed++;
      }
      expect(allowed, RateLimiter.maxEmergencyRelaysPerMinute);
      expect(limiter.allowRelay(), isFalse);
    });

    test('is not touched while the general budget has room', () {
      for (var i = 0; i < RateLimiter.maxRelaysPerMinute; i++) {
        expect(limiter.allowRelay(emergency: true), isTrue);
      }
      // The general budget is now used up, the reserve is still whole.
      expect(limiter.allowRelay(), isFalse);
      for (var i = 0; i < RateLimiter.maxEmergencyRelaysPerMinute; i++) {
        expect(limiter.allowRelay(emergency: true), isTrue);
      }
      expect(limiter.allowRelay(emergency: true), isFalse);
    });

    test('recovers after a minute', () {
      exhaustGeneral();
      while (limiter.allowRelay(emergency: true)) {}
      now += 61 * 1000000;
      expect(limiter.allowRelay(emergency: true), isTrue);
    });
  });

  group('relay of emergency channel packets', () {
    final service = BleMeshService.instance;
    late List<MeshPacket> relayed;
    var nextId = 1;

    Future<RemotePeer> newPeer() =>
        RemotePeer.create([0xE0, 0, 0, 0, 0, 0, 0, nextId++]);

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      await IdentityService.instance.initialize();
    });

    setUp(() {
      service.delegate = RecordingDelegate();
      RateLimiter.instance.debugReset();
      relayed = [];
      service.relayEnabled = true;
      service.debugRelaySink = relayed.add;
    });
    tearDown(() {
      service.relayEnabled = false;
      service.debugRelaySink = null;
    });

    test('the emergency channel id is one constant', () {
      expect(MeshManager.emergencyChannelId, MeshConstants.emergencyChannel);
      expect(MeshConstants.emergencyChannel, '#긴급');
    });

    test('an SOS is relayed after the general budget is used up, other '
        'traffic is not', () async {
      final peer = await newPeer();
      await service.debugProcessPacket(await peer.sign(peer.announce()));
      while (RateLimiter.instance.allowRelay()) {}
      relayed.clear();

      final chat = await peer.sign(peer.text('chat'));
      final sos = await peer.sign(
          peer.text('SOS', channel: MeshConstants.emergencyChannel));
      // A DM is opaque; its recipient field marks it as not a channel packet.
      final dm = await peer.sign(MeshPacket(
        type: chat.type,
        senderId: peer.idBytes,
        recipientId: (await newPeer()).idBytes,
        payload: sos.payload,
      ));
      await service.debugProcessPacket(chat);
      await service.debugProcessPacket(dm);
      await service.debugProcessPacket(sos);

      expect(relayed.map((p) => p.signedId), [sos.signedId]);
    });
  });
}
