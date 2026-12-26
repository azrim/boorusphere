import 'package:boorusphere/presentation/widgets/expandable_group_list_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('large groups build visible rows and retain collapsed state', (
    tester,
  ) async {
    var built = 0;
    Widget list(int count) => MaterialApp(
      home: Scaffold(
        body: ExpandableGroupListView<int, String>(
          items: List.generate(count, (i) => i),
          groupedBy: (_) => 'Board',
          groupTitle: Text.new,
          itemBuilder: (id) {
            built++;
            return SizedBox(height: 60, child: Text('row $id'));
          },
        ),
      ),
    );
    await tester.pumpWidget(list(1000));
    expect(built, inInclusiveRange(1, 25));
    expect(find.text('row 0'), findsOneWidget);
    await tester.tap(find.text('Board'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(list(1001));
    expect(find.text('row 0'), findsNothing);
    await tester.tap(find.text('Board'));
    await tester.pumpAndSettle();
    expect(find.text('row 0'), findsOneWidget);
  });
}
