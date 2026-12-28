# any_layout_engine

[![pub package](https://img.shields.io/pub/v/any_layout_engine.svg)](https://pub.dev/packages/any_layout_engine) [![CI](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml)

Compute Flexbox, Grid and Wrap geometry in pure Dart. Supply content measurements from your renderer and get the size and position of each box, including fractional tracks and gaps.

**Layout without Flutter** · `Pure Dart` · `Flexbox` · `Grid` · `Wrap` · `Custom measurement` · `Resolved geometry`

![Terminal Flex rows shorten the same actions with middle ellipsis or compact labels and icons](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_layout_engine/screenshots/overview.png)

**Any packages** · [any_borders](https://pub.dev/packages/any_borders) · [any_compact_format](https://pub.dev/packages/any_compact_format) · [any_layout](https://pub.dev/packages/any_layout) · [any_sparklines](https://pub.dev/packages/any_sparklines) · [any_text](https://pub.dev/packages/any_text) · [any_timeago](https://pub.dev/packages/any_timeago) · [any_treemap](https://pub.dev/packages/any_treemap)

**License** · [Full terms](https://pub.dev/packages/any_layout_engine/license) · Free for non-commercial use. For commercial use, please become a [sponsor](https://github.com/sponsors/andry-brill).

[Quick start](#quick-start) · [Example](#example) · [Building a layout](#building-a-layout) · [Measuring content and reading results](#measuring-content-and-reading-results) · [Benchmarks](#benchmarks) · [Conformance and licensing](#conformance-and-licensing)

## Quick start

This library requires Dart 3.13.7 or later in the 3.x series. You can use it without Flutter.

Run this command in your Dart application.

```sh
dart pub add any_layout_engine
```

The engine has no runtime package dependencies.

This example puts a measured title in the first Grid column. A Flex row takes the remaining width and centers its icon vertically. The assertions check the column sizes, the icon’s position relative to its row, and the effect of narrowing the Grid. See the [example instructions](#example) to run it.

```dart
import 'package:any_layout_engine/any_layout_engine.dart';

void main() {
  final tree = LayoutTree();
  final title = tree.leaf(
    measure: (input) {
      final width = input.x.constrain(84);
      return Measurement(width, input.y.constrain(width < 84 ? 24 : 12));
    },
  );
  final icon = tree.leaf(
    style: const NodeStyle(width: Dimension.px(12), height: Dimension.px(12)),
  );
  const padded = NodeStyle(padding: Edges.all(Dimension.px(2)));
  final row = tree.flex(
    style: padded,
    layout: const FlexStyle(align: AlignmentMode.center),
    children: [icon],
  );
  final grid = tree.grid(
    style: padded,
    layout: GridStyle(columns: const [Track.auto(), Track.fr(1)], columnGap: 12),
    children: [title, row],
  );
  final wide = computeLayout(tree, grid, LayoutInput.tight(width: 200, height: 40));
  final columns = wide[grid].columns;
  assert(columns[0] == 84 && columns[1] == 100); // 200 − 4 padding − 12 gap − 84 title = 100.
  final rowBox = wide[row].rect;
  assert(rowBox.x == 98 && rowBox.y == 2);
  assert(rowBox.width == 100 && rowBox.height == 36);
  final iconBox = wide[icon].rect;
  assert(iconBox.x == 2 && iconBox.y == 12); // Relative to the row.

  final narrow = computeLayout(tree, grid, LayoutInput.tight(width: 120, height: 40, query: QueryKind.dry));
  assert(narrow[row].rect.width == 20);
  assert(wide[row].rect.width == 100); // The earlier snapshot still describes the wider grid.
}
```

## Example

The [console example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/example/main.dart) runs with the Dart SDK alone. Each character in the sample occupies one terminal column. The [renderer](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/example/console.dart) passes those measurements to `computeLayout` and places each action at its calculated position.

Both Flex rows leave at least one column between actions. Each button reports the width of the label that fits. Any remaining columns go to the spacer between the first two actions. **Share** and the menu stay fixed.

The first row shortens **Save all selected photos** and then **Add to album** with middle ellipses. The second tries **Save** and **Add**, then **↓** and **+**. The grid rounds shared edges to whole columns so the borders meet even when the tracks are fractional.

The second image pairs the console grid with a Wrap layout computed from the same engine. The `+4` action represents four hidden items.

![A terminal grid with shared edges and wrapped actions before and after expanding four hidden items](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_layout_engine/screenshots/overview_2.png)

The repository shares a Pub workspace with Flutter apps. Set it up once at the root, then run the
console example with Dart. Pass a width from 21 to 240 columns or use the default. Enabling
assertions also checks the Quick start geometry and the space returned by a compact action.

```sh
fvm install
fvm flutter pub get --enforce-lockfile
cd packages/any_layout_engine
fvm dart run --enable-asserts example/main.dart
fvm dart run example/main.dart 35
```

## Building a layout

Use `LayoutTree` to build from the leaves up. Each call to `leaf`, `flex`, `grid` or `wrap` returns a node ID. Pass child IDs to their parent in layout order and keep the IDs whose geometry you want to read.

All builders take `style: NodeStyle(...)` for width, height, min/max bounds, aspect ratio, margins, padding, and borders. Dimensions default to `auto` and edges to zero. The default border-box size includes padding and borders. Use `BoxSizing.contentBox` to size just the content. A node’s `flex`, `cell` or `wrap` settings control how its **parent** places it. A container’s `layout:` settings arrange its **children**.

All gaps must be finite and nonnegative. Negative values trigger a debug assertion and count as zero during layout with assertions disabled. This applies to `gap`, `lineGap`, `runGap`, `gapBefore`, `columnGap` and `rowGap`. A zero `gapBefore` overrides the default gap for that pair. The engine rejects NaN and infinities in every mode.

### Flexbox

Pass a `FlexStyle` to `tree.flex` for a row or column. The default is a single horizontal line with cross-axis stretch. Set `gap` for space between items, `wrap` and `lineGap` for multiple lines, and `justify` or `align` to position items. Reversed order, RTL, and first-baseline alignment are supported.

Set `NodeStyle.flex` to a `FlexChild` to control basis, growth, shrinkage, or an individual item’s alignment. By default an item can shrink down to its automatic content minimum. Set `minWidth: zero` on a row item, or `minHeight: zero` on a column item, when it should shrink below that minimum.

For example, take three items that each start at 224 units. With 108 fewer units available, the item with `shrink: 0` keeps its width. The items with `shrink: 1` and `shrink: 2` give up 36 and 72 units respectively. This ratio depends on the items starting at the same width and staying above their minimums.

### Auto shrink

Set `FlexChild(shrink: FlexShrink.auto)` on a child to let it return unused space on its Flex line. The first calculation uses a shrink factor of one for auto children and applies each child's minimum and maximum. Multiple auto children split their combined shortage budget by finite `weight`, up to their preferred sizes. Positive surplus follows the ordinary grow factors.

On a bounded line, each auto child without a declared starting size first gets the same loose maximum after fixed siblings, margins and gaps. With wrapping, each item can use the full line less its own margins. On an unbounded axis, the first offer stays unbounded. If the full label width is known, set `basis` to that width so the child chooses its presentation after allocation.

A loose auto child reports the width or height it actually takes. Flex holds that extent for this solve and redistributes the rest. For example, two items preferring 120 px get initial targets of 50 px in a 100 px row. A 60 px title minimum leaves 40 px for the auto action. If the action takes 24 px, the title gets 76 px. [Runnable example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/example/main.dart)

An auto child can declare `AdaptiveSize(expanded: 96, compact: 24, threshold: 72)` to reserve enough room for its expanded presentation whenever feasible. Equality with the threshold keeps it expanded. If a switch is necessary, Flex selects one compact control at a time and favors keeping earlier controls expanded when either choice fits. Bounds and presentation choices apply per line in rows, columns and wrapped layouts.

### Grid

Use `GridStyle.columns` and `rows` to define tracks. Children flow into cells in order, with implicit tracks added as needed. Use `NodeStyle.cell` to select one-based or negative grid lines, span tracks, or place a child in a named rectangular area. Grid also supports overlapping placements and dense packing by row or column.

`Cell.area` resolves a template area or one of its generated edge lines, such as `header-start` or `header-end`. An unresolved name places the child in one cell starting at the first implicit line beyond the explicit grid on each axis. Different unresolved names overlap in that cell. `GridStyle.autoColumns` and `autoRows` size its tracks.

| Track | How its size is determined |
| --- | --- |
| `Track.px(24)` | Reserves 24 logical units. |
| `Track.percent(0.5)` | Uses half the grid’s inner size on that axis. When the grid sizes itself to its content, percentages inside compound tracks and fit-content limits also resolve against that final inner size. |
| `Track.fr(1)` | Takes one weighted share of the space available to flexible tracks. |
| `Track.auto()`, `Track.minContent()`, `Track.maxContent()` | Size the track from its contents. |
| `Track.minmax(...)`, `Track.fitContent(...)` | Bound a track’s size. |
| `Track.repeat(...)`, `Track.autoFill(...)`, `Track.autoFit(...)` | Repeat a track pattern. Auto-fit collapses unused tracks and their gutters. |

For example, with 300 units of inner width, a 20-unit gap, and empty cells, two `1fr` columns get 140 units each. Two 50% columns get 150 units each, so the gap produces 20 units of overflow. The engine also supports `Track.minTrack` and `Track.maxTrack` for the pointwise minimum or maximum of two inflexible track sizes.

A Grid reports its first baseline from its first occupied row. Baseline-aligned items in that row supply their shared baseline. Otherwise the first item in logical column order supplies its baseline, using its bottom edge if it has no text baseline.

### Wrap

Use `tree.wrap(layout: const WrapStyle(gap: 8, runGap: 4), children: items)` for horizontal runs. Each child receives the full available width as a loose upper bound. The next child moves to a new run if its measured width and preceding gap would exceed the limit. Set `WrapChild(gapBefore: ...)` for an individual pair. The first child of a run has no leading gap.

Use `justify` to distribute extra width within each run and `alignContent` to distribute extra height among visible runs. Both default to `AlignmentMode.start` and accept `start`, `end`, `center`, `spaceBetween`, `spaceAround` and `spaceEvenly`. In RTL, horizontal start is on the right. Runs always progress from top to bottom.

Set `overflowAlignment` to any of the same six modes to override `justify` for **every** run when two or more runs are visible. Omit it to use `justify` at every width. For example, the layout below centers the children when they fit on one line and aligns every run to the trailing edge when they wrap. The runs stay centered vertically.

```dart
final wrap = tree.wrap(
  layout: const WrapStyle(
    gap: 8,
    runGap: 4,
    justify: AlignmentMode.center,
    overflowAlignment: AlignmentMode.end,
    alignContent: AlignmentMode.center,
  ),
  children: items,
);
final result = computeLayout(tree, wrap, LayoutInput.tight(width: 320, height: 120));
```

Alignment uses the final container size after wrapping and preserves the specified gaps. A loose maximum alone leaves the Wrap at its natural size. Use `align` to position children vertically inside each run. It defaults to `start` for natural runs and `center` for fixed columns.

For fixed columns, pass `WrapStyle(columns: 3)` and a finite width. Each row divides its remaining width independently. A `WrapChild(span: 2, flex: 3)` occupies a column weighted three and a second column weighted one, including the gap between them. Empty columns keep their shares when sizing children. In a partial row, the active horizontal alignment distributes that unused space among the visible children.

For collapsible natural runs, set `maxRuns` and optionally mark the last child with `WrapChild(isOverflow: true)`. If content exceeds the limit, the final visible run reserves space for that child. With `expanded: true` the action follows all content. A Wrap collapsed to one run uses `justify` even when it shows an overflow action. Expanding to multiple runs applies `overflowAlignment` if set.

Read `runs`, `visibleCount` and `collapsible` from the container result. Each run includes source indices and physical bounds. Skip nodes with `visible == false` when drawing.

## Measuring content and reading results

- **Leaf measurements.** A `measure` callback returns a synchronous `Measurement` of the content box. Each axis in `LayoutInput` supplies minimum and maximum bounds. Equal finite bounds fix the extent. A percentage resolves against that axis’s definite `basis`. For a min-content or max-content request, measure the requested axis under the constraints on the other axis.
- **Live and dry layout.** Live layout can commit the final size in the host. A dry query asks for a prediction without changing visible geometry. A host that needs live layout for a particular prediction can throw `UnsupportedMeasurement`. The engine caches preferred sizes within a single solve, so the next call can pick up changed content or constraints.
- **Geometry.** `computeLayout` returns an immutable `LayoutResult`. Look up a node by ID for its parent-relative `rect`, local `overflow` bounds, and final content `offer`. To align text, request an alphabetic or ideographic baseline and return its offset from the top of the leaf’s content box. For pixel snapping, pass `round: true` and the device’s `pixelRatio` to `computeLayout`.
- **Grid placements.** The Grid result exposes `columns`, `rows` and `placements` in source order. Each `GridItemPlacement` has a zero-based child index, one-based logical row and column, and both spans. Use `cellBounds` for the allocated area including internal gaps and `bounds` for the aligned child. Both are physical rectangles relative to the Grid, including in RTL.
- **Existing render trees.** Implement `LayoutHost` to use your own node IDs directly. Supply the box style with `style(node)`, the child layout settings with `containerStyle(node)` (`null` for leaves), the ordered child IDs with `children(node)`, and leaf measurements with `measure(node, input)`.
- **Custom hosts.** Implement `LayoutHost` to supply nodes and measurements. Flex uses the requested mode for both initial and allocated sizes. A live solve can measure a child more than once, and a matching first layout can be final. Automatic content minimums can still require an intrinsic query.

The engine covers in-flow boxes in horizontal writing modes, with LTR and RTL directions. The host owns text shaping, painting, scrolling, and any layout that requires positioned descendants.

## Benchmarks

The tables report native ahead-of-time (AOT) timings from an Intel Core i7-10870H on Windows on December 11, 2026. The randomized workloads in these tables used seed `12345`. Each Dart time is the median of five full layouts after one warm-up for that configuration. Each solve produces a fresh snapshot with rounded geometry. Tree construction and validation run outside the timer.

### Flex and Grid workloads

Taffy’s published Flex times come from a 2021 MacBook Pro with an M1 Pro at revision `e747f6e`. The ratio divides the local Dart median by Taffy’s published time for the same workload and target. Hardware, benchmark harnesses and random generators differ. The Grid rows report local timings only. The deep Flex workload with automatic width and height uses numeric `shrink: 1`. [Taffy’s published benchmark table](https://github.com/DioxusLabs/taffy/blob/v0.16.1/README.md#benchmarks-vs-yoga)

| Workload | Target | Actual nodes | Depth | Dart median (ms) | Taffy (ms) | Dart / Taffy |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Nested Flex, fixed sizes | 1,000 | 911 | 3 | 3.605 | 0.25023 | 14.41× |
| Nested Flex, fixed sizes | 10,000 | 9,111 | 4 | 41.639 | 2.6947 | 15.45× |
| Nested Flex, fixed sizes | 100,000 | 91,111 | 5 | 469.153 | 32.871 | 14.27× |
| Wide Flex | 1,000 | 1,003 | 2 | 2.693 | 0.47114 | 5.72× |
| Wide Flex | 10,000 | 10,001 | 2 | 47.775 | 4.8032 | 9.95× |
| Wide Flex | 100,000 | 100,000 | 2 | 711.479 | 58.111 | 12.24× |
| Deep Flex, random sizes | 4,000 | 3,071 | 11 | 14.618 | 1.816 | 8.05× |
| Deep Flex, random sizes | 10,000 | 8,191 | 12 | 38.595 | 4.5843 | 8.42× |
| Deep Flex, random sizes | 100,000 | 98,303 | 16 | 659.126 | 69.952 | 9.42× |
| Deep Flex, auto width and height | 4,000 | 3,071 | 11 | 33.155 | 4.7357 | 7.00× |
| Deep Flex, auto width and height | 10,000 | 8,191 | 12 | 85.869 | 11.894 | 7.22× |
| Deep Flex, auto width and height | 100,000 | 98,303 | 16 | 1413.913 | 164.24 | 8.61× |
| Super-deep Flex | 150 | 151 | 50 | 0.672 | 0.17902 | 3.75× |
| Super-deep Flex | 300 | 301 | 100 | 1.406 | 0.36689 | 3.83× |
| Wide Grid | 31 × 31 | 962 | 1 | 1.518 | — | — |
| Wide Grid | 100 × 100 | 10,001 | 1 | 26.789 | — | — |
| Wide Grid | 316 × 316 | 99,857 | 1 | 339.744 | — | — |

Flex targets are node budgets. Branching and integer subdivision determine the actual node count, including the root. Depth counts edges from the root to the deepest leaf. Grid targets give the number of tracks on each axis. Random workloads use a fixed Dart seed of 12345. [Upstream Flex workloads](https://github.com/DioxusLabs/taffy/blob/v0.16.1/benches/benches/flexbox.rs) · [Upstream Grid workloads](https://github.com/DioxusLabs/taffy/blob/v0.16.1/benches/benches/grid.rs)

### Auto shrink with a compact button

Each toolbar contains a title and a button, both with a 120 px flex basis. The title has a 60 px minimum. The button requests 24 px when its offer falls below 90 px. Both policies use `looseAllocation: true`, so the button can take its compact width in either run.

At 240 px, both children take 120 px. At 100 px, both policies offer the button 40 px and it takes 24 px. With `shrink: 1` the title keeps 60 px and 16 px stay unused. With `FlexShrink.auto` the title receives those 16 px and reaches 76 px.

At each node count, the benchmark reuses the same tree and alternates which shrink setting runs first. It checks the offer and final geometry in every row after each solve. The last column divides the auto median by the numeric median for the same row width.

| Toolbar rows | Nodes | Row width (px) | `shrink: 1` (ms) | `FlexShrink.auto` (ms) | Auto / numeric |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 333 | 1,000 | 240 | 1.374 | 1.307 | 0.95× |
| 333 | 1,000 | 100 | 1.437 | 1.810 | 1.26× |
| 3,333 | 10,000 | 240 | 19.368 | 21.698 | 1.12× |
| 3,333 | 10,000 | 100 | 25.049 | 27.659 | 1.10× |
| 33,333 | 100,000 | 240 | 278.044 | 300.744 | 1.08× |
| 33,333 | 100,000 | 100 | 306.168 | 328.496 | 1.07× |

### Running the benchmark

From the package directory, compile and run the benchmark in one command using Dart’s just-in-time (JIT) compiler.

```sh
fvm dart run tool/benchmark_solve.dart
```

To use the same compilation mode as the tables above, run `dart compile exe tool/benchmark_solve.dart`, then launch the executable at the path Dart prints. The compiler defaults to the current platform. [Dart compilation options](https://dart.dev/tools/dart-compile)

The benchmark writes both Markdown tables to standard output and sampling information to standard error. Append `> benchmark-tables.md` to the run command to save the tables. An optional positive integer argument sets the timeout in seconds per solve (default 30). [Benchmark source](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/tool/benchmark_solve.dart)

Wide Flex, deep Flex with random sizes and wide Grid run separately for seeds `12345`, `0`, `1`, `2` and `5`. Each seed changes the mix and placement of dimensions or tracks. Compare the same workload, target and seed across builds. A percentage near the root can affect an entire subtree, even when the node count is unchanged. Only the original workloads include published reference times.

## Conformance and licensing

Flexbox line sizing and Grid placement and track sizing follow Taffy v0.16.1. The conformance suite checks node geometry and resolved tracks against 124 upstream fixtures covering both text directions and box-sizing modes. Auto shrink with size feedback is specific to this engine. The pointwise Grid track functions come from a fork of `flutter_layout_grid`. [Pinned Taffy source](https://github.com/DioxusLabs/taffy/tree/d0ab9cf7344d702d2d24774d31e5237bde989c14) · [Fixture manifest](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/test/fixtures/taffy/manifest.json)

From the package directory in a source checkout, verify the fixture import and run the tests.

```sh
fvm dart run tool/import_taffy.dart --verify
fvm dart test
```

The Taffy and Grid components carry their respective MIT notices. See the [Taffy notice](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/THIRD_PARTY_LICENSE_TAFFY) and [Grid notice](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/THIRD_PARTY_LICENSE_GRID).
The overview uses [Roboto Mono](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/THIRD_PARTY_LICENSE_ROBOTO_MONO) under the Apache License 2.0.

---

[Changelog](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout_engine/CHANGELOG.md) · [Source](https://github.com/andry-brill/any_flutter/tree/main/packages/any_layout_engine) · [Report an issue](https://github.com/andry-brill/any_flutter/issues) · [Full collection](https://github.com/andry-brill/any_flutter)
