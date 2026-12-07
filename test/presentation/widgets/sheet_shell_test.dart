import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/widgets/sheet_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const double _panelHeight = 240;

Widget _host({bool reducedMotion = false}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSheet<void>(
                  context: context,
                  builder: (_) => const SizedBox(
                    height: _panelHeight,
                    child: Text('panel'),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  Future<double> openAndMeasure(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    return tester.getTopLeft(find.text('panel')).dy;
  }

  testWidgets('a sheet arrives from the edge it is pinned to', (tester) async {
    await tester.pumpWidget(_host());
    final early = await openAndMeasure(tester);

    await tester.pumpAndSettle();
    final settled = tester.getTopLeft(find.text('panel')).dy;

    expect(early, greaterThan(settled));
    expect(settled, closeTo(600 - _panelHeight, 0.01));
  });

  testWidgets('reduced motion puts the sheet in place at once', (tester) async {
    await tester.pumpWidget(_host(reducedMotion: true));
    final early = await openAndMeasure(tester);

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('panel')).dy, early);
  });

  testWidgets('the sheet leaves faster than it came', (tester) async {
    await tester.pumpWidget(_host());
    await openAndMeasure(tester);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('panel')).dy,
      closeTo(600 - _panelHeight, 0.01),
    );

    Navigator.of(tester.element(find.text('panel'))).pop();
    await tester.pump();
    await tester.pump(AppMotion.durationMicro);

    expect(tester.getTopLeft(find.text('panel')).dy, closeTo(600, 0.01));
    await tester.pumpAndSettle();
    expect(find.text('panel'), findsNothing);
  });
}
