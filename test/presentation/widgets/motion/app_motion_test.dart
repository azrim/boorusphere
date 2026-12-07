import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/widgets/motion/app_dialog.dart';
import 'package:boorusphere/presentation/widgets/motion/shake_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'SpringCurve hits exact endpoints and overshoots gently for underdamped springs',
    () {
      final soft = AppMotion.curveSpringSoft;
      final pop = AppMotion.curveSpringPop;

      expect(soft.transform(0.0), 0.0);
      expect(soft.transform(1.0), 1.0);
      expect(pop.transform(0.0), 0.0);
      expect(pop.transform(1.0), 1.0);

      final samples = [for (var i = 1; i < 100; i++) pop.transform(i / 100)];
      expect(samples.any((v) => v > 1.0), isTrue);
    },
  );

  testWidgets(
    'ShakeBox translates horizontally on shake and skips under reduced motion',
    (tester) async {
      final controller = ShakeController();
      addTearDown(controller.dispose);

      Widget buildHost({required bool reducedMotion}) {
        return MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reducedMotion),
            child: Center(
              child: ShakeBox(
                controller: controller,
                child: const SizedBox(
                  width: 40,
                  height: 20,
                  child: Text('pin'),
                ),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildHost(reducedMotion: false));
      final rest = tester.getTopLeft(find.text('pin'));

      controller.shake();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(tester.getTopLeft(find.text('pin')).dx, isNot(rest.dx));

      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('pin')).dx, closeTo(rest.dx, 0.01));

      await tester.pumpWidget(buildHost(reducedMotion: true));
      controller.shake();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(tester.getTopLeft(find.text('pin')).dx, rest.dx);
    },
  );

  testWidgets(
    'showAppDialog scales in with spring and collapses to fade under reduced motion',
    (tester) async {
      Widget buildHost({required bool reducedMotion}) {
        return MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showAppDialog<void>(
                  context: context,
                  builder: (_) => const AlertDialog(title: Text('Dialog')),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildHost(reducedMotion: false));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      final earlyWidth = tester.getRect(find.byType(AlertDialog)).width;

      await tester.pumpAndSettle();
      final settledWidth = tester.getRect(find.byType(AlertDialog)).width;
      expect(earlyWidth, lessThan(settledWidth));

      Navigator.of(tester.element(find.text('Dialog'))).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(buildHost(reducedMotion: true));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      final reducedEarlyWidth = tester.getRect(find.byType(AlertDialog)).width;
      expect(reducedEarlyWidth, closeTo(settledWidth, 0.01));
    },
  );
}
