import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:jaenan_tok/main.dart';

void main() {
  testWidgets('App launches with loading screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: JaenanTokApp()));
    expect(find.text('재난톡'), findsOneWidget);
  });
}
