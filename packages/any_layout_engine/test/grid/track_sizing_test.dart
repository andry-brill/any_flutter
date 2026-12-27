import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';

void main() {
  test('a definite grid skips contributions for fixed minima and fractional maxima', () {
    final tree = LayoutTree();
    final widths = <double>[];
    final child = tree.leaf(
      measure: (offer) {
        widths.add(offer.x.max);
        return Measurement(offer.x.max, 30);
      },
    );
    final root = tree.grid(
      layout: GridStyle(columns: List.filled(2, const Track.minmax(Track.px(0), Track.fr(1)))),
      children: [child],
    );
    final result = computeLayout(tree, root, const LayoutInput(x: AxisOffer.tight(200)));
    expect(widths, isNotEmpty);
    expect(widths, everyElement(100.0));
    expect(result[root].rect.height, 30);
  });

  test('constant tracks compose and grid styles snapshot caller-owned lists', () {
    const fraction = Track.fr(1);
    const limit = Track.fitContentPercent(.2);
    const tracks = [
      Track.px(10),
      Track.percent(.25),
      Track.minmax(Track.maxTrack(Track.px(0), Track.minTrack(Track.px(2), Track.px(4))), fraction),
    ];
    final pattern = tracks.toList();
    final columns = [Track.repeat(1, pattern)];
    final style = GridStyle(columns: columns);
    pattern.clear();
    columns.clear();
    final tree = LayoutTree();
    final root = tree.grid(layout: style, children: []);
    expect(computeLayout(tree, root, LayoutInput.tight(width: 100, height: 10))[root].columns, [10, 25, 65]);
    expect(limit.kind, TrackKind.fitContent);
    expect(limit.first!.kind, TrackKind.percent);
    expect(limit.first!.value, .2);
    expect(limit.first, same(limit.first));
  });

  test('grid construction validates explicit, implicit and nested track expressions', () {
    final invalid = throwsA(anyOf(isA<AssertionError>(), isA<ArgumentError>()));
    expect(() => GridStyle(columns: [Track.px(-1)]), invalid);
    expect(() => GridStyle(autoColumns: Track.percent(double.infinity)), invalid);
    expect(() => GridStyle(rows: [Track.fr(double.nan)]), invalid);
    expect(() => GridStyle(autoRows: Track.fitContent(-1)), invalid);
    expect(
      () => GridStyle(
        columns: [
          Track.autoFit([Track.fitContentPercent(-1)]),
        ],
      ),
      invalid,
    );
    expect(() => GridStyle(columns: const [Track.minmax(Track.fr(1), Track.auto())]), throwsArgumentError);
    expect(
      () => GridStyle(
        rows: [
          Track.repeat(2, const [Track.minTrack(Track.px(10), Track.fr(1))]),
        ],
      ),
      throwsArgumentError,
    );
    expect(() => GridStyle(autoRows: const Track.maxTrack(Track.px(10), Track.fitContent(20))), throwsArgumentError);
  });
  test('grid baseline group reserves ascent and descent with a fixed neighbour', () {
    final tree = LayoutTree();
    final empty = tree.leaf();
    Object item(double height, double baseline) =>
        tree.leaf(measure: (_) => Measurement(8, height, baseline: baseline));
    final a = item(12, 10), b = item(18, 7);
    final root = tree.grid(
      layout: GridStyle(
        columns: [
          Track.repeat(3, [Track.px(10)]),
        ],
        alignItems: AlignmentMode.baseline,
      ),
      children: [empty, a, b],
    );
    final r = computeLayout(tree, root, const LayoutInput(baseline: BaselineKind.alphabetic));
    expect(r[root].rows, [21]);
    expect(r[a].rect.y + 10, r[b].rect.y + 7);
    expect(r[root].baseline, 10);
  });
  test('a spanning contribution crossing fr tracks grows only flexible tracks', () {
    final t = LayoutTree();
    Object leaf(int col, double min, double max) => t.leaf(
      style: NodeStyle(cell: Cell(columnStart: col, rowStart: 1)),
      measure: (i) => Measurement(i.x.intrinsic == IntrinsicSize.minContent ? min : max, 20),
    );
    final children = [
      leaf(1, 30, 30),
      leaf(2, 0, 80),
      leaf(4, 40, 40),
      t.leaf(
        style: NodeStyle(cell: Cell(columnStart: 1, columnSpan: 4, rowStart: 2), width: Dimension.px(232)),
      ),
    ];
    final root = t.grid(
      layout: GridStyle(
        columns: [
          const Track.auto(),
          Track.minmax(Track.px(0), Track.minTrack(const Track.maxContent(), Track.percent(.66))),
          Track.minmax(Track.px(0), Track.fr(1)),
          const Track.auto(),
        ],
      ),
      children: children,
    );
    expect(computeLayout(t, root, LayoutInput.tight(width: 232, height: 40))[root].columns, [30, 80, 82, 40]);
    final span = t.leaf(
      style: NodeStyle(cell: Cell(columnSpan: 2)),
      measure: (_) => const Measurement(90, 10),
    );
    final intrinsic = t.grid(
      layout: GridStyle(columns: [Track.fr(1), Track.fr(2)]),
      children: [span],
    );
    expect(computeLayout(t, intrinsic, const LayoutInput())[intrinsic].columns, [30, 60]);
  });
  test('an explicit item minimum can release a fractional track below its min-content contribution', () {
    final t = LayoutTree();
    final item = t.leaf(
      style: const NodeStyle(minWidth: zero),
      measure: (_) => const Measurement(120, 10),
    );
    final root = t.grid(
      layout: GridStyle(columns: [Track.fr(1), Track.fr(1)]),
      children: [item, t.leaf()],
    );
    expect(computeLayout(t, root, LayoutInput.tight(width: 80, height: 10))[root].columns, [40, 40]);
  });
  test('fractional tracks, gap and RTL geometry, definite zero', () {
    for (final dir in FlowDirection.values) {
      final t = LayoutTree(), a = t.leaf(), b = t.leaf();
      final root = t.grid(
        layout: GridStyle(columns: [Track.fr(1), Track.fr(2)], columnGap: 12, direction: dir),
        children: [a, b],
      );
      final r = computeLayout(t, root, LayoutInput.tight(width: 120, height: 20));
      expect(r[root].columns, [36, 72]);
      expect(r[a].rect.x, dir == FlowDirection.ltr ? 0 : 84);
      expect(r[b].rect.x, dir == FlowDirection.ltr ? 48 : 0);
      expect(computeLayout(t, root, LayoutInput.tight(width: 0, height: 0))[root].columns, [0, 0]);
    }
  });
  test('auto-fill retains empty tracks and auto-fit collapses adjacent gutters', () {
    for (final fit in [true, false]) {
      final t = LayoutTree(), a = t.leaf();
      final pattern = [Track.minmax(Track.px(20), Track.fr(1))];
      final root = t.grid(
        layout: GridStyle(columns: [fit ? Track.autoFit(pattern) : Track.autoFill(pattern)], columnGap: 5),
        children: [a],
      );
      final r = computeLayout(t, root, LayoutInput.tight(width: 95, height: 10));
      expect(r[root].columns, fit ? [95, 0, 0, 0] : [20, 20, 20, 20]);
      expect(computeLayout(t, root, const LayoutInput())[root].columns, [20]);
    }
  });
  test('row contributions follow final spanning width and aspect ratio', () {
    final t = LayoutTree();
    final paragraph = t.leaf(
      style: NodeStyle(cell: Cell(columnSpan: 2)),
      measure: (i) => Measurement(i.x.constrain(120), i.x.max < 100 ? 30 : 10),
    );
    final image = t.leaf(style: const NodeStyle(aspectRatio: 2));
    final root = t.grid(
      layout: GridStyle(columns: [Track.minmax(Track.px(0), Track.fr(1)), Track.minmax(Track.px(0), Track.fr(1))]),
      children: [paragraph, image],
    );
    for (final w in [120.0, 80.0]) {
      final r = computeLayout(t, root, LayoutInput(x: AxisOffer.tight(w)));
      expect(r[root].rows, [w == 120 ? 10 : 30, w / 4]);
      expect(r[image].rect.y, w == 120 ? 10 : 30);
    }
  });
  test('intrinsic, fit-content and compound breadths use the resolved axis', () {
    final t = LayoutTree();
    Object leaf() => t.leaf(measure: (i) => Measurement(i.x.intrinsic == IntrinsicSize.minContent ? 12 : 80, 10));
    final root = t.grid(
      layout: GridStyle(
        columns: [
          const Track.minContent(),
          const Track.maxContent(),
          Track.fitContent(30),
          Track.minTrack(const Track.maxContent(), Track.percent(.1)),
          Track.maxTrack(Track.px(15), const Track.minContent()),
          Track.fitContentPercent(.1),
        ],
      ),
      children: List.generate(6, (_) => leaf()),
    );
    final r = computeLayout(t, root, LayoutInput(x: const AxisOffer.tight(400)));
    expect(r[root].columns, [12, 80, 30, 40, 15, 40]);
  });
  test('mixed percentages resolve against the intrinsic container after its size is known', () {
    final t = LayoutTree(), a = t.leaf(), b = t.leaf(), c = t.leaf(style: const NodeStyle(width: Dimension.px(20)));
    final root = t.grid(
      layout: GridStyle(columns: [Track.px(20), Track.percent(.5), Track.fr(1)]),
      children: [a, b, c],
    );
    final r = computeLayout(t, root, const LayoutInput());
    expect(r[root].rect.width, 40);
    expect(r[root].columns, [20, 20, 20]);
    expect(r[root].overflow.width, 60);
  });
  test('a compound percentage cap leaves room for the bar at the same loose and tight grid width', () {
    final tree = LayoutTree();
    Object item(double width) => tree.leaf(measure: (input) => Measurement(input.x.constrain(width), 20));
    final title = item(240), bar = item(0);
    final grid = tree.grid(
      layout: GridStyle(
        columns: const [
          Track.auto(),
          Track.minmax(Track.px(0), Track.minTrack(Track.maxContent(), Track.percent(.5))),
          Track.fr(1),
          Track.auto(),
        ],
        columnGap: 10,
      ),
      children: [item(40), title, bar, item(40)],
    );
    for (final query in QueryKind.values) {
      for (final width in const [AxisOffer.tight(350), AxisOffer(max: 600)]) {
        final result = computeLayout(tree, grid, LayoutInput(x: width, query: query));
        expect(result[grid].rect.width, 350);
        expect(result[grid].columns, [40, 175, 65, 40]);
        expect(result[title].rect.width, 175);
        expect(result[bar].rect.width, 65);
      }
    }
  });
  test('percentage minima and fit-content limits use the resolved height on a loose axis', () {
    for (final track in const [
      Track.minmax(Track.maxTrack(Track.percent(.5), Track.px(10)), Track.px(20)),
      Track.fitContentPercent(.5),
    ]) {
      final tree = LayoutTree();
      final child = tree.leaf(
        measure: (input) => Measurement(20, input.y.intrinsic == IntrinsicSize.minContent ? 10 : 120),
      );
      final grid = tree.grid(
        layout: GridStyle(columns: const [Track.px(20)], rows: [track]),
        children: [child],
      );
      final result = computeLayout(tree, grid, const LayoutInput(y: AxisOffer(min: 120, max: 200)));
      expect(result[grid].rect.height, 120);
      expect(result[grid].rows, [60], reason: track.kind.name);
    }
  });
}
