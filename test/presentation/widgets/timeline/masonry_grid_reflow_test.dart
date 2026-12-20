import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Tiles of uneven height, as a booru page serves them, so the kept tiles
  // end up in columns the next count does not have.
  final random = Random(7);
  final extents = [for (var i = 0; i < 90; i++) 60 + random.nextDouble() * 260];

  // The timeline gives every tile's extent up front; the grid is also checked
  // without it, the path a tile of unknown height would take.
  var withExtents = false;

  Widget grid(int columns, ScrollController controller) {
    return MaterialApp(
      home: CustomScrollView(
        controller: controller,
        slivers: [
          SliverMasonryGrid(
            gridDelegate: SliverSimpleGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
            ),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtentBuilder: withExtents
                ? (index, _) => index < extents.length ? extents[index] : null
                : null,
            delegate: SliverChildBuilderDelegate(
              (context, index) =>
                  SizedBox(key: ValueKey(index), height: extents[index]),
              childCount: extents.length,
            ),
          ),
        ],
      ),
    );
  }

  int visibleTiles(WidgetTester tester) {
    final screen = Offset.zero & tester.view.physicalSize;
    return find.byType(SizedBox).evaluate().where((element) {
      final box = element.renderObject! as RenderBox;
      return box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).overlaps(screen);
    }).length;
  }

  for (final mode in ['built', 'extent builder']) {
    group(mode, () {
      setUp(() => withExtents = mode == 'extent builder');

      testWidgets('cycling the column count keeps the grid laid out', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final jumps = Random(3);
        var columns = 2;

        await tester.pumpWidget(grid(columns, controller));
        for (var step = 0; step < 24; step++) {
          if (step.isOdd) {
            controller.jumpTo(
              jumps.nextDouble() * controller.position.maxScrollExtent / 2,
            );
            await tester.pump();
          }
          columns = columns == 4 ? 2 : columns + 1;
          await tester.pumpWidget(grid(columns, controller));

          expect(tester.takeException(), isNull, reason: 'step $step');
          expect(visibleTiles(tester), greaterThan(0), reason: 'step $step');
        }
      });

      testWidgets(
        '$mode: tiles kept at the top are placed in the new columns',
        (tester) async {
          tester.view.physicalSize = const Size(400, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final controller = ScrollController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(grid(4, controller));
          await tester.pumpWidget(grid(2, controller));

          expect(tester.takeException(), isNull);
          final first = tester.getRect(find.byKey(const ValueKey(0)));
          final second = tester.getRect(find.byKey(const ValueKey(1)));
          expect(first.top, 0);
          expect(second.top, 0);
          expect(first.width, closeTo((400 - 8) / 2, 0.01));
          expect(second.left, closeTo(first.right + 8, 0.01));
        },
      );

      testWidgets('deep in the list the tile in view stays in view', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = ScrollController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(grid(2, controller));
        controller.jumpTo(3000);
        await tester.pump();
        final inView = find
            .byType(SizedBox)
            .evaluate()
            .map((element) {
              final box = element.renderObject! as RenderBox;
              return (
                key: (element.widget.key! as ValueKey<int>).value,
                top: box.localToGlobal(Offset.zero).dy,
                bottom: box.localToGlobal(Offset.zero).dy + box.size.height,
              );
            })
            .where((tile) => tile.bottom > 0 && tile.top < 900);
        final anchor = inView.map((tile) => tile.key).reduce(min);

        await tester.pumpWidget(grid(4, controller));

        expect(tester.takeException(), isNull);
        final rect = tester.getRect(find.byKey(ValueKey(anchor)));
        expect(rect.bottom, greaterThan(0));
        expect(rect.top, lessThan(900));
      });
    });
  }
}
