import 'package:any_layout/any_layout.dart' as layout;
import 'package:any_layout_example/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('reorders labels and priorities while the reset button stays fixed', (tester) async {
    await tester.pumpWidget(const LayoutExample());
    await tester.pumpAndSettle();
    Finder item(String label) => find.byKey(ValueKey(label));
    Future<void> moveBefore(String from, String to) async {
      await tester.ensureVisible(item(from));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(item(from)));
      await gesture.moveTo(tester.getCenter(item(to)) - const Offset(8, 0));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await moveBefore('Active', 'Personal');
    expect(tester.getCenter(item('Active')).dx, lessThan(tester.getCenter(item('Personal')).dx));
    final reset = find.byTooltip('Reset priorities');
    await tester.ensureVisible(item('Travel'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(reset);
    await moveBefore('Travel', 'Rent');
    expect(tester.getRect(reset), rect);
    expect(tester.getCenter(item('Travel')).dy, lessThan(tester.getCenter(item('Savings')).dy));
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(tester.getCenter(item('Travel')).dy, greaterThan(tester.getCenter(item('Rent')).dy));
  });

  testWidgets('preview lays out natural and fixed runs and expands the categories', (tester) async {
    await tester.pumpWidget(const LayoutExample());
    await tester.pumpAndSettle();
    final wraps = find.byType(layout.Wrap);
    expect(wraps, findsNWidgets(3));
    expect(tester.renderObject<layout.RenderLayoutBox>(wraps.at(1)).resolvedRuns.first.children.first.span, 2);
    final button = find.byKey(const ValueKey('toggle-categories'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Collapse'), findsOneWidget);
    expect(tester.renderObject<layout.RenderLayoutBox>(wraps.last).resolvedRuns.length, greaterThan(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('resize preview keeps nested Flex and Grid attached while paragraph reflows', (tester) async {
    await tester.pumpWidget(const LayoutExample());
    final grid = find.byKey(const ValueKey('grid')), description = find.byKey(const ValueKey('description'));
    final before = tester.getSize(grid), initial = tester.getSize(description);
    final slider = find.byType(Slider);
    expect(find.ancestor(of: slider, matching: find.byType(layout.Expanded)), findsOneWidget);
    expect(find.ancestor(of: find.text('Everyday account'), matching: find.byType(layout.Row)), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(slider) + const Offset(26, 20));
    await tester.pumpAndSettle();
    expect(tester.getSize(grid).width, lessThan(before.width));
    expect(tester.getSize(description).width, lessThan(initial.width));
    expect(tester.getSize(description).height, greaterThan(initial.height));
    expect(tester.takeException(), isNull);
  });
}
