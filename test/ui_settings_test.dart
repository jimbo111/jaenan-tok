import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/storage/message_db.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/screens/settings_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'JaenanTok',
      packageName: 'test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Future<AppLocalizations> pumpSettings(WidgetTester tester) async {
    // Tall enough that every section is built and on screen.
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsScreen(),
      ),
    ));
    await tester.pump();
    return AppLocalizations.of(tester.element(find.byType(SettingsScreen)))!;
  }

  testWidgets('builds without framework assertions', (tester) async {
    await pumpSettings(tester);
    // ListTile asserts when a coloured box sits between it and its Material.
    expect(tester.takeException(), isNull);
  });

  testWidgets('export shows an error when the database cannot be read',
      (tester) async {
    await tester.runAsync(() async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await db.close();
      MessageDb.debugSetInstance(MessageDb.forTesting(db));
    });
    final en = await pumpSettings(tester);

    await tester.tap(find.text(en.exportDataLabel));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(en.exportFailed), findsOneWidget);
  });
}
