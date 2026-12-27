import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

class Counts {
  int live = 0, dry = 0, intrinsic = 0, baseline = 0;
}

class _Probe extends LeafRenderObjectWidget {
  const _Probe(this.counts, this.preferred, {super.key, this.axis = Axis.horizontal, this.adaptive});
  final Axis axis;
  final layout.AdaptiveSize? adaptive;
  final Counts counts;
  final double preferred;
  @override
  _Box createRenderObject(BuildContext context) => _Box(counts, preferred, axis, adaptive);
  @override
  void updateRenderObject(BuildContext context, _Box box) {
    if (box.preferred != preferred || box.axis != axis || box.adaptive != adaptive) {
      box.axis = axis;
      box.adaptive = adaptive;
      box.preferred = preferred;
      box.markNeedsLayout();
    }
  }
}

class _Box extends RenderBox {
  _Box(this.counts, this.preferred, this.axis, this.adaptive);
  Axis axis;
  layout.AdaptiveSize? adaptive;
  final Counts counts;
  double preferred;
  Size response(BoxConstraints c) {
    final main = axis == Axis.horizontal ? c.maxWidth : c.maxHeight;
    final desired = adaptive != null && main < adaptive!.threshold ? adaptive!.compact : preferred;
    final cross = main < preferred ? 20.0 : 10.0;
    return c.constrain(axis == Axis.horizontal ? Size(desired, cross) : Size(cross, desired));
  }

  @override
  void performLayout() {
    counts.live++;
    size = response(constraints);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    counts.dry++;
    return response(constraints);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    counts.baseline++;
    return baseline == TextBaseline.alphabetic ? size.height * .7 : size.height * .8;
  }

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) {
    counts.baseline++;
    return response(constraints).height * (baseline == TextBaseline.alphabetic ? 0.7 : 0.8);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    counts.intrinsic++;
    return 8;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    counts.intrinsic++;
    return preferred;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    counts.intrinsic++;
    return width < preferred ? 20 : 10;
  }

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);
}

class _BaselineReader extends SingleChildRenderObjectWidget {
  const _BaselineReader({required super.child});
  @override
  _Reader createRenderObject(BuildContext context) => _Reader();
}

class _Reader extends RenderProxyBox {
  double? alphabetic, ideographic;
  @override
  void performLayout() {
    super.performLayout();
    alphabetic = child!.getDistanceToBaseline(TextBaseline.alphabetic, onlyReal: true);
    ideographic = child!.getDistanceToBaseline(TextBaseline.ideographic, onlyReal: true);
  }
}

