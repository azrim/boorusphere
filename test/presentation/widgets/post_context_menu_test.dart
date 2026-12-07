import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_context_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _groups = [
  [
    PostContextMenuEntry(
      action: PostContextMenuAction.select,
      icon: Icons.check,
      label: 'Select',
    ),
    PostContextMenuEntry(
      action: PostContextMenuAction.favorite,
      icon: Icons.favorite,
      label: 'Favorite',
    ),
  ],
  [
    PostContextMenuEntry(
      action: PostContextMenuAction.download,
      icon: Icons.download,
      label: 'Download',
    ),
    PostContextMenuEntry(
      action: PostContextMenuAction.share,
      icon: Icons.share,
      label: 'Share',
    ),
  ],
];

Widget _host({bool reducedMotion = false}) {
  return MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: child!,
    ),
    home: Center(
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => showPostContextMenu(context, groups: _groups),
          child: const Text('open'),
        ),
      ),
    ),
  );
}

void main() {
  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
  }

  double rowOpacity(WidgetTester tester, String label) {
    final opacity = find.ancestor(
      of: find.text(label),
      matching: find.byType(Opacity),
    );
    return tester.widget<Opacity>(opacity.first).opacity;
  }

  double routeOpacity(WidgetTester tester) {
    final opacity = find.ancestor(
      of: find.text('Select'),
      matching: find.byType(Opacity),
    );
    return tester.widget<Opacity>(opacity.last).opacity;
  }

  testWidgets('rows arrive one after another', (tester) async {
    await tester.pumpWidget(_host());
    await open(tester);
    await tester.pump(const Duration(milliseconds: 60));

    expect(rowOpacity(tester, 'Select'), greaterThan(0.0));
    expect(rowOpacity(tester, 'Share'), 0.0);

    await tester.pumpAndSettle();
    expect(rowOpacity(tester, 'Share'), 1.0);
  });

  testWidgets('an invisible row is not a control', (tester) async {
    await tester.pumpWidget(_host());
    await open(tester);
    await tester.pump(const Duration(milliseconds: 60));

    final gate = find
        .ancestor(of: find.text('Share'), matching: find.byType(IgnorePointer))
        .first;
    expect(tester.widget<IgnorePointer>(gate).ignoring, isTrue);

    await tester.pumpAndSettle();
    expect(tester.widget<IgnorePointer>(gate).ignoring, isFalse);
  });

  testWidgets('reduced motion brings the whole menu in one fade', (
    tester,
  ) async {
    await tester.pumpWidget(_host(reducedMotion: true));
    await open(tester);

    expect(rowOpacity(tester, 'Select'), 1.0);
    expect(rowOpacity(tester, 'Share'), 1.0);
    final rest = tester.getTopLeft(find.text('Select'));

    expect(routeOpacity(tester), lessThan(1.0));

    await tester.pump(AppMotion.durationFade);
    expect(routeOpacity(tester), 1.0);
    expect(tester.getTopLeft(find.text('Select')), rest);
  });
}
