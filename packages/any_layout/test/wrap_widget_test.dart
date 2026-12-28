import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  layout.RenderLayoutBox box(WidgetTester tester) =>
      tester.renderObject<layout.RenderLayoutBox>(find.byType(layout.Wrap));

  for (final direction in TextDirection.values) {
    testWidgets('all alignment pairs match Flutter Wrap in $direction', (t) async {
      List<Widget> children(String id) => [
        tile('$id-a', 20, 20),
        tile('$id-b', 24, 12),
        tile('$id-c', 24, 16),
        tile('$id-d', 60, 18),
      ];
      final native = children('native'), actual = children('actual');
      for (final alignment in WrapAlignment.values) {
        for (final runs in WrapAlignment.values) {
          await t.pumpWidget(
            frame(
              Stack(
                fit: StackFit.expand,
                children: [
                  Wrap(
                    alignment: alignment,
                    runAlignment: runs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: native,
                  ),
                  layout.Wrap(
                    alignment: alignment,
                    runAlignment: runs,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: actual,
                  ),
                ],
              ),
              width: 120,
              height: 78,
              direction: direction,
            ),
          );
          for (final (i, child) in actual.indexed) {
            expect(
              t.getRect(find.byWidget(child)),
              t.getRect(find.byWidget(native[i])),
              reason: '$alignment, $runs, child $i',
            );
          }
        }
      }
    });

    testWidgets('unequal actions stay at the trailing edge when wrapping and resizing in $direction', (t) async {
      final actions = layout.Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 4,
        children: [tile('save', 80, 20), tile('cancel', 60, 20)],
      );
      for (final width in [200.0, 148.0, 147.0, 100.0, 200.0]) {
        await t.pumpWidget(frame(actions, width: width, direction: direction));
        final first = t.getRect(key('save')), second = t.getRect(key('cancel'));
        final together = width >= 148;
        expect(second.top, together ? first.top : first.bottom + 4);
        if (direction == TextDirection.ltr) {
          expect(second.right, width);
          expect(first.right, together ? second.left - 8 : width);
        } else {
          expect(second.left, 0);
          expect(first.left, together ? second.right + 8 : 0);
        }
      }
    });

    testWidgets('overflowAlignment switches every run at the fit boundary in $direction', (t) async {
      final wrap = layout.Wrap(
        alignment: WrapAlignment.center,
        overflowAlignment: WrapAlignment.end,
        gapBetween: (previous, next) => previous == 0 ? 6 : 4,
        runSpacing: 8,
        children: [tile('a', 40), tile('b', 30), tile('c', 50)],
      );
      for (final width in [160.0, 130.0, 129.0, 160.0]) {
        await t.pumpWidget(frame(wrap, width: width, direction: direction));
        final render = box(t), runs = render.resolvedRuns;
        final a = t.getRect(key('a')), b = t.getRect(key('b')), c = t.getRect(key('c'));
        double start(Rect rect) => direction == TextDirection.ltr ? rect.left : width - rect.right;
        if (width < 130) {
          expect(runs, hasLength(2));
          expect((start(a), start(b), start(c)), (53, 99, 79));
          expect(c.top, a.bottom + 8);
        } else {
          expect(runs.single.bounds.width, 130);
          final inset = (width - 130) / 2;
          expect((start(a), start(b), start(c)), (inset, inset + 46, inset + 80));
        }
        expect(render.getDryLayout(render.constraints), render.size);
        expect(render.resolvedRuns, same(runs));
      }
    });
  }

  testWidgets('alignment preserves loose and unbounded sizes and handles empty runs', (t) async {
    final wrap = layout.Wrap(
      alignment: WrapAlignment.end,
      runAlignment: WrapAlignment.spaceAround,
      spacing: 4,
      children: [tile('a', 40), tile('b', 30)],
    );
    for (final child in [wrap, UnconstrainedBox(child: wrap)]) {
      await t.pumpWidget(frame(child));
      final render = box(t);
      expect(render.size, const Size(74, 10));
      expect(render.getDryLayout(render.constraints), render.size);
      expect(render.resolvedRuns.single.bounds.x, 0);
      expect(render.resolvedRuns.single.bounds.y, 0);
    }
    await t.pumpWidget(
      frame(
        const layout.Wrap(alignment: WrapAlignment.spaceEvenly, runAlignment: WrapAlignment.spaceAround),
        width: 80,
        height: 40,
      ),
    );
    expect(box(t).size, const Size(80, 40));
    expect(box(t).resolvedRuns, isEmpty);
  });

  testWidgets('extra spacing preserves pair gaps, stretch and intrinsic measurements', (t) async {
    await t.pumpWidget(
      frame(
        layout.Wrap(
          alignment: WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          gapBetween: (a, b) => a == 0 ? 0 : 8,
          children: [tile('a', 20), tile('b', 20, 20), tile('c', 20)],
        ),
        width: 92,
        height: 60,
      ),
    );
    final render = box(t), runs = render.resolvedRuns;
    expect(runs.single.children.map((item) => item.bounds.x), [0, 32, 72]);
    expect(t.getRect(key('c')), const Rect.fromLTWH(72, 20, 20, 20));
    expect(render.getMinIntrinsicWidth(double.infinity), 20);
    expect(render.getMaxIntrinsicWidth(double.infinity), 60);
    expect(render.getDryLayout(const BoxConstraints.tightFor(width: 92)), const Size(92, 20));
    expect(render.resolvedRuns, same(runs));
  });

  testWidgets('partial columns align weighted children and spans without changing widths', (t) async {
    await t.pumpWidget(
      frame(
        layout.Wrap.columns(
          columns: 4,
          alignment: WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.end,
          spacing: 4,
          children: [
            layout.Expanded(flex: 2, child: tile('a', 1, 20)),
            layout.WrapItem(span: 2, child: tile('b', 1)),
          ],
        ),
        width: 112,
        height: 60,
      ),
    );
    expect(t.getRect(key('a')), const Rect.fromLTWH(0, 40, 40, 20));
    expect(t.getRect(key('b')), const Rect.fromLTWH(68, 45, 44, 10));
    expect(box(t).resolvedRuns.single.children.last.span, 2);
  });

  testWidgets('changing and clearing overflowAlignment preserves column widths and spans', (t) async {
    final items = [
      layout.Expanded(flex: 2, child: tile('a', 1)),
      layout.WrapItem(span: 2, child: tile('b', 1)),
      layout.WrapItem(span: 2, child: tile('c', 1)),
    ];
    for (final (mode, starts) in const [
      (WrapAlignment.start, [0, 44, 0]),
      (WrapAlignment.end, [24, 68, 58]),
      (WrapAlignment.center, [12, 56, 29]),
      (WrapAlignment.spaceBetween, [0, 68, 0]),
      (WrapAlignment.spaceAround, [6, 62, 29]),
      (WrapAlignment.spaceEvenly, [8, 60, 29]),
      (null, [12, 56, 29]),
    ]) {
      await t.pumpWidget(
        frame(
          layout.Wrap.columns(
            columns: 4,
            spacing: 4,
            alignment: WrapAlignment.center,
            overflowAlignment: mode,
            children: items,
          ),
          width: 112,
        ),
      );
      final runs = box(t).resolvedRuns;
      expect(runs.map((run) => run.children.length), [2, 1]);
      final placements = runs.expand((run) => run.children);
      expect(placements.map((item) => item.span), [1, 2, 2]);
      expect(placements.map((item) => item.bounds.width), [40, 44, 54]);
      expect(placements.map((item) => item.bounds.x), starts);
    }
  });

  testWidgets('the aligned overflow action remains tappable when collapsed and expanded', (t) async {
    var expanded = false;
    await t.pumpWidget(
      frame(
        StatefulBuilder(
          builder: (_, update) => layout.Wrap(
            alignment: WrapAlignment.end,
            overflowAlignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: 4,
            runSpacing: 4,
            maxRuns: 1,
            expanded: expanded,
            overflowBuilder: (_, count) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => update(() => expanded = !expanded),
              child: tile('more', 30, 20),
            ),
            children: [for (var i = 0; i < 4; i++) tile('item $i', 36, 20)],
          ),
        ),
        width: 90,
        height: 104,
      ),
    );
    await t.pumpAndSettle();
    expect(t.getTopLeft(key('item 0')), const Offset(20, 42));
    expect(t.getTopLeft(key('more')), const Offset(60, 42));
    await t.tapAt(const Offset(75, 52));
    await t.pumpAndSettle();
    expect(box(t).resolvedRuns.map((run) => run.bounds.y), [18, 42, 66]);
    expect(t.getTopLeft(key('item 0')), const Offset(7, 18));
    expect(t.getTopLeft(key('more')), const Offset(30, 66));
    await t.tapAt(const Offset(45, 76));
    await t.pumpAndSettle();
    expect(box(t).resolvedRuns.single.children.last.isOverflow, isTrue);
    expect(t.getTopLeft(key('more')), const Offset(60, 42));
  });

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
