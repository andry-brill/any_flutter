import 'dart:math';

import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

void main() {
  for (final seed in [13, 751, 9137]) {
    test('auto shrink bounds, conservation, mirror and query agreement seed $seed', () {
      final random = Random(seed);
      for (var run = 0; run < 40; run++) {
        final t = LayoutTree(), preferred = <double>[], width = run == 0 ? 0.0 : random.nextDouble() * 180;
        final children = List.generate(1 + random.nextInt(30), (j) {
          final p = random.nextDouble() * 100;
          preferred.add(p);
          return t.leaf(
            style: NodeStyle(
              minWidth: zero,
              flex: FlexChild(shrink: FlexShrink.auto, weight: 1 + random.nextDouble() * 4),
            ),
            measure: (i) => Measurement(i.x.constrain(p), 10),
          );
        });
        LayoutResult solve(FlowDirection dir, QueryKind kind) {
          final root = t.flex(
            layout: FlexStyle(direction: dir),
            children: children,
          );
          return computeLayout(t, root, LayoutInput.tight(width: width, height: 15, query: kind));
        }

        final live = solve(FlowDirection.ltr, QueryKind.live),
            dry = solve(FlowDirection.ltr, QueryKind.dry),
            rtl = solve(FlowDirection.rtl, QueryKind.live);
        var total = 0.0;
        for (var j = 0; j < children.length; j++) {
          final id = children[j], a = live[id].rect;
          expect(a.width, inInclusiveRange(0, preferred[j] + 1e-8));
          expect(a.width, dry[id].rect.width);
          expect(rtl[id].rect.right, closeTo(width - a.x, 1e-8));
          total += a.width;
        }
        expect(total, closeTo(min(width, preferred.reduce((a, b) => a + b)), 1e-8));
      }
    });
  }
  test('long span and many siblings have finite geometry', () {
    final t = LayoutTree();
    final span = t.leaf(
      style: NodeStyle(cell: Cell(columnSpan: 1024)),
      measure: (_) => const Measurement(1024, 1),
    );
    final grid = t.grid(
      layout: GridStyle(autoColumns: Track.px(1)),
      children: [span, ...List.generate(1024, (_) => t.leaf())],
    );
    final root = t.flex(children: [grid]);
    final r = computeLayout(t, root, LayoutInput.tight(width: 1024, height: 10));
    expect(r[grid].columns.length, 1024);
    expect(r.nodes.values.every((n) => n.rect.right.isFinite && n.rect.bottom.isFinite), isTrue);
  });
}
