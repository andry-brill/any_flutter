import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  layout.RenderLayoutBox box(WidgetTester tester) =>
      tester.renderObject<layout.RenderLayoutBox>(find.byType(layout.Wrap));

  testWidgets('responsive children receive the full loose width and unlimited height on every run', (t) async {
    final widths = <double>[];
    final preferred = ValueNotifier<double>(50);
    addTearDown(preferred.dispose);
    await t.pumpWidget(
      frame(
        layout.Wrap(
          spacing: 7,
          runSpacing: 13,
          children: [
            tile('first', 50, 20),
            LayoutBuilder(
              builder: (_, constraints) {
                expect(constraints.minWidth, 0);
                expect(constraints.maxHeight, double.infinity);
                widths.add(constraints.maxWidth);
                return ValueListenableBuilder<double>(
                  valueListenable: preferred,
                  builder: (_, width, _) => tile('second', width, 20),
                );
              },
            ),
          ],
        ),
        width: 107,
      ),
    );
    expect(widths, [107]);
    expect(box(t).resolvedRuns, hasLength(1));
    preferred.value = 51;
    await t.pump();
    expect(t.getTopLeft(key('second')), const Offset(0, 33));
    expect(box(t).resolvedRuns, hasLength(2));
    preferred.value = 50;
    await t.pump();
    expect(box(t).resolvedRuns, hasLength(1));
  });

  testWidgets('pair gaps, RTL, live bounds and dry queries are independent', (t) async {
    for (final width in [106.0, 107.0]) {
      await t.pumpWidget(
        frame(
          layout.Wrap(
            spacing: 20,
            gapBetween: (a, b) {
              expect((a, b), (0, 1));
              return 7;
            },
            runSpacing: 13,
            children: [tile('first', 50, 20), tile('second', 50, 20)],
          ),
          direction: TextDirection.rtl,
          width: width,
        ),
      );
      final render = box(t);
      final runs = render.resolvedRuns;
      expect(render.size.height, width == 106 ? 53 : 20);
      expect(runs.first.children.first.bounds.x, width - 50);
      expect(render.getDryLayout(const BoxConstraints.tightFor(width: 106)), const Size(106, 53));
      expect(render.getMinIntrinsicWidth(double.infinity), 50);
      expect(render.getMaxIntrinsicWidth(double.infinity), 100);
      expect(render.resolvedRuns, same(runs));
      expect(render.resolvedRuns.length, width == 106 ? 2 : 1);
    }
  });

  testWidgets('each fixed row has its own weights and incomplete rows reserve empty tracks', (t) async {
    await t.pumpWidget(
      frame(
        layout.Wrap.columns(
          columns: 2,
          spacing: 5,
          children: [
            layout.Expanded(flex: 2, child: tile('a', 20, 20)),
            tile('b', 40),
            tile('c', 20),
            tile('d', 20),
            tile('e', 20),
          ],
        ),
        width: 125,
      ),
    );
    expect(
      [
        for (final id in ['a', 'b', 'c', 'd', 'e']) t.getSize(key(id)).width,
      ],
      [80, 40, 60, 60, 60],
    );
    expect(t.getTopLeft(key('b')), const Offset(85, 5));
    expect(box(t).getMaxIntrinsicWidth(double.infinity), 125);
  });

  testWidgets('fixed spanning tail keeps its element, intrinsic width and focus', (t) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    Element? tail;
    for (final span in [1, 2]) {
      await t.pumpWidget(
        frame(
          IntrinsicWidth(
            child: layout.Wrap.columns(
              columns: 3,
              spacing: 10,
              children: [
                for (var i = 0; i < 4; i++) tile('tile $i', 20),
                layout.WrapItem(
                  key: const ValueKey('last'),
                  span: span,
                  child: Focus(focusNode: node, child: tile('tail', 80)),
                ),
              ],
            ),
          ),
        ),
      );
      tail ??= t.element(key('tail'));
      expect(t.element(key('tail')), same(tail));
      if (span == 1) node.requestFocus();
      await t.pump();
      expect(node.hasFocus, isTrue);
      expect(box(t).resolvedRuns.last.children.last.span, span);
    }
    expect(box(t).size.width, 125);
    expect(t.getSize(key('tail')).width, 80);
    expect(box(t).getDryLayout(const BoxConstraints.tightFor(width: 125)), box(t).size);
  });

  testWidgets('hidden children stay mounted but cannot paint, receive taps, focus or semantics', (t) async {
    final last = FocusNode();
    addTearDown(last.dispose);
    final reports = <(int, bool)>[];
    var taps = 0;
    Widget subject(bool expanded) => frame(
      layout.Wrap(
        spacing: 4,
        runSpacing: 4,
        maxRuns: 2,
        expanded: expanded,
        onVisibleLayoutChanged: (value) => reports.add((value.visibleCount, value.collapsible)),
        overflowBuilder: (_, count) =>
            SizedBox(key: const ValueKey('more'), width: 50, height: 20, child: Text(expanded ? 'Less' : '+$count')),
        children: [
          for (var i = 0; i < 4; i++) tile('item $i', 50, 20),
          Focus(
            key: const ValueKey('last'),
            focusNode: last,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: Semantics(label: 'Last item', child: tile('hidden', 50, 20)),
            ),
          ),
        ],
      ),
      width: 120,
    );
    await t.pumpWidget(subject(false));
    await t.pumpAndSettle();
    final action = t.element(key('more')), item = t.element(key('last'));
    expect(box(t).size, const Size(120, 44));
    expect(find.text('+2'), findsOneWidget);
    expect(reports, [(3, true)]);
    expect(last.canRequestFocus, isFalse);
    expect(find.bySemanticsLabel('Last item'), findsNothing);
    expect(box(t).paintsChild(box(t).childBefore(box(t).lastChild!)!), isFalse);
    await t.tapAt(const Offset(5, 5));
    expect(taps, 0);
    await t.pumpWidget(subject(true));
    await t.pumpAndSettle();
    expect(t.element(key('last')), same(item));
    expect(t.element(key('more')), same(action));
    expect(find.text('Less'), findsOneWidget);
    expect(reports, [(3, true), (5, true)]);
    expect(last.canRequestFocus, isTrue);
    expect(find.bySemanticsLabel('Last item'), findsOneWidget);
    await t.tapAt(t.getCenter(key('hidden')));
    expect(taps, 1);
  });

  testWidgets('the measured overflow label can grow from +9 to +10 and release space again', (t) async {
    Widget subject(double width) => frame(
      layout.Wrap(
        maxRuns: 1,
        overflowBuilder: (_, count) =>
            SizedBox(key: const ValueKey('more'), width: count < 10 ? 20 : 30, height: 20, child: Text('+$count')),
        children: [for (var i = 0; i < 12; i++) tile('item $i', 30)],
      ),
      width: width,
    );
    await t.pumpWidget(subject(110));
    await t.pumpAndSettle();
    final action = t.element(key('more'));
    expect(find.text('+9'), findsOneWidget);
    await t.pumpWidget(subject(100));
    await t.pumpAndSettle();
    expect(find.text('+10'), findsOneWidget);
    expect(t.getSize(key('more')).width, 30);
    expect(t.getTopLeft(key('more')).dx, 60);
    await t.pumpWidget(subject(110));
    await t.pumpAndSettle();
    expect(t.element(key('more')), same(action));
    expect(find.text('+9'), findsOneWidget);
  });

  testWidgets('a nonmonotonic overflow label settles with room for its widest state', (t) async {
    await t.pumpWidget(
      frame(
        layout.Wrap(
          maxRuns: 1,
          overflowBuilder: (_, count) => SizedBox(width: count == 2 ? 10 : 40, height: 20, child: Text('+$count')),
          children: [for (var i = 0; i < 3; i++) tile('item $i', 30)],
        ),
        width: 70,
      ),
    );
    expect(await t.pumpAndSettle(), lessThan(8));
    expect(find.text('+2'), findsOneWidget);
    expect(box(t).resolvedRuns.single.children, hasLength(2));
  });

  testWidgets('Wrap diagnoses incompatible placement and negative pair gaps', (t) async {
    for (final child in [
      layout.GridPlacement(child: tile('item', 10)),
      layout.WrapItem(child: tile('item', 10)),
      layout.Shrinkable(child: tile('item', 10)),
    ]) {
      await t.pumpWidget(frame(Offstage(child: layout.Wrap(children: [child])), width: 80, height: 40));
      expect(t.takeException(), isA<FlutterError>());
    }
    await t.pumpWidget(
      frame(
        Offstage(
          child: layout.Wrap(gapBetween: (_, _) => -1, children: [tile('a', 10), tile('b', 10)]),
        ),
        width: 80,
        height: 40,
      ),
    );
    expect(t.takeException(), isA<AssertionError>());
  });
}
