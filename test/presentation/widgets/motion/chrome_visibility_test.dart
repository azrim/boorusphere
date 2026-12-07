import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/widgets/motion/chrome_visibility.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const double _chromeHeight = 60;

Widget _host({
  required bool visible,
  bool reducedMotion = false,
  ChromeHidingDirection direction = ChromeHidingDirection.toTop,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ChromeVisibility(
              visible: visible,
              direction: direction,
              child: const SizedBox(
                width: 200,
                height: _chromeHeight,
                child: Text('chrome'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  double opacity(WidgetTester tester) {
    final op = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(ChromeVisibility),
        matching: find.byType(Opacity),
      ),
    );
    return op.opacity;
  }

  testWidgets('chrome leaves faster than it arrives', (tester) async {
    await tester.pumpWidget(_host(visible: true));
    await tester.pumpAndSettle();

    await tester.pumpWidget(_host(visible: false));
    await tester.pump();
    await tester.pump(AppMotion.durationMicro);
    expect(opacity(tester), 0.0);

    await tester.pumpWidget(_host(visible: true));
    await tester.pump();
    await tester.pump(AppMotion.durationMicro);
    expect(opacity(tester), greaterThan(0.0));
    expect(opacity(tester), lessThan(1.0));

    await tester.pump(AppMotion.durationMedium);
    expect(opacity(tester), 1.0);
  });

  testWidgets('hidden chrome gates pointers and semantics', (tester) async {
    final pointerGate = find.descendant(
      of: find.byType(ChromeVisibility),
      matching: find.byType(IgnorePointer),
    );
    final semanticsGate = find.descendant(
      of: find.byType(ChromeVisibility),
      matching: find.byType(ExcludeSemantics),
    );

    await tester.pumpWidget(_host(visible: true));
    await tester.pumpAndSettle();
    expect(tester.widget<IgnorePointer>(pointerGate).ignoring, isFalse);
    expect(tester.widget<ExcludeSemantics>(semanticsGate).excluding, isFalse);

    await tester.pumpWidget(_host(visible: false));
    await tester.pump();
    expect(tester.widget<IgnorePointer>(pointerGate).ignoring, isTrue);
    expect(tester.widget<ExcludeSemantics>(semanticsGate).excluding, isTrue);
  });

  testWidgets('reduced motion drops the travel and keeps the fade', (
    tester,
  ) async {
    await tester.pumpWidget(_host(visible: true, reducedMotion: true));
    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('chrome'));

    await tester.pumpWidget(_host(visible: false, reducedMotion: true));
    await tester.pump();
    expect(tester.getTopLeft(find.text('chrome')), rest);
    expect(opacity(tester), 1.0);

    await tester.pump(const Duration(milliseconds: 60));
    expect(opacity(tester), greaterThan(0.0));
    expect(opacity(tester), lessThan(1.0));
    expect(tester.getTopLeft(find.text('chrome')), rest);

    await tester.pump(AppMotion.durationFade);
    expect(opacity(tester), 0.0);
  });

  testWidgets('normal motion travels while fading out', (tester) async {
    await tester.pumpWidget(_host(visible: true));
    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('chrome'));

    await tester.pumpWidget(_host(visible: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final moving = tester.getTopLeft(find.text('chrome'));
    expect(moving.dy, lessThan(rest.dy));
    expect(moving.dy, greaterThan(rest.dy - _chromeHeight));
  });
}
