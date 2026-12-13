import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/crypto/identity_service.dart';
import 'package:jaenan_tok/core/safety/block_service.dart';
import 'package:jaenan_tok/core/safety/dm_consent_service.dart';
import 'package:jaenan_tok/core/safety/keyword_filter.dart';
import 'package:jaenan_tok/core/safety/rate_limiter.dart';
import 'package:jaenan_tok/core/safety/report_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RateLimiter', () {
    late int now;
    late RateLimiter limiter;

    setUp(() {
      now = 0;
      limiter = RateLimiter.withClock(() => now);
    });

    void advance(Duration d) => now += d.inMicroseconds;

    test('allows 30 per 10 s window, blacklists the 31st', () {
      for (var i = 0; i < 30; i++) {
        expect(limiter.allowMessage('p'), isTrue);
      }
      expect(limiter.allowMessage('p'), isFalse);
      expect(limiter.isBlacklisted('p'), isTrue);
    });

    test('messages expire after the window (sliding)', () {
      for (var i = 0; i < 30; i++) {
        limiter.allowMessage('p');
      }
      advance(const Duration(seconds: 10, milliseconds: 1));
      expect(limiter.allowMessage('p'), isTrue);
      expect(limiter.isBlacklisted('p'), isFalse);
    });

    test('blacklist lasts 15 s then clears', () {
      for (var i = 0; i < 31; i++) {
        limiter.allowMessage('p');
      }
      advance(const Duration(seconds: 15));
      expect(limiter.allowMessage('p'), isFalse);
      advance(const Duration(milliseconds: 1));
      expect(limiter.allowMessage('p'), isTrue);
    });

    test('limits are per peer', () {
      for (var i = 0; i < 31; i++) {
        limiter.allowMessage('a');
      }
      expect(limiter.allowMessage('b'), isTrue);
    });

    test('relay budget is 300 per minute and recovers', () {
      var allowed = 0;
      for (var i = 0; i < 400; i++) {
        if (limiter.allowRelay()) allowed++;
      }
      expect(allowed, 300);
      advance(const Duration(seconds: 61));
      expect(limiter.allowRelay(), isTrue);
    });

    test('verification budget is per claimed sender and recovers', () {
      var allowed = 0;
      for (var i = 0; i < 200; i++) {
        if (limiter.allowVerification('x')) allowed++;
      }
      expect(allowed, RateLimiter.maxVerificationsPerPeer);
      // Packets claiming another sender are unaffected.
      expect(limiter.allowVerification('y'), isTrue);

      advance(const Duration(seconds: 10, milliseconds: 1));
      expect(limiter.allowVerification('x'), isTrue);
    });

    test('verification has a global cap across senders', () {
      var allowed = 0;
      for (var i = 0; i < 1000; i++) {
        if (limiter.allowVerification('sender-$i')) allowed++;
      }
      expect(allowed, RateLimiter.maxVerificationsPerWindow);
      advance(const Duration(seconds: 10, milliseconds: 1));
      expect(limiter.allowVerification('sender-0'), isTrue);
    });

    test('announce checks have their own cap', () {
      var allowed = 0;
      for (var i = 0; i < 1000; i++) {
        if (limiter.allowAnnounceVerification()) allowed++;
      }
      expect(allowed, RateLimiter.maxAnnounceVerificationsPerWindow);
      // Content checks are not affected.
      expect(limiter.allowVerification('x'), isTrue);

      advance(const Duration(seconds: 10, milliseconds: 1));
      expect(limiter.allowAnnounceVerification(), isTrue);
    });

    test('a refused verification does not use up either budget', () {
      for (var i = 0; i < RateLimiter.maxVerificationsPerPeer; i++) {
        limiter.allowVerification('x');
      }
      // Refused for x: must not count toward the global cap.
      for (var i = 0; i < 1000; i++) {
        limiter.allowVerification('x');
      }
      expect(limiter.allowVerification('y'), isTrue);
    });

    test('idle peer histories are pruned (spoofed sender IDs)', () {
      for (var i = 0; i < 1000; i++) {
        limiter.allowMessage('spoofed-$i');
      }
      expect(limiter.stats.activePeers, 1000);
      advance(const Duration(seconds: 11));
      limiter.allowMessage('live');
      expect(limiter.stats.activePeers, 1);
    });

    test('production clock is monotonic, not wall-clock', () {
      // The singleton must still work; window math no longer reads
      // DateTime.now(), so wall-clock jumps cannot pin a blacklist.
      expect(RateLimiter.instance.allowMessage('mono-peer'), isTrue);
    });
  });

  group('KeywordFilter', () {
    final filter = KeywordFilter.instance;

    test('emergency sentences are not altered', () {
      const messages = [
        '사람이 죽어가요 도와주세요',
        '전기가 꺼져서 아무것도 안 보여요',
        '불이 꺼지지 않아요',
        '태풍이 닥쳐오고 있어요',
        '연기 때문에 아무것도 보지 못했어요',
        '혼자 지하에 갇혔어요',
        '아이가 자지 않고 울어요',
        '새끼손가락이 부러졌어요',
        '오후 3시 바로 대피하세요',
        '3시 발생한 화재',
        '물 두 개 같이 주세요',
      ];
      for (final m in messages) {
        final r = filter.check(m);
        expect(r.isClean, isTrue, reason: m);
        expect(r.maskedText, m, reason: m);
      }
    });

    test('standalone insults are still filtered', () {
      for (final m in ['꺼져', '꺼져!!', '닥 쳐', '죽어.', '새끼']) {
        final r = filter.check(m);
        expect(r.isClean, isFalse, reason: m);
        expect(r.maskedText, '***', reason: m);
      }
    });

    test('everything detected is also masked (separator evasion)', () {
      for (final m in ['시.발', '시*발 뭐야', 'ㅅㅂ', 'ㅅ.ㅂ', '이 병-신아', '개새끼']) {
        final r = filter.check(m);
        expect(r.isClean, isFalse, reason: m);
        expect(r.maskedText, contains('***'), reason: m);
        for (final w in ['시발', '병신', 'ㅅㅂ', '개새끼']) {
          expect(r.maskedText.replaceAll(RegExp(r'[.*\-]'), ''),
              isNot(contains(w)),
              reason: m);
        }
      }
    });

    test('addWord / removeWord take effect immediately', () {
      expect(filter.containsBadWord('테스트욕'), isFalse);
      filter.addWord('테스트욕');
      expect(filter.maskBadWords('아 테스트욕'), '아 ***');
      filter.removeWord('테스트욕');
      expect(filter.containsBadWord('테스트욕'), isFalse);
    });

    test('long input stays fast', () {
      final sw = Stopwatch()..start();
      for (var i = 0; i < 1000; i++) {
        filter.check('이것은 정상적인 메시지입니다 $i ${'가나다' * 20}');
      }
      expect(sw.elapsedMilliseconds, lessThan(500));
    });
  });

  group('ReportService', () {
    test('queue is capped, oldest dropped', () async {
      SharedPreferences.setMockInitialValues({});
      final service = ReportService.instance;
      await service.initialize();
      for (var i = 0; i < ReportService.maxQueuedReports + 5; i++) {
        await service.report(
          messageId: 'm$i',
          senderId: 's',
          senderNickname: 'n',
          content: 'c',
          type: ReportType.spam,
        );
      }
      expect(service.pendingCount, ReportService.maxQueuedReports);
      expect(service.queue.first.messageId, 'm5');

      await service.initialize(); // reload from storage
      expect(service.pendingCount, ReportService.maxQueuedReports);
      await service.clearQueue();
    });
  });

  group('DmConsentService', () {
    test('pending requests are capped; decisions are kept', () async {
      SharedPreferences.setMockInitialValues({});
      final service = DmConsentService.instance;
      await service.initialize();

      await service.registerPeer('friend', 'F');
      await service.accept('friend');
      for (var i = 0; i < DmConsentService.maxPendingRequests + 10; i++) {
        await service.registerPeer('spam-$i', 'S');
      }
      final pending = service.consents.values
          .where((e) => e.state == DmConsentState.pending)
          .toList();
      expect(pending.length, DmConsentService.maxPendingRequests);
      expect(service.getConsent('friend'), DmConsentState.accepted);
      expect(service.consents.containsKey('spam-0'), isFalse);
      expect(service.consents.containsKey(
          'spam-${DmConsentService.maxPendingRequests + 9}'), isTrue);
    });
  });

  group('reset after "delete all data"', () {
    // The settings screen clears SharedPreferences and then resets the
    // services, which otherwise keep serving the deleted data until restart.
    test('services forget their in-memory state', () async {
      SharedPreferences.setMockInitialValues({});
      final identity = IdentityService.instance;
      await identity.initialize();
      await identity.setNickname('Kim');
      final block = BlockService.instance;
      await block.initialize();
      await block.blockPeer('bad', nickname: 'B');
      final reports = ReportService.instance;
      await reports.initialize();
      await reports.report(
        messageId: 'm',
        senderId: 's',
        senderNickname: 'n',
        content: 'c',
        type: ReportType.spam,
      );
      final consent = DmConsentService.instance;
      await consent.initialize();
      await consent.accept('friend');
      final emitted = <Map<String, DmConsentEntry>>[];
      final sub = consent.stream.listen(emitted.add);

      identity.reset();
      block.reset();
      reports.reset();
      consent.reset();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(identity.myNickname, IdentityService.defaultNickname);
      expect(block.isBlocked('bad'), isFalse);
      expect(reports.pendingCount, 0);
      expect(consent.consents, isEmpty);
      expect(emitted.last, isEmpty);
    });
  });
}
