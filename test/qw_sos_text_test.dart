import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/location/geo_text.dart';
import 'package:jaenan_tok/core/location/location_service.dart';
import 'package:jaenan_tok/features/emergency/external_launcher.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/widgets/message_bubble.dart';

int _bytes(String s) => utf8.encode(s).length;

/// The SOS text v1.0.1 sends: a sentence, a coordinate line and a maps link.
const _legacySos = '[SOS] 구조 요청! 도움이 필요합니다!\n'
    '📍 위치: 37.566535, 126.977969\n'
    'https://maps.google.com/maps?q=37.566535,126.977969';

void main() {
  final service = LocationService.instance;

  group('SOS text', () {
    test('fits one BLE write at worst-case coordinates and accuracy', () {
      final text = service.sosMessageWithLocation(
        -89.999999,
        -179.999999,
        accuracy: 123456789,
      );
      expect(text, '[SOS] 구조 요청 -89.999999,-179.999999 ±9999m');
      expect(_bytes(text), 50);
      expect(_bytes(text), lessThanOrEqualTo(LocationService.sosMaxBytes));
    });

    test('keeps the [SOS] tag older peers detect', () {
      expect(service.sosMessageWithLocation(37.566535, 126.977969),
          startsWith('[SOS] '));
      expect(LocationService.sosMessageNoLocation, startsWith('[SOS] '));
      expect(_bytes(LocationService.sosMessageNoLocation),
          lessThanOrEqualTo(LocationService.sosMaxBytes));
    });

    test('carries no URL and shows accuracy only when it is usable', () {
      expect(service.sosMessageWithLocation(37.566535, 126.977969, accuracy: 15),
          '[SOS] 구조 요청 37.566535,126.977969 ±15m');
      for (final accuracy in [null, 0.0, -1.0, double.nan, double.infinity]) {
        expect(
          service.sosMessageWithLocation(37.566535, 126.977969,
              accuracy: accuracy),
          '[SOS] 구조 요청 37.566535,126.977969',
        );
      }
    });

    test('is far smaller than the v1.0.1 text', () {
      expect(_bytes(_legacySos), greaterThan(LocationService.sosMaxBytes));
    });

    test('location share text is compact and has no URL', () {
      final text =
          service.locationShareMessage(-89.999999, -179.999999, accuracy: 1e9);
      expect(text, '📍 내 위치 -89.999999,-179.999999 ±9999m');
      expect(_bytes(text), lessThanOrEqualTo(LocationService.sosMaxBytes));
    });
  });

  group('parseGeoPoint', () {
    test('reads the compact format', () {
      expect(
        parseGeoPoint(
            service.sosMessageWithLocation(37.566535, 126.977969, accuracy: 15)),
        const GeoPoint(37.566535, 126.977969),
      );
      expect(
        parseGeoPoint(service.locationShareMessage(-33.868820, -151.209296)),
        const GeoPoint(-33.868820, -151.209296),
      );
    });

    test('reads the v1.0.1 SOS and location texts', () {
      expect(parseGeoPoint(_legacySos), const GeoPoint(37.566535, 126.977969));
      expect(
        parseGeoPoint('📍 내 위치: -12.500000, -70.250000\n'
            'https://maps.google.com/maps?q=-12.500000,-70.250000'),
        const GeoPoint(-12.5, -70.25),
      );
    });

    test('reads a bare maps link', () {
      expect(parseGeoPoint('https://maps.google.com/maps?q=-37.5000,127.0000'),
          const GeoPoint(-37.5, 127));
    });

    test('ignores text without a precise, in-range pair', () {
      for (final text in [
        '',
        '[SOS] 구조 요청 (위치 확인 불가)',
        'meet at 3.5, 4.5',
        'version 1.2345,6',
        '91.000000,10.000000',
        '10.000000,181.000000',
        '137.566535,126.977969',
      ]) {
        expect(parseGeoPoint(text), isNull, reason: text);
      }
    });

    test('skips an out-of-range pair and takes the next valid one', () {
      expect(parseGeoPoint('99.000000,10.000000 then 10.000000,20.000000'),
          const GeoPoint(10, 20));
    });
  });

  group('mapUris', () {
    const point = GeoPoint(37.566535, 126.977969);

    test('Android tries geo: first, then Google Maps', () {
      expect(mapUris(point, TargetPlatform.android).map((u) => '$u'), [
        'geo:37.566535,126.977969?q=37.566535,126.977969',
        'https://maps.google.com/maps?q=37.566535,126.977969',
      ]);
    });

    test('iOS tries Apple Maps first, then Google Maps', () {
      expect(mapUris(point, TargetPlatform.iOS).map((u) => '$u'), [
        'https://maps.apple.com/?q=37.566535,126.977969',
        'https://maps.google.com/maps?q=37.566535,126.977969',
      ]);
    });
  });

  group('MessageBubble map action', () {
    final original = openExternalUrl;
    tearDown(() {
      openExternalUrl = original;
      debugDefaultTargetPlatformOverride = null;
    });

    Future<void> pumpBubble(WidgetTester tester, String content) =>
        tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MessageBubble(
              isMe: false,
              message: MeshMessage(
                channelId: '#긴급',
                senderId: 'bbbbbbbbbbbbbbbb',
                senderNickname: 'peer',
                content: content,
              ),
            ),
          ),
        ));

    testWidgets('plain messages have no map action', (tester) async {
      await pumpBubble(tester, 'hello');
      expect(find.text('Open in Maps'), findsNothing);
    });

    testWidgets('opens the fallback when the first target fails, using only '
        'the parsed numbers', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final opened = <String>[];
      openExternalUrl = (uri) async {
        opened.add('$uri');
        return opened.length > 1;
      };
      await pumpBubble(
          tester, '$_legacySos\nhttps://evil.example/?q=1.0000,2.0000');
      await tester.tap(find.text('Open in Maps'));
      await tester.pump();
      expect(opened, [
        'geo:37.566535,126.977969?q=37.566535,126.977969',
        'https://maps.google.com/maps?q=37.566535,126.977969',
      ]);
      expect(find.byType(SnackBar), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('reports when no maps app can be opened', (tester) async {
      openExternalUrl = (_) async => false;
      await pumpBubble(tester, '[SOS] 구조 요청 37.566535,126.977969 ±15m');
      expect(tester.getSize(find.byType(OutlinedButton)).height,
          greaterThanOrEqualTo(48));
      await tester.tap(find.text('Open in Maps'));
      await tester.pump();
      expect(find.text("Couldn't open a maps app"), findsOneWidget);
    });
  });
}
