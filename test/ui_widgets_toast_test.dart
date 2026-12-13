import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/widgets/jaenan_toast.dart';

late BuildContext _ctx;

Widget _app() => MaterialApp(
      builder: (context, child) => JaenanToastHost(child: child!),
      home: Builder(builder: (c) {
        _ctx = c;
        return const Scaffold();
      }),
    );

double _toastOpacity(WidgetTester tester, String title) {
  final opacity = tester.widget<Opacity>(
    find.ancestor(of: find.text(title), matching: find.byType(Opacity)).first,
  );
  return opacity.opacity;
}

void main() {
  testWidgets('toast becomes visible after its entry animation',
      (tester) async {
    await tester.pumpWidget(_app());
    JaenanToast.show(_ctx, title: 'hello', autoDismiss: null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_toastOpacity(tester, 'hello'), greaterThan(0.9));
  });

  testWidgets('toast is shown immediately when animations are disabled',
      (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: _app(),
    ));
    JaenanToast.show(_ctx, title: 'still', autoDismiss: null);
    await tester.pump();
    expect(_toastOpacity(tester, 'still'), 1.0);
  });

  testWidgets('toast sits above the keyboard', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    JaenanToast.show(_ctx, title: 'sos', autoDismiss: null);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('sos')).dy, lessThan(844 - 300));
  });

  testWidgets('auto-dismiss during a swipe-out does not leak a ticker',
      (tester) async {
    await tester.pumpWidget(_app());
    JaenanToast.show(
      _ctx,
      title: 'swipe',
      autoDismiss: const Duration(milliseconds: 1000),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.drag(find.text('swipe'), const Offset(-200, 0));
    await tester.pump(); // starts the 200ms swipe-out
    await tester.pump(const Duration(milliseconds: 50));
    // The auto-dismiss timer fires at 1000ms, mid swipe-out.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('swipe'), findsNothing);
  });

  testWidgets('disposing the host cancels pending auto-dismiss timers',
      (tester) async {
    await tester.pumpWidget(_app());
    JaenanToast.show(_ctx, title: 'bye');
    await tester.pump();
    // The test binding fails if a Timer outlives the widget tree.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('screen readers can dismiss a toast', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    JaenanToast.show(_ctx, title: 'a11y', autoDismiss: null);
    await tester.pumpAndSettle();
    tester.semantics.performAction(
      find.semantics.byAction(SemanticsAction.dismiss),
      SemanticsAction.dismiss,
    );
    await tester.pumpAndSettle();
    expect(find.text('a11y'), findsNothing);
    handle.dispose();
  });
}
