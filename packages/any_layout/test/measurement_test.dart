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

class _FiniteAction extends LeafRenderObjectWidget {
  const _FiniteAction(this.axis, this.offers);
  final Axis axis;
  final List<(bool, double)> offers;

  @override
  RenderBox createRenderObject(BuildContext context) => _FiniteBox(axis, offers);
}

class _FiniteBox extends RenderBox {
  _FiniteBox(this.axis, this.offers);
  final Axis axis;
  final List<(bool, double)> offers;

  Size _measure(BoxConstraints constraints, {required bool dry}) {
    final limit = axis == Axis.horizontal ? constraints.maxWidth : constraints.maxHeight;
    if (!limit.isFinite) throw StateError('This control requires a finite offer.');
    offers.add((dry, limit));
    final extent = limit < 100 ? 0.0 : 120.0;
    return constraints.constrain(axis == Axis.horizontal ? Size(extent, 16) : Size(16, extent));
  }

  @override
  void performLayout() => size = _measure(constraints, dry: false);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _measure(constraints, dry: true);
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
  for (final axis in Axis.values) {
    testWidgets('a custom ${axis.name} control gets a bounded offer and can return zero', (t) async {
      final row = axis == Axis.horizontal, offers = <(bool, double)>[];
      final k = GlobalKey();
      final flex = layout.Flex(
        key: k,
        direction: axis,
        gapBetween: (_, _) => 8,
        children: [
          layout.Shrinkable(
            child: Padding(
              key: const ValueKey('action'),
              padding: const EdgeInsets.all(4),
              child: _FiniteAction(axis, offers),
            ),
          ),
          const layout.Spacer(),
          const layout.FlexItem(shrink: 0, child: SizedBox.square(dimension: 40)),
        ],
      );
      Widget sized(double extent) => frame(flex, width: row ? extent : 40, height: row ? 40 : extent);
      double extent() => row ? t.getSize(key('action')).width : t.getSize(key('action')).height;
      await t.pumpWidget(sized(200));
      expect(offers, [(false, 144.0)]);
      expect(extent(), 128);
      final box = t.renderObject<layout.RenderLayoutBox>(find.byKey(k));
      final prediction = box.getDryLayout(BoxConstraints.tight(row ? const Size(140, 40) : const Size(40, 140)));
      expect(offers.last, (true, 84.0));
      expect(extent(), 128);
      await t.pumpWidget(sized(140));
      expect(offers, [(false, 144.0), (true, 84.0), (false, 84.0)]);
      expect(extent(), 8);
      expect(box.size, prediction);
    });

    for (final (factor, wide) in [(1.0, 88.0), (null, 138.0)]) {
      testWidgets('a decorated ${axis.name} action with Center factor $factor resizes and restores', (t) async {
        final row = axis == Axis.horizontal;
        final counts = Counts(), k = GlobalKey();
        final flex = layout.Flex(
          key: k,
          direction: axis,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            layout.Shrinkable(
              child: DecoratedBox(
                key: const ValueKey('button'),
                decoration: const BoxDecoration(color: Color(0xff000000)),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Center(
                    widthFactor: row ? factor : null,
                    heightFactor: row ? null : factor,
                    child: _Probe(counts, 80, axis: axis, key: const ValueKey('label')),
                  ),
                ),
              ),
            ),
            const layout.Spacer(),
            const SizedBox.square(dimension: 12),
          ],
        );
        Widget sized(double extent) => frame(
          UnconstrainedBox(constrainedAxis: axis, child: flex),
          width: row ? extent : 32,
          height: row ? 32 : extent,
        );
        double extent(String id) => row ? t.getSize(key(id)).width : t.getSize(key(id)).height;
        await t.pumpWidget(sized(150));
        expect(extent('button'), wide);
        expect(extent('label'), 80);
        expect(counts.live, 1);
        expect(counts.dry, 0);
        final box = t.renderObject<layout.RenderLayoutBox>(find.byKey(k));
        final dry = box.getDryLayout(
          row ? const BoxConstraints.tightFor(width: 70) : const BoxConstraints.tightFor(height: 70),
        );
        expect(extent('button'), wide);
        expect(extent('label'), 80);
        expect(counts.live, 1);
        expect(counts.dry, greaterThan(0));
        final queries = counts.dry;
        await t.pumpWidget(sized(70));
        expect(extent('button'), 58);
        expect(extent('label'), 50);
        expect(box.size, dry);
        expect(counts.live, 2);
        expect(counts.dry, queries);
        await t.pumpWidget(sized(150));
        expect(extent('button'), wide);
        expect(extent('label'), 80);
        expect(counts.live, 3);
        expect(counts.intrinsic, 0);
        expect(dry, row ? const Size(70, 28) : const Size(28, 70));
      });
    }
  }

  for (final fit in FlexFit.values) {
    testWidgets('nested shrinkable rows with $fit reuse natural measurements on the way down', (t) async {
      const depth = 10;
      final counts = Counts(), k = GlobalKey();
      var visits = 0;
      Widget content = _Probe(counts, 160, key: const ValueKey('leaf'));
      for (var i = 0; i < depth; i++) {
        content = layout.Row(
          key: i == depth - 1 ? k : null,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          gapBetween: (_, _) {
            visits++;
            return 0;
          },
          children: [
            layout.Shrinkable(fit: fit, child: content),
            const SizedBox.square(dimension: 4),
          ],
        );
      }
      await t.pumpWidget(frame(content, width: 240));
      final wide = Size(fit == FlexFit.tight ? 200 : 160, 10);
      expect(t.getSize(key('leaf')), wide);
      expect(visits, fit == FlexFit.tight ? 2 * depth - 1 : depth);
      final initial = fit == FlexFit.tight ? 2 : 1;
      expect(counts.live, initial);
      expect(counts.dry, 0);
      final box = t.renderObject<layout.RenderLayoutBox>(find.byKey(k));
      visits = 0;
      final predicted = box.getDryLayout(const BoxConstraints.tightFor(width: 128));
      expect(counts.live, initial);
      expect(t.getSize(key('leaf')), wide);
      expect(visits, lessThanOrEqualTo(2 * depth));
      visits = 0;
      await t.pumpWidget(frame(content, width: 128));
      expect(t.getSize(key('leaf')), const Size(88, 20));
      expect(box.size, predicted);
      expect(visits, lessThanOrEqualTo(2 * depth));
      expect(counts.live - initial, inInclusiveRange(1, 2));
    });
  }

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
  testWidgets('cached natural sizes never replace the final layout of a nested row', (t) async {
    final width = ValueNotifier(160.0);
    addTearDown(width.dispose);
    var visits = 0;
    final content = layout.Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        layout.FlexItem(
          minMain: 0,
          child: layout.Row(
            key: const ValueKey('inner'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            gapBetween: (_, _) {
              visits++;
              return 0;
            },
            children: [
              layout.FlexItem(
                minMain: 0,
                child: ValueListenableBuilder<double>(
                  valueListenable: width,
                  builder: (_, value, _) => tile('label', value),
                ),
              ),
              tile('tail', 4),
            ],
          ),
        ),
        tile('fixed', 40),
      ],
    );
    Widget sized(double limit) => frame(
      OverflowBox(minWidth: 0, maxWidth: limit, alignment: Alignment.topLeft, child: content),
      width: 260,
      height: 30,
    );
    void check(double extent) {
      expect(t.getSize(key('inner')).width, extent);
      expect(t.getSize(key('label')).width, extent - 4);
      expect(t.getTopLeft(key('tail')).dx, extent - 4);
      expect(t.getTopLeft(key('fixed')).dx, extent);
    }

    await t.pumpWidget(sized(140));
    check(100);
    expect(visits, 2);
    visits = 0;
    await t.pumpWidget(sized(160));
    check(120);
    expect(visits, 1);
    await t.pumpWidget(sized(double.infinity));
    check(164);
    await t.pumpWidget(sized(140));
    check(100);
    width.value = 56;
    await t.pump();
    check(60);
  });

  testWidgets('nested stretch reuses each cross size and invalidates it on a child-only update', (t) async {
    const depth = 10;
    final width = ValueNotifier(160.0);
    addTearDown(width.dispose);
    var visits = 0;
    Widget content = ValueListenableBuilder<double>(
      valueListenable: width,
      builder: (_, value, _) => tile('leaf', value, 12),
    );
    for (var i = 0; i < depth; i++) {
      content = layout.Row(
        mainAxisSize: MainAxisSize.min,
        gapBetween: (_, _) {
          visits++;
          return 0;
        },
        children: [
          layout.Shrinkable(child: content),
          tile('tail$i', 4, 12.0 + i),
        ],
      );
    }
    for (final available in [240.0, 128.0]) {
      visits = 0;
      await t.pumpWidget(frame(content, width: available));
      expect(visits, lessThanOrEqualTo(depth * (depth + 1) ~/ 2));
      expect(t.getSize(key('leaf')), Size(available == 240 ? 160 : 88, 21));
    }
    for (final value in [40.0, 160.0]) {
      width.value = value;
      await t.pump();
      final actual = value == 40 ? 40.0 : 88.0;
      expect(t.getSize(key('leaf')), Size(actual, 21));
      expect(t.getTopLeft(key('tail9')).dx, actual + 36);
    }
  });

  testWidgets('auto children that need finite constraints keep their bound through wrappers', (t) async {
    for (final action in <Widget>[
      const SizedBox(width: double.infinity),
      const Row(children: [Expanded(child: SizedBox())]),
      LayoutBuilder(
        builder: (_, c) {
          expect(c.hasBoundedWidth, isTrue);
          return SizedBox(width: c.maxWidth);
        },
      ),
    ]) {
      await t.pumpWidget(
        frame(
          layout.Row(
            children: [
              layout.Shrinkable(
                child: Padding(
                  key: const ValueKey('action'),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: action,
                ),
              ),
              layout.FlexItem(shrink: 0, child: tile('fixed', 40)),
            ],
          ),
          width: 140,
          height: 24,
        ),
      );
      expect(t.getSize(key('action')), const Size(100, 24));
      expect(t.getTopLeft(key('fixed')).dx, 100);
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
  testWidgets('changing Wrap alignment moves the live and dry baseline without remeasuring children', (t) async {
    final counts = Counts();
    final children = [_Probe(counts, 20), SizedBox(height: 20, child: _Probe(counts, 20))];
    for (final (alignment, runs, x, top) in [
      (WrapAlignment.start, WrapAlignment.start, 0, 0),
      (WrapAlignment.end, WrapAlignment.start, 60, 0),
      (WrapAlignment.end, WrapAlignment.center, 60, 20),
    ]) {
      await t.pumpWidget(
        frame(
          _BaselineReader(
            child: layout.Wrap(
              alignment: alignment,
              runAlignment: runs,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: children,
            ),
          ),
          width: 100,
          height: 60,
        ),
      );
      final render = t.renderObject<layout.RenderLayoutBox>(find.byType(layout.Wrap));
      final reader = t.renderObject<_Reader>(find.byType(_BaselineReader));
      expect(t.getTopLeft(find.byWidget(children.first)), Offset(x.toDouble(), top + 7.0));
      expect(reader.alphabetic, top + 14);
      expect(render.getDryBaseline(render.constraints, TextBaseline.alphabetic), reader.alphabetic);
      expect(render.getDryLayout(render.constraints), render.size);
      expect(counts.live, 2);
    }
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
