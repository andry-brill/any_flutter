import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  testWidgets('live placements retain aligned and spanned geometry across dry reads and resize', (t) async {
    final grid = layout.Grid(
      columns: const [layout.Track.fr(1), layout.Track.fr(1)],
      rows: const [layout.Track.px(24), layout.Track.px(20)],
      columnGap: 8,
      rowGap: 4,
      children: [
        layout.GridPlacement(
          rowStart: 2,
          columnSpan: 2,
          justifySelf: layout.AlignmentMode.center,
          child: tile('tail', 20),
        ),
        tile('first', 10),
      ],
    );
    for (final direction in TextDirection.values) {
      for (final w in [108.0, 208.0]) {
        await t.pumpWidget(frame(grid, width: w, direction: direction));
        final box = t.renderObject<layout.RenderLayoutBox>(find.byType(layout.Grid));
        final placements = box.resolvedPlacements;
        final layout.GridItemPlacement tail = placements.first;
        expect((tail.index, tail.row, tail.column, tail.columnSpan), (0, 2, 1, 2));
        expect((tail.cellBounds.x, tail.cellBounds.y, tail.cellBounds.width), (0, 28, w));
        for (final p in placements) {
          final b = p.bounds;
          expect(Rect.fromLTWH(b.x, b.y, b.width, b.height), t.getRect(key(p.index == 0 ? 'tail' : 'first')));
        }
        expect(placements.last.bounds.x, direction == TextDirection.ltr ? 0 : (w + 8) / 2);
        const dry = BoxConstraints.tightFor(width: 160);
        box.getDryLayout(dry);
        box.getMaxIntrinsicHeight(160);
        box.getDryBaseline(dry, TextBaseline.alphabetic);
        expect(box.resolvedPlacements, same(placements));
        expect(placements.clear, throwsUnsupportedError);
      }
    }
  });

  testWidgets('definite fractional columns give nested layout builders their span width before measuring auto rows', (
    t,
  ) async {
    final offers = <double>[];
    final grid = layout.Grid(
      columns: List.filled(3, const layout.Track.minmax(layout.Track.px(0), layout.Track.fr(1))),
      columnGap: 10,
      children: [
        layout.GridPlacement(
          columnSpan: 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: LayoutBuilder(
              builder: (_, bounds) {
                offers.add(bounds.maxWidth);
                return SizedBox(height: bounds.maxWidth / 2);
              },
            ),
          ),
        ),
        tile('last', 20),
      ],
    );
    await t.pumpWidget(frame(grid, width: 320));
    expect(offers, isNotEmpty);
    expect(offers, everyElement(200.0));
    expect(t.getSize(key('last')), const Size(100, 100));
  });

  testWidgets('Grid asserts on a negative gap on either axis', (t) async {
    for (final grid in [const layout.Grid(columnGap: -10), const layout.Grid(rowGap: -10)]) {
      await t.pumpWidget(frame(grid));
      expect(t.takeException(), isA<AssertionError>());
    }
  });

  testWidgets('Grid applies each gap independently when one axis has zero spacing', (t) async {
    for (final (column, row) in [(0.0, 4.0), (4.0, 0.0)]) {
      await t.pumpWidget(
        frame(
          layout.Grid(
            columns: const [layout.Track.px(16), layout.Track.px(16)],
            rows: const [layout.Track.px(10), layout.Track.px(10)],
            columnGap: column,
            rowGap: row,
            children: [layout.GridPlacement(columnStart: 2, rowStart: 2, child: tile('last', 16))],
          ),
        ),
      );
      expect(t.getTopLeft(key('last')), Offset(16 + column, 10 + row));
    }
  });

  testWidgets('a loose Grid caps its title at half its own width and gives the bar the remaining space', (t) async {
    final grid = layout.Grid(
      expandWidth: false,
      columns: const [
        layout.Track.auto(),
        layout.Track.minmax(
          layout.Track.px(0),
          layout.Track.minTrack(layout.Track.maxContent(), layout.Track.percent(.5)),
        ),
        layout.Track.fr(1),
        layout.Track.auto(),
      ],
      rows: const [layout.Track.px(20)],
      columnGap: 10,
      children: [tile('prefix', 40), tile('title', 240), tile('bar', 0), tile('suffix', 40)],
    );
    for (final bounds in const [BoxConstraints(maxWidth: 600), BoxConstraints.tightFor(width: 350)]) {
      await t.pumpWidget(frame(ConstrainedBox(constraints: bounds, child: grid)));
      final box = t.renderObject<layout.RenderLayoutBox>(find.byType(layout.Grid));
      expect(box.size.width, 350);
      expect(box.resolvedColumns, [40, 175, 65, 40]);
      expect(t.getSize(key('title')).width, 175);
      expect(t.getSize(key('bar')).width, 65);
    }
  });
  testWidgets('changing flow and explicit tracks moves a keyed child into the dense hole', (t) async {
    final k = GlobalKey();
    Widget grid(bool dense) => frame(
      layout.Grid(
        columns: [
          layout.Track.repeat(3, [layout.Track.px(dense ? 22 : 20)]),
        ],
        autoRows: layout.Track.px(10),
        flow: dense ? layout.GridFlow.rowDense : layout.GridFlow.row,
        children: [
          layout.GridPlacement(columnSpan: 2, child: tile('a', 0)),
          layout.GridPlacement(columnSpan: 2, child: tile('b', 0)),
          SizedBox(key: k),
        ],
      ),
      width: 70,
    );
    await t.pumpWidget(grid(false));
    final element = k.currentContext;
    expect(t.getTopLeft(find.byKey(k)), const Offset(40, 10));
    await t.pumpWidget(grid(true));
    expect(k.currentContext, same(element));
    expect(t.getTopLeft(find.byKey(k)), const Offset(44, 0));
  });
  testWidgets('one and two fractions, title span, mirror and mounted text reflow', (t) async {
    final gridKey = GlobalKey(), textKey = GlobalKey();
    final p = Text(
      'one two three four five six seven eight nine ten',
      key: textKey,
      style: const TextStyle(fontSize: 10),
    );
    Widget grid(double width, TextDirection dir, double scale) => frame(
      layout.Grid(
        key: gridKey,
        columns: [
          for (final f in [1.0, 2.0]) layout.Track.minmax(layout.Track.px(0), layout.Track.fr(f)),
        ],
        columnGap: 12,
        children: [
          layout.GridPlacement(columnStart: 1, columnSpan: 2, child: p),
          tile('a', 0),
          tile('b', 0),
        ],
      ),
      width: width,
      direction: dir,
      scale: scale,
    );
    await t.pumpWidget(grid(120, TextDirection.ltr, 1));
    final el = textKey.currentContext;
    final box = gridKey.currentContext!.findRenderObject()! as layout.RenderLayoutBox;
    expect(box.resolvedColumns, [36, 72]);
    expect(t.getTopLeft(key('b')).dx, 48);
    final initial = box.resolvedRows.first;
    await t.pumpWidget(grid(120, TextDirection.rtl, 1));
    expect(t.getTopLeft(key('a')).dx, 84);
    expect(t.getTopLeft(key('b')).dx, 0);
    await t.pumpWidget(grid(80, TextDirection.rtl, 1.4));
    expect(textKey.currentContext, same(el));
    expect(box.resolvedRows.first, greaterThan(initial));
  });
  testWidgets('a missing named area lays out at its content size beyond the explicit grid', (t) async {
    for (final width in [0.0, 12.0]) {
      await t.pumpWidget(
        frame(
          layout.Grid(
            columns: const [layout.Track.px(40)],
            rows: const [layout.Track.px(20)],
            areas: const ['present'],
            children: [
              layout.GridPlacement(area: 'present', child: tile('present', 0)),
              layout.GridPlacement(area: 'missing', child: tile('missing', width)),
            ],
          ),
          width: 40,
          height: 20,
        ),
      );
      expect(t.getRect(key('present')), const Rect.fromLTWH(0, 0, 40, 20));
      expect(t.getRect(key('missing')), Rect.fromLTWH(40, 20, width, 10));
    }
  });
  testWidgets('two missing named areas share the same implicit cell', (t) async {
    await t.pumpWidget(
      frame(
        layout.Grid(
          columns: const [layout.Track.px(40)],
          rows: const [layout.Track.px(20)],
          children: [
            layout.GridPlacement(area: 'sidebar', child: tile('sidebar', 12, 7)),
            layout.GridPlacement(area: 'footer', child: tile('footer', 6, 10)),
          ],
        ),
        width: 40,
        height: 20,
      ),
    );
    const cell = Rect.fromLTWH(40, 20, 12, 10);
    expect(t.getRect(key('sidebar')), cell);
    expect(t.getRect(key('footer')), cell);
  });
  testWidgets('dense placement, named spanning area, explicit overlap and moved hit target', (t) async {
    String? hit;
    Widget target(String n) => GestureDetector(
      key: ValueKey(n),
      behavior: HitTestBehavior.opaque,
      onTap: () => hit = n,
      child: const SizedBox.expand(),
    );
    final overlay = GlobalKey();
    Widget grid(bool moved) => frame(
      layout.Grid(
        columns: [
          layout.Track.repeat(3, [layout.Track.px(20)]),
        ],
        autoRows: layout.Track.px(20),
        areas: const ['top top .'],
        flow: moved ? layout.GridFlow.rowDense : layout.GridFlow.row,
        children: [
          layout.GridPlacement(area: 'top', child: target('back')),
          layout.GridPlacement(columnStart: moved ? 3 : 1, rowStart: 1, key: overlay, child: target('front')),
          layout.GridPlacement(columnSpan: 2, child: tile('wide', 1)),
          tile('last', 1),
        ],
      ),
      width: 60,
    );
    await t.pumpWidget(grid(false));
    final el = overlay.currentContext;
    expect(t.getTopLeft(key('last')), const Offset(40, 20));
    await t.tapAt(const Offset(5, 5));
    expect(hit, 'front');
    await t.pumpWidget(grid(true));
    expect(overlay.currentContext, same(el));
    await t.tapAt(const Offset(5, 5));
    expect(hit, 'back');
    await t.tapAt(const Offset(45, 5));
    expect(hit, 'front');
  });
  testWidgets('the front cell receives taps in a mirrored grid', (t) async {
    String? hit;
    Widget target(String name) => GestureDetector(
      key: ValueKey(name),
      behavior: HitTestBehavior.opaque,
      onTap: () => hit = name,
      child: const SizedBox.expand(),
    );
    await t.pumpWidget(
      frame(
        layout.Grid(
          columns: [layout.Track.fr(1), layout.Track.fr(2)],
          autoRows: layout.Track.px(40),
          columnGap: 12,
          children: [
            layout.GridPlacement(columnStart: 1, rowStart: 1, child: target('back')),
            layout.GridPlacement(columnStart: 1, rowStart: 1, child: target('front')),
          ],
        ),
        width: 120,
        direction: TextDirection.rtl,
      ),
    );
    expect(t.getTopLeft(key('front')).dx, 84);
    await t.tap(key('front'));
    expect(hit, 'front');
  });
  testWidgets('nested layouts, ordinary fixed child, paragraph and intrinsic row height', (t) async {
    final a = layout.Grid(
      columns: [layout.Track.fr(1)],
      children: [
        layout.Row(
          children: [
            tile('icon', 12),
            const layout.FlexItem(
              minMain: 0,
              child: Text('wrapping text inside nested flex', style: TextStyle(fontSize: 10)),
            ),
          ],
        ),
      ],
    );
    Widget wrap(double w) => frame(
      layout.Column(mainAxisSize: MainAxisSize.min, children: [a]),
      width: w,
    );
    await t.pumpWidget(wrap(180));
    final old = t.getSize(find.byType(layout.Grid));
    await t.pumpWidget(wrap(80));
    expect(t.getSize(find.byType(layout.Grid)).height, greaterThan(old.height));
    expect(t.getSize(key('icon')).width, 12);
  });
}