void main() {
  testWidgets('vertical dry offers leave mounted column geometry intact over 160/80/160', (t) async {
    final k = GlobalKey(), counts = Counts();
    Widget column(double h) => frame(
      layout.Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        key: k,
        children: [
          layout.Shrinkable(
            child: _Probe(counts, 150, axis: Axis.vertical, key: const ValueKey('p')),
          ),
        ],
      ),
      height: h,
    );
    await t.pumpWidget(column(160));
    final box = k.currentContext!.findRenderObject()! as layout.RenderLayoutBox;
    for (final h in [80.0, 160.0]) {
      final before = t.getRect(key('p')), calls = counts.live;
      final prediction = box.getDryLayout(BoxConstraints.tightFor(height: h));
      expect(t.getRect(key('p')), before);
      expect(counts.live, calls);
      await t.pumpWidget(column(h));
      expect(box.size, prediction);
    }
  });
  testWidgets('an opaque speculative query reports unsupported and the next live solve succeeds', (t) async {
    final k = GlobalKey();
    Widget row(double w) => frame(
      layout.Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        key: k,
        children: [
          layout.Shrinkable(
            child: LayoutBuilder(builder: (_, bounds) => tile('opaque', bounds.maxWidth < 80 ? 24 : 100)),
          ),
        ],
      ),
      width: w,
    );
    await t.pumpWidget(row(100));
    final box = k.currentContext!.findRenderObject()! as layout.RenderLayoutBox;
    expect(box.getDryLayout(const BoxConstraints.tightFor(width: 70)), const Size(70, 0));
    expect(t.takeException().toString(), contains('LayoutBuilder requires live layout'));
    expect(t.getSize(key('opaque')).width, 100);
    await t.pumpWidget(row(70));
    expect(t.getSize(key('opaque')).width, 24);
  });
  testWidgets('an unsupported dry size crosses nested rows without committing speculative geometry', (t) async {
    final k = GlobalKey();
    await t.pumpWidget(
      frame(
        layout.Row(
          key: k,
          mainAxisSize: MainAxisSize.min,
          children: [
            layout.Row(
              mainAxisSize: MainAxisSize.min,
              children: [LayoutBuilder(builder: (_, _) => tile('nested opaque', 36))],
            ),
          ],
        ),
        width: 120,
      ),
    );
    final box = k.currentContext!.findRenderObject()! as layout.RenderLayoutBox;
    final before = t.getRect(key('nested opaque'));
    expect(box.getDryLayout(const BoxConstraints(maxWidth: 80)), Size.zero);
    expect(t.takeException().toString(), contains('LayoutBuilder requires live layout'));
    expect(t.getRect(key('nested opaque')), before);
  });
  testWidgets('first available baseline and a later baseline-aligned participant agree dry and live', (t) async {
    final k = GlobalKey();
    await t.pumpWidget(
      frame(
        _BaselineReader(
          child: layout.Row(
            key: k,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(width: 10, height: 10),
              const Text('first', style: TextStyle(fontSize: 10)),
              const layout.FlexItem(
                alignSelf: CrossAxisAlignment.baseline,
                child: Text('anchor', style: TextStyle(fontSize: 18)),
              ),
            ],
          ),
        ),
        width: 180,
      ),
    );
    final box = k.currentContext!.findRenderObject()! as layout.RenderLayoutBox;
    final reader = t.renderObject<_Reader>(find.byType(_BaselineReader));
    expect(reader.alphabetic, box.getDryBaseline(box.constraints, TextBaseline.alphabetic));
    expect(reader.ideographic, box.getDryBaseline(box.constraints, TextBaseline.ideographic));
  });
  testWidgets('Grid live and dry baselines follow placement and first-row baseline alignment', (t) async {
    final gridKey = GlobalKey();
    const columns = [layout.Track.px(20), layout.Track.px(20)];
    const row = layout.Track.px(24);
    Widget label(double baseline, {double height = 10}) => Baseline(
      baseline: baseline,
      baselineType: TextBaseline.alphabetic,
      child: SizedBox(height: height, child: _Probe(Counts(), 8)),
    );
    Widget cell(int row, int column, Widget child, {bool aligned = false}) => layout.GridPlacement(
      rowStart: row,
      columnStart: column,
      alignSelf: aligned ? layout.AlignmentMode.baseline : null,
      child: child,
    );
    Future<void> check(
      List<Widget> children, {
      required double alphabetic,
      required double ideographic,
      TextBaseline? textBaseline,
    }) async {
      await t.pumpWidget(
        frame(
          _BaselineReader(
            child: layout.Grid(
              key: gridKey,
              columns: columns,
              autoRows: row,
              textBaseline: textBaseline,
              children: children,
            ),
          ),
          width: 40,
        ),
      );
      final reader = t.renderObject<_Reader>(find.byType(_BaselineReader));
      final grid = t.renderObject<layout.RenderLayoutBox>(find.byKey(gridKey));
      expect(reader.alphabetic, alphabetic);
      expect(reader.ideographic, ideographic);
      expect(grid.getDryBaseline(grid.constraints, TextBaseline.alphabetic), alphabetic);
      expect(grid.getDryBaseline(grid.constraints, TextBaseline.ideographic), ideographic);
    }

    await check([label(18), label(6)], alphabetic: 18, ideographic: 19);
    final laterRow = cell(2, 1, label(18));
    final secondColumn = cell(1, 2, label(11)), firstColumn = cell(1, 1, label(6));
    await check([laterRow, secondColumn, firstColumn], alphabetic: 6, ideographic: 7);
    await check([laterRow, cell(1, 2, label(6), aligned: true), cell(1, 1, label(18))], alphabetic: 6, ideographic: 7);
    await check(
      [
        laterRow,
        secondColumn,
        const layout.GridPlacement(
          rowStart: 1,
          columnStart: 1,
          alignSelf: layout.AlignmentMode.start,
          child: SizedBox(height: 12),
        ),
      ],
      alphabetic: 12,
      ideographic: 12,
    );

    // The taller label has a 2 px difference between baseline types, the shorter one 1 px.
    final group = [laterRow, cell(1, 2, label(11), aligned: true), cell(1, 1, label(6, height: 20), aligned: true)];
    await check(group, alphabetic: 11, ideographic: 13);
    await check(group, alphabetic: 10, ideographic: 12, textBaseline: TextBaseline.ideographic);
    final nested = layout.Grid(
      columns: columns,
      autoRows: row,
      textBaseline: TextBaseline.ideographic,
      children: group,
    );
    await check(
      [laterRow, layout.GridPlacement(rowStart: 1, columnStart: 1, columnSpan: 2, child: nested)],
      alphabetic: 10,
      ideographic: 12,
    );
  });
  testWidgets('supported dry size and both baselines predict 160/80/160 and preserve the current frame', (t) async {
    final counts = Counts(), k = GlobalKey();
    Widget row(double width) => frame(
      _BaselineReader(
        child: layout.Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          key: k,
          children: [layout.Shrinkable(child: _Probe(counts, 150, key: const ValueKey('probe')))],
        ),
      ),
      width: width,
    );
    await t.pumpWidget(row(160));
    final box = k.currentContext!.findRenderObject()! as layout.RenderLayoutBox;
    for (final width in [80.0, 160.0]) {
      final bounds = BoxConstraints.tightFor(width: width);
      final old = t.getRect(key('probe')), live = counts.live;
      final reader = t.renderObject<_Reader>(find.byType(_BaselineReader));
      final before = reader.alphabetic;
      final predicted = box.getDryLayout(bounds);
      final alphabetic = box.getDryBaseline(bounds, TextBaseline.alphabetic);
      final ideographic = box.getDryBaseline(bounds, TextBaseline.ideographic);
      expect(counts.live, live);
      expect(t.getRect(key('probe')), old);
      expect(reader.alphabetic, before);
      await t.pumpWidget(row(width));
      expect(box.size, predicted);
      expect(reader.alphabetic, alphabetic);
      expect(reader.ideographic, ideographic);
    }
    expect(counts.dry, greaterThan(0));
    expect(counts.baseline, greaterThan(0));
  });
  testWidgets('an ordinary child in a scrolling Flex keeps its natural live offer', (t) async {
    for (final axis in Axis.values) {
      final offers = <BoxConstraints>[];
      final row = axis == Axis.horizontal;
      final child = LayoutBuilder(
        builder: (_, bounds) {
          offers.add(bounds);
          return tile('content', 32, 24);
        },
      );
      Widget scroll(double gap) => frame(
        SingleChildScrollView(
          scrollDirection: axis,
          child: layout.Flex(
            direction: axis,
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [child, const SizedBox.square(dimension: 16)],
          ),
        ),
        width: 100,
        height: 80,
      );
      await t.pumpWidget(scroll(4));
      await t.pumpWidget(scroll(8));
      expect(offers, hasLength(1));
      expect(row ? offers.single.maxWidth : offers.single.maxHeight, double.infinity);
      expect(t.getSize(key('content')), row ? const Size(32, 80) : const Size(100, 24));
    }
  });
  testWidgets('bounded fixed-cross solve uses at most two actual child layouts on both axes', (t) async {
    for (final axis in Axis.values) {
      final a = Counts(), b = Counts();
      final adaptive = layout.AdaptiveSize(expanded: 100, compact: 24, threshold: 90);
      final root = layout.Flex(
        direction: axis,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          layout.Shrinkable(
            child: _Probe(a, 160, axis: axis, key: const ValueKey('label')),
          ),
          layout.Shrinkable(
            adaptive: adaptive,
            child: _Probe(b, 100, axis: axis, adaptive: adaptive, key: const ValueKey('action')),
          ),
        ],
      );
      await t.pumpWidget(
        frame(root, width: axis == Axis.horizontal ? 150 : 20, height: axis == Axis.horizontal ? 20 : 150),
      );
      final label = t.getSize(key('label')), action = t.getSize(key('action'));
      expect(axis == Axis.horizontal ? label.width : label.height, 60);
      expect(axis == Axis.horizontal ? action.width : action.height, 90);
      expect(a.live, inInclusiveRange(1, 2));
      expect(b.live, inInclusiveRange(1, 2));
      expect(a.intrinsic + b.intrinsic, 0);
      await t.pumpWidget(const SizedBox.shrink());
    }
  });
  testWidgets('real stretched row answers all intrinsic queries, natural text height changes at fixed width', (
    t,
  ) async {
    final k = GlobalKey();
    Widget row(String title, double scale) => frame(
      layout.Row(
        key: k,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [layout.FlexItem(minMain: 0, child: Text(title, style: const TextStyle(fontSize: 11)))],
      ),
      width: 75,
      scale: scale,
    );
    await t.pumpWidget(row('short', 1));
    final box = k.currentContext!.findRenderObject()! as layout.RenderLayoutBox, first = box.size;
    await t.pumpWidget(row('wrap a much longer real text label', 1.5));
    final h = box.getMinIntrinsicHeight(75);
    expect(h, box.size.height);
    expect(box.getMaxIntrinsicHeight(75), h);
    expect(h, greaterThan(first.height));
    expect(box.getMaxIntrinsicWidth(double.infinity), greaterThanOrEqualTo(box.getMinIntrinsicWidth(double.infinity)));
  });
}
