import 'package:any_layout/any_layout.dart' as layout;
import 'package:any_layout_example/main.dart';
import 'package:any_text/any_text.dart' as adaptive;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const save = 'Save all selected photos', add = 'Add to album';
  Finder button(String name) => find.byKey(ValueKey(name));

  void checkGaps(WidgetTester tester, double surplus) {
    double gap(String left, String right) => tester.getTopLeft(button(right)).dx - tester.getTopRight(button(left)).dx;
    expect(surplus, isNonNegative);
    expect(gap(save, add), 8 + surplus);
    expect(gap(add, 'Share'), 8);
    expect(gap('Share', 'More actions'), 8);
  }

  Future<void> show(WidgetTester tester, double width, {required bool compacts}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: width,
            child: PhotoToolbar(compacts: compacts),
          ),
        ),
      ),
    );
    for (final name in [save, add, 'Share', 'More actions']) {
      expect(find.semantics.byLabel(name), findsOne);
      expect(tester.getSize(button(name)).height, 44);
    }
    expect(find.text('Share'), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  testWidgets('the spacer collapses before one label, then both labels take a middle ellipsis', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> resize(double width) => show(tester, width, compacts: false);
    await resize(1100);
    double widthOf(String name) => tester.getSize(button(name)).width;
    final first = widthOf(save), second = widthOf(add), fixed = widthOf('Share');
    final menu = find.byIcon(Icons.more_horiz_rounded);
    final trailing = tester.getTopLeft(menu).dx - tester.getTopLeft(button('Share')).dx;
    final overhead = 10 + 3 * 8 + fixed + 44;
    for (final label in tester.widgetList<adaptive.Text>(find.byType(adaptive.Text))) {
      expect(label.compacts, isEmpty);
      expect(label.ellipsis, adaptive.TextEllipsis.middle);
    }
    for (final (width, shortenFirst, shortenSecond) in [
      (overhead + first + second, false, false),
      (overhead + (first + second) / 2 + second, true, false),
      (overhead + (first + second) / 2 + second - 1, true, false),
      (overhead + second * 1.5, true, true),
      (1100.0, false, false),
    ]) {
      await resize(width);
      expect(widthOf(save), shortenFirst ? inExclusiveRange(24, first) : equals(first));
      expect(widthOf(add), shortenSecond ? inExclusiveRange(24, second) : equals(second));
      expect(widthOf('Share'), fixed);
      expect(tester.getTopLeft(menu).dx - tester.getTopLeft(button('Share')).dx, trailing);
      final saveWidth = widthOf(save), addWidth = widthOf(add);
      final fit = overhead + saveWidth + addWidth;
      checkGaps(tester, width - fit);
      if (shortenFirst && width > fit) {
        // At the exact content width the same labels fit without a spacer.
        await resize(fit);
        expect(widthOf(save), saveWidth);
        expect(widthOf(add), addWidth);
        checkGaps(tester, 0);
      }
    }
  });

  testWidgets('compact labels progress from full text to verbs to icons and back', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> resize(double width) => show(tester, width, compacts: true);
    await resize(1100);
    final fixed = tester.getSize(button('Share'));
    final overhead = 10 + 3 * 8 + fixed.width + 44;
    List<RenderBox> alternatives(int i) {
      final box = tester.renderObject<RenderBox>(find.byType(adaptive.Text).at(i));
      final labels = <RenderBox>[];
      box.visitChildren((child) => labels.add(child as RenderBox));
      return labels;
    }

    final short = alternatives(0)[1].getMaxIntrinsicWidth(double.infinity) + 24;
    final shortFit = overhead + short + alternatives(1)[1].getMaxIntrinsicWidth(double.infinity) + 24;
    for (final (width, index) in [
      (1100.0, 0),
      (overhead + 2 * short + 2, 1),
      (shortFit, 1),
      (overhead + 100, 2),
      (overhead + 92, 2),
      (1100.0, 0),
    ]) {
      await resize(width);
      var fit = overhead;
      for (final (i, name) in [save, add].indexed) {
        final box = tester.renderObject<RenderBox>(find.byType(adaptive.Text).at(i));
        final visible = <RenderObject>[];
        box.visitChildrenForSemantics(visible.add);
        final selected = alternatives(i)[index];
        expect(visible, [selected]);
        final labelWidth = selected.getMaxIntrinsicWidth(double.infinity);
        expect(box.size.width, labelWidth);
        expect(tester.getSize(button(name)).width, labelWidth + 24);
        fit += labelWidth + 24;
        expect(box.getDryLayout(box.constraints), box.size);
      }
      expect(tester.getSize(button('Share')), fixed);
      checkGaps(tester, width - fit);
      if (width == shortFit || width == overhead + 92) expect(fit, width);
    }
  });

  testWidgets('category areas span shared fractional rows and columns', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: SizedBox(width: 696, height: 306, child: CategoryGrid())),
      ),
    );
    final grid = tester.renderObject<layout.RenderLayoutBox>(find.byType(layout.Grid));
    expect(grid.resolvedColumns, [168, 336, 168]);
    expect(grid.resolvedRows, [94, 94, 94]);
    expect(
      grid.resolvedPlacements.map(
        (p) => (CategoryGrid.categories[p.index].name, p.row, p.column, p.rowSpan, p.columnSpan),
      ),
      unorderedEquals([
        ('Housing', 1, 1, 1, 2),
        ('Travel', 1, 3, 2, 1),
        ('Groceries', 2, 1, 2, 1),
        ('Transport', 2, 2, 1, 1),
        ('Savings', 3, 2, 1, 2),
      ]),
    );
  });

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

    await tester.ensureVisible(button('keep-first'));
    await tester.tap(button('keep-first'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    await moveBefore('Travel', 'Rent');
    expect(tester.getCenter(item('Travel')).dy, greaterThan(tester.getCenter(item('Rent')).dy));
    await moveBefore('Travel', 'Savings');
    expect(tester.getCenter(item('Rent')).dx, lessThan(tester.getCenter(item('Travel')).dx));
    expect(tester.getCenter(item('Travel')).dy, lessThan(tester.getCenter(item('Savings')).dy));
  });

  testWidgets('weekly spending grows beyond the minimum when enabled', (tester) async {
    await tester.pumpWidget(const LayoutExample());
    final toggle = button('grow-chart'), chart = button('spending-chart');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    final fixed = tester.getSize(chart).height;
    expect(tester.getSize(button('spending')).height, 200);
    expect(find.text('Minimum chart height ${fixed.round()} px'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.getSize(chart).height, 260);
    expect(tester.getSize(button('spending')).height, 200 - fixed + 260);
    expect(find.text('Minimum chart height ${fixed.round()} px'), findsOneWidget);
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

  testWidgets('alignment menus move the category chips and runs independently', (tester) async {
    await tester.pumpWidget(const LayoutExample());
    await tester.pumpAndSettle();
    final categories = find.descendant(of: button('categories'), matching: find.byType(layout.Wrap));
    final box = tester.renderObject<layout.RenderLayoutBox>(categories);
    Future<void> choose(String label, String value) async {
      final menu = button(label);
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(value).last);
      await tester.pumpAndSettle();
    }

    final initial = box.resolvedRuns.single.bounds;
    expect(initial.right, box.size.width);
    expect(initial.y, greaterThan(0));
    expect(initial.y, (box.size.height - initial.height) / 2);
    await choose('Chip alignment', 'Start');
    expect(box.resolvedRuns.single.bounds.x, 0);
    expect(box.resolvedRuns.single.bounds.y, initial.y);
    await choose('Run alignment', 'End');
    expect(box.resolvedRuns.single.bounds.bottom, box.size.height);
    expect(box.resolvedRuns.single.bounds.x, 0);
    await choose('When wrapped', 'End');
    expect(box.resolvedRuns.single.bounds.x, 0);
    await tester.ensureVisible(button('toggle-categories'));
    await tester.tap(button('toggle-categories'));
    await tester.pumpAndSettle();
    expect(box.resolvedRuns.length, greaterThan(1));
    expect(box.resolvedRuns.last.bounds.bottom, box.size.height);
    for (final run in box.resolvedRuns) {
      expect(run.bounds.right, box.size.width);
    }
    await choose('When wrapped', 'Same as chips');
    expect(box.resolvedRuns.last.bounds.x, 0);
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
