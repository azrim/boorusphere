import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/theme/app_haptics.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/widgets/glass_dialog.dart';
import 'package:boorusphere/presentation/widgets/motion/app_dialog.dart';
import 'package:boorusphere/presentation/widgets/motion/shake_box.dart';
import 'package:boorusphere/presentation/widgets/motion/tactile_press.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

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

      await tester.pumpWidget(buildHost(reducedMotion: false));
      controller.shake();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(tester.getTopLeft(find.text('pin')).dx, isNot(rest.dx));
      controller.stop();
      await tester.pump();
      expect(tester.getTopLeft(find.text('pin')).dx, closeTo(rest.dx, 0.01));
    },
  );

  testWidgets('TactilePress releases when pointer moves beyond touch slop', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: TactilePress(
            child: SizedBox(width: 100, height: 100, child: Text('tile')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final restWidth = tester.getSize(find.text('tile')).width;

    final center = tester.getCenter(find.text('tile'));
    final gesture = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(AppMotion.durationPress);
    final pressedScale = tester.widget<AnimatedScale>(
      find.byType(AnimatedScale),
    );
    expect(pressedScale.scale, AppMotion.pressScale);
    expect(restWidth, 100.0);

    await gesture.moveBy(const Offset(0, kTouchSlop + 10));
    await tester.pump();
    final releasedScale = tester.widget<AnimatedScale>(
      find.byType(AnimatedScale),
    );
    expect(releasedScale.scale, 1.0);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('AppHaptics preserves value equality and fireHaptic gate', (
    tester,
  ) async {
    expect(AppHaptics.standard, AppHaptics.standard);
    expect(
      AppHaptics.standard.copyWith(commit: null),
      AppHaptics.standard.copyWith(commit: null),
    );

    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          calls.add(call.arguments?.toString() ?? 'default');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              ref.watch(uiSettingStateProvider.select((it) => it.haptics));
              return TextButton(
                onPressed: () => fireHaptic(ref, AppHaptics.standard.commit),
                child: const Text('fire'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('fire'));
    await tester.pump();
    expect(calls, hasLength(1));

    final container = ProviderScope.containerOf(
      tester.element(find.text('fire')),
    );
    await container.read(uiSettingStateProvider.notifier).setHaptics(false);

    await tester.tap(find.text('fire'));
    await tester.pump();
    expect(calls, hasLength(1));
  });

  testWidgets(
    'showAppDialog scales in with spring and collapses to fade under reduced motion',
    (tester) async {
      Widget buildHost({required bool reducedMotion}) {
        return ProviderScope(
          overrides: [
            settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
          ],
          child: MaterialApp(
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
                    builder: (_) => const GlassAlertDialog(
                      title: Text('Dialog'),
                      content: Text('Body'),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildHost(reducedMotion: false));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      final earlyWidth = tester.getRect(find.byType(GlassAlertDialog)).width;

      await tester.pumpAndSettle();
      final settledWidth = tester.getRect(find.byType(GlassAlertDialog)).width;
      expect(earlyWidth, lessThan(settledWidth));

      Navigator.of(tester.element(find.text('Dialog'))).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(buildHost(reducedMotion: true));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      final reducedEarlyWidth = tester
          .getRect(find.byType(GlassAlertDialog))
          .width;
      expect(reducedEarlyWidth, closeTo(settledWidth, 0.01));
    },
  );
}
