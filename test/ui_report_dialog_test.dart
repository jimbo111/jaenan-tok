import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/l10n/app_localizations.dart';
import 'package:jaenan_tok/models/message.dart';
import 'package:jaenan_tok/screens/report_dialog.dart';

void main() {
  testWidgets('a report that cannot be saved shows an error, not a crash',
      (tester) async {
    // Storage that loads but rejects every write.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async {
        if (call.method == 'getAll') return <String, Object>{};
        throw PlatformException(code: 'io', message: 'disk full');
      },
    );

    bool? reported;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              reported = await ReportDialog.show(
                context,
                MeshMessage(
                  channelId: 'lobby',
                  senderId: 'abcd1234',
                  senderNickname: 'Kim',
                  content: 'spam',
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    final en = AppLocalizations.of(tester.element(find.text('open')))!;

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.reportTypeSpam));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(reported, isFalse);
    expect(find.text(en.reportFailed), findsOneWidget);
  });
}
