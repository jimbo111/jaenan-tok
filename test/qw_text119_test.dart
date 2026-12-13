import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:jaenan_tok/features/emergency/emergency_sms.dart';
import 'package:jaenan_tok/features/emergency/emergency_tools_sheet.dart';
import 'package:jaenan_tok/features/emergency/external_launcher.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';

Position _position() => Position(
      latitude: 37.566535,
      longitude: 126.977969,
      timestamp: DateTime(2026),
      accuracy: 15,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

const _bodyWithLocation = '[SOS] 구조 요청 37.566535,126.977969 ±15m\n'
    'https://maps.google.com/maps?q=37.566535,126.977969';

void main() {
  group('emergency SMS', () {
    test('body has the SOS text and a maps link when a position is known', () {
      expect(emergencySmsBody(_position()), _bodyWithLocation);
    });

    test('body says so when there is no position', () {
      expect(emergencySmsBody(null), '[SOS] 구조 요청 (위치 확인 불가)');
    });

    test('URI targets 119 and percent-encodes the body', () {
      final uri = emergencySmsUri('[SOS] a b\nc&d=e+f');
      expect(emergencySmsNumber, '119');
      expect('$uri', 'sms:119?body=%5BSOS%5D%20a%20b%0Ac%26d%3De%2Bf');
      expect(uri.scheme, 'sms');
      expect(uri.path, '119');
    });

    test('iOS separates the body with & and other platforms with ?', () {
      expect('${emergencySmsUri('a b', platform: TargetPlatform.iOS)}',
          'sms:119&body=a%20b');
      expect('${emergencySmsUri('a b', platform: TargetPlatform.android)}',
          'sms:119?body=a%20b');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect('${emergencySmsUri('a b')}', 'sms:119&body=a%20b');
      debugDefaultTargetPlatformOverride = null;
    });

    test('URI body decodes back to the exact report', () {
      final uri = emergencySmsUri(_bodyWithLocation);
      final encoded = '$uri'.substring('sms:119?body='.length);
      expect(encoded, isNot(contains('+')));
      expect(encoded, isNot(contains(' ')));
      expect(Uri.decodeComponent(encoded), _bodyWithLocation);
    });
  });

  group('EmergencyToolsSheet', () {
    final original = openExternalUrl;
    tearDown(() => openExternalUrl = original);

    Future<void> pumpSheet(WidgetTester tester, {Position? position}) =>
        tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: EmergencyToolsSheet(
              status: 'No nearby users',
              position: position,
              locationResolved: true,
            ),
          ),
        ));

    testWidgets('Text 119 opens the SMS app with the report, with no peers '
        'involved', (tester) async {
      final opened = <Uri>[];
      openExternalUrl = (uri) async {
        opened.add(uri);
        return true;
      };
      await pumpSheet(tester, position: _position());
      expect(find.text('No nearby users'), findsOneWidget);

      await tester.tap(find.text('Text 119'));
      await tester.pump();

      expect(opened, [emergencySmsUri(_bodyWithLocation)]);
      expect(find.text("Couldn't open a messaging app. Call 119 instead."),
          findsNothing);
    });

    testWidgets('without a position the report still opens', (tester) async {
      final opened = <Uri>[];
      openExternalUrl = (uri) async {
        opened.add(uri);
        return true;
      };
      await pumpSheet(tester);
      await tester.tap(find.text('Text 119'));
      await tester.pump();
      expect(opened, [emergencySmsUri('[SOS] 구조 요청 (위치 확인 불가)')]);
    });

    testWidgets('shows an error when no SMS app can be opened',
        (tester) async {
      openExternalUrl = (_) async => false;
      await pumpSheet(tester, position: _position());
      await tester.tap(find.text('Text 119'));
      await tester.pump();
      expect(find.text("Couldn't open a messaging app. Call 119 instead."),
          findsOneWidget);
    });
  });
}
