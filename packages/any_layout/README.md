# any_layout

[![pub package](https://img.shields.io/pub/v/any_layout.svg)](https://pub.dev/packages/any_layout) [![CI](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml)

Arrange Flutter widgets in rows, grids and wrapping groups. Let a label shrink to fit, keep columns aligned across rows, or move items by dragging their handles.

**Beyond [`Flex`](https://api.flutter.dev/flutter/widgets/Flex-class.html) & [`Wrap`](https://api.flutter.dev/flutter/widgets/Wrap-class.html)** · `Auto-shrink` · `Grid spans` · `Named areas` · `Overflow indicators` · `Drag reordering`

![A photo toolbar adapts to less space using middle ellipsis, compact labels and icons](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_layout/screenshots/overview.png)

**Any packages** · [any_borders](https://pub.dev/packages/any_borders) · [any_compact_format](https://pub.dev/packages/any_compact_format) · [any_layout](https://pub.dev/packages/any_layout) · [any_sparklines](https://pub.dev/packages/any_sparklines) · [any_text](https://pub.dev/packages/any_text) · [any_timeago](https://pub.dev/packages/any_timeago) · [any_treemap](https://pub.dev/packages/any_treemap)

**License** · [Full terms](https://pub.dev/packages/any_layout/license) · Free for non-commercial use. For commercial use, please become a [sponsor](https://github.com/sponsors/andry-brill).

[Quick start](#quick-start) · [Example](#example) · [Flex](#flex) · [Adaptive controls](#adaptive-controls) · [Wrap](#wrap) · [Grid](#grid) · [Reordering](#reordering) · [Measurement and debugging](#measurement-and-debugging)

## Quick start

This version of `any_layout` requires Flutter 3.47.9 or later and Dart `>=3.13.7 <4.0.0`.

Run this command in your Flutter application.

```sh
flutter pub add any_layout
```

### Your first row

Add the `layout` import alongside your usual Flutter import. This complete `lib/main.dart` keeps the amount at its preferred width and gives the account name the space left after the 12 px gap. The other examples use the same imports.

```dart
import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/material.dart';

void main() => runApp(
  MaterialApp(home: Scaffold(body: Center(child: balanceRow('Everyday account', '€240')))),
);

Widget balanceRow(String name, String amount) => layout.Row(
  spacing: 12,
  crossAxisAlignment: CrossAxisAlignment.center,
  children: [
    layout.Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
    Text(amount),
  ],
);
```

When migrating a Flutter flex layout, switch the parent and its sizing widgets together. Use `layout.Flex`, `layout.Row` or `layout.Column` with the package's `layout.Expanded`, `layout.Flexible` and `layout.Spacer`. Content such as `Text`, `Icon` and `Padding` comes from Flutter as usual.

## Example

Drag **Preview width** to compare two shrinkable Flex rows in `PhotoToolbar`. The buttons have an 8 px minimum gap. **Share** and the menu keep their width.

- With middle ellipses, **Save all selected photos** shortens first. **Add to album** shortens when space gets tighter.
- With compact alternatives, the same labels become **Save** and **Add**, then icons. Both keep their full accessible names.

Each `layout.Shrinkable` button fits the label chosen by [any_text](https://pub.dev/packages/any_text). Shorter labels return unused space to the row, so the spacer between the first two buttons can grow again. The second overview shows `CategoryGrid`, where five named areas span three columns and three rows.

The interactive account preview combines a two-column grid with a flex toolbar, wrapping chips and independently weighted rows. Use **Chip alignment** to position the categories and **Run alignment** to move the rows vertically. Set **When wrapped** to a different alignment, tap the category count to expand the list, then change **Preview width** to see how the chips move.

Drag the priority chips to change their order. Turn on **Keep first priority in place** to lock the first chip and try moving another chip ahead of it. You can still swap the other two.

Toggle **Allow chart to grow** below the priorities. The weekly spending chart displays the minimum height it receives after the heading and gap. With growth enabled it can take its full 260 px inside the scroll view.

![Named grid areas, end-aligned category chips before and after expansion, and a change in priority order](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_layout/screenshots/overview_2.png)

From the repository root, run the [example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout/example/lib/main.dart) with the following commands.

```sh
fvm install
fvm flutter pub get --enforce-lockfile
cd packages/any_layout/example
fvm flutter run --no-pub -d chrome
```

## Flex

The main axis is horizontal in a row and vertical in a column. Use `layout.Flex(direction: axis)` when choosing the direction at runtime. By default, the container fills a bounded main axis and stretches children across a single line. Set `mainAxisSize: MainAxisSize.min` to size it to its content within the parent's constraints.

### Choose a child

| Use | How the child gets its space |
| --- | --- |
| A direct child such as `Text('Preview width')` | Starts at its preferred width in a row or height in a column. It leaves extra space for siblings and can shrink to the minimum it reports. A wrapping label starts at its single-line width and can usually narrow to the width of its longest word. |
| `layout.Expanded` | Fills its share of the remaining space. Two children with `flex: 1` and `flex: 2` get one third and two thirds when neither hits a bound. |
| `layout.Flexible` | Can use up to its share. The default `FlexFit.loose` lets a small child leave part of its share unused. On an indefinite main axis the zero percent basis falls back to the child's natural size. A zero flex factor keeps its natural size within its bounds. |
| `layout.Spacer` | Reserves a share as empty space. Use `spacing` for a fixed gap. |
| `layout.Shrinkable` | Starts at its preferred size. If a loose child chooses a smaller size, siblings can use the space it gives back during the same layout. |
| `layout.FlexItem(remainingMin: …)` | Receives the minimum space left after siblings and gaps. Choose `RemainingMin.fixed` to take exactly that much or `RemainingMin.grow` to allow more. |
| `layout.FlexItem` | Sets the starting size (`basis`), growth and shrink factors, bounds and individual alignment. Use `shrink: 0` for a child that should keep its starting size during a shortage. |

A direct child uses `basis: layout.Dimension.auto()`, `grow: 0` and `shrink: 1`. To choose a starting size, give `layout.FlexItem` a basis such as `layout.Dimension.px(120)`. In a row of known width, `layout.Dimension.percent(0.5)` starts the child at half that width.

With numeric shrink, each child's share of a shortage depends on its factor multiplied by its starting size. Two items with `shrink: 1` starting at 100 and 50 px give up 20 and 10 px of a 30 px shortage if their minimums allow it.

### Fill a remaining minimum

In a vertical scroll view the maximum height is unbounded. Give the column a minimum height and let its heading take its natural height. The chart receives the remaining range directly, so a `LayoutBuilder` inside it can use `constraints.minHeight` on its first build.

```dart
Widget summary(Widget headline, Widget chart) => SingleChildScrollView(
  child: ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 200),
    child: layout.Column(
      spacing: 10,
      children: [
        headline,
        layout.FlexItem(remainingMin: layout.RemainingMin.grow, child: chart),
      ],
    ),
  ),
);
```

With a 40 px heading and a 10 px gap, the chart's minimum is 150 px. A 100 px chart takes 150 px and the column takes 200 px. A 260 px chart takes 260 px and the column takes 310 px. For a column constrained to 200–280 px the chart gets 150–230 px. Switch to `layout.RemainingMin.fixed` for exactly 150 px in either case. A heading and gap that already reach the minimum leave a floor of zero.

Rows use the same rules for width. `MainAxisSize.max` fills a finite maximum while preserving the incoming minimum for this calculation. `MainAxisSize.min` sizes the container to the space actually used, within its constraints. Any spare space follows the usual alignment.

Ordinary siblings grow or shrink first. An `Expanded` or `Spacer` can use the entire surplus, leaving a remaining minimum of zero. Use `minMain` on the participating item to reserve space before that split. A loose `Flexible` counts only the size it takes. A `Shrinkable` can also give space back to other ordinary siblings before the remaining range is calculated.

On a participating item, `remainingMin` replaces `basis`, `grow`, `shrink` and `fit`. Size bounds and alignment still apply. Multiple participants share each line's minimum by `weight` (equal by default). Fixed items keep that share and growing items split the remaining finite maximum by weight. With an unbounded maximum each can grow to its own limit. Wrapping uses each participant's explicit minimum to choose its line.

### Bound a child's size

`layout.FlexItem`, `layout.Expanded`, `layout.Flexible` and `layout.Shrinkable` accept these bounds in logical pixels.

| Bounds | In a row | In a column |
| --- | --- | --- |
| `minMain`, `maxMain` | Width | Height |
| `minCross`, `maxCross` | Height | Width |
| `minWidth`, `maxWidth` | Width | Width |
| `minHeight`, `maxHeight` | Height | Height |

Set `minMain: 0` on a `layout.FlexItem` to allow it to shrink below its content minimum. When two bounds apply to the same dimension, the larger minimum and smaller maximum apply. If those conflict, the minimum wins. Stretch respects each child's bounds. In a 48 px tall stretched row, `layout.Expanded(maxCross: 32, child: button)` gets a height of 32 px.

### Arrange and wrap children

- `mainAxisAlignment` positions children along a line. `crossAxisAlignment` positions them across it. Override one child with `alignSelf` on `layout.FlexItem`, `layout.Flexible` or `layout.Expanded`. For a row of different font sizes, use `CrossAxisAlignment.baseline` with `textBaseline: TextBaseline.alphabetic`.
- `spacing` sets the gap between adjacent children. `gapBetween(previous, next)` receives the source indices of neighboring content children. Use `gapBetween: (_, _) => 8` to keep one 8 px minimum gap even with consecutive spacers between them.
- `wrap: layout.Wrapping.wrap` starts another line when items run out of room. `runSpacing` separates lines and `runAlignment` positions them. `reverse` reverses the main direction and `layout.Wrapping.reverse` reverses the line order. Horizontal layout follows the surrounding `Directionality`.

## Adaptive controls

When styling the child of a `layout.FlexItem`, use `item.withChild(styledChild)` to retain its key, bounds, flex settings and measurement callbacks.

Use `layout.Shrinkable` for a child that can change its presentation under pressure. A `LayoutBuilder` can choose the breakpoint itself. In this row the title starts at 120 px and the filter switches to a 48 px icon button when offered less than 96 px.

```dart
Widget filterBar(String title, VoidCallback onFilter) => layout.Row(
  crossAxisAlignment: CrossAxisAlignment.center,
  children: [
    layout.FlexItem(
      basis: const layout.Dimension.px(120),
      minMain: 0,
      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    layout.Shrinkable(
      child: LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth >= 96) {
            return SizedBox(
              width: 120,
              child: OutlinedButton(onPressed: onFilter, child: const Text('Filter results')),
            );
          }
          return SizedBox(
            width: 48,
            child: IconButton(
              tooltip: 'Filter',
              onPressed: onFilter,
              icon: const Icon(Icons.filter_list),
            ),
          );
        },
      ),
    ),
  ],
);
```

At 240 px wide, the title and button get 120 px each. At 168 px, their first allocation is 84 px each. The compact button takes 48 px, so the title gets 120 px in the same layout. The compact widget must report the smaller width to release that space.

`layout.Shrinkable` uses `layout.FlexShrink.auto` with a zero main-axis minimum and a loose fit by default. When several shrinkable children compete for space, they divide their combined allocation by `flex` weight, up to each child's preferred size. A tight fit also uses `flex` to grow into surplus space.

In a bounded row, each shrinkable child without a declared size first gets the same loose maximum after fixed siblings, margins and gaps. Flex uses the widths the children report to divide the space, then offers smaller allocations where needed. If a control switches to a compact label or icon and takes less than its share, the other children can reclaim the difference. A `LayoutBuilder` may run more than once during this process.

A plain `Center` fills a finite offer. Use `Center(widthFactor: 1)` in a row or `Center(heightFactor: 1)` in a column to let the child return spare space to a `layout.Spacer`. In a wrapping Flex the first offer allows a whole line because siblings may wrap. On an unbounded axis, give controls that require a finite maximum a `maxMain`.

If the sizes are known, `adaptive: layout.AdaptiveSize(expanded: 120, compact: 48, threshold: 96)` lets the parent budget for the expanded control before switching it to compact. At the threshold the expanded form still fits. Keep declared sizes in sync with the child's content and text scale.

## Wrap

`layout.Wrap` measures each child with a loose upper bound of the available width and unrestricted height. Children keep the width they choose. This works well for chips, responsive controls and `LayoutBuilder` children. For children that grow and shrink together within each line, use `layout.Row(wrap: layout.Wrapping.wrap)`.

### Align children and runs

Use `alignment` to position children horizontally within each run and `runAlignment` to position the runs vertically. Both default to `WrapAlignment.start` and accept all six Flutter `WrapAlignment` values — `start`, `end`, `center`, `spaceBetween`, `spaceAround` and `spaceEvenly`.

Set `overflowAlignment` to any of the same six values to override `alignment` for **every** run when two or more runs are visible. Omit it or pass `null` to keep `alignment` at every width. The override changes horizontal placement only. It preserves line breaks, spacing, child sizes and `runAlignment`.

This example centers the chips when they fit on one line. When they wrap, each line aligns to the trailing edge (right in LTR, left in RTL). The group of runs stays centered vertically.

```dart
const SizedBox(
  width: 240,
  height: 120,
  child: layout.Wrap(
    alignment: WrapAlignment.center,
    overflowAlignment: WrapAlignment.end,
    runAlignment: WrapAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      Chip(label: Text('Personal')),
      Chip(label: Text('EUR')),
      Chip(label: Text('Active')),
    ],
  ),
)
```

Alignment distributes only the space left after measuring children and applying gaps. With loose constraints the Wrap takes its natural size. Give it a width to align shorter runs across the available space and extra height to see `runAlignment`. Without a finite width all children fit on one line.

`crossAxisAlignment` positions children vertically **within** a run. It takes Flutter's `CrossAxisAlignment`, including `stretch` and `baseline`, and defaults to `start` for natural runs.

`gapBetween(previous, next)` overrides horizontal spacing for adjacent content indices. The gap counts when deciding if a pair fits and disappears at a line break. Horizontal runs follow `Directionality`.

### Fixed columns

`Wrap.columns` requires a bounded width. Rows divide the available space independently and center their children vertically by default. Unused columns keep their share when sizing children. In a partial row, `alignment` or the active `overflowAlignment` distributes the unused width without resizing the children. Use `layout.Expanded` to change one column's weight or `layout.WrapItem` to span columns.

```dart
layout.Wrap.columns(
  columns: 3,
  spacing: 8,
  runSpacing: 4,
  children: const [
    layout.WrapItem(span: 2, child: Text('Next payment')),
    Text('€80'),
    layout.Expanded(flex: 2, child: Text('Rent')),
    layout.WrapItem(span: 2, child: Text('Friday')),
  ],
)
```

The first row divides space into three equal columns. The second uses weights 2, 1 and 1. A span includes the internal gaps. On a `WrapItem`, `flex` weights the first column and each additional column has weight one.

### Collapsible runs

Keep `expanded` in your widget's state. The final visible run reserves space for the measured action when content exceeds `maxRuns`. A Wrap collapsed to one visible run uses `alignment` even when the action is present. When multiple runs are visible, `overflowAlignment` applies to all of them, including the action, if set.

```dart
layout.Wrap(
  maxRuns: 2,
  expanded: expanded,
  spacing: 8,
  runSpacing: 4,
  overflowBuilder: (_, hidden) => TextButton(
    onPressed: () => setState(() => expanded = !expanded),
    child: Text(expanded ? 'Collapse' : '+$hidden'),
  ),
  children: categories,
)
```

Hidden children stay mounted and leave painting, hit testing, semantics and focus traversal. The label can change size as its count settles. `onVisibleLayoutChanged` reports `visibleCount` and `collapsible` after layout. The count excludes the action.

Read `RenderLayoutBox.resolvedRuns` for the last live Wrap layout. Each run exposes its bounds and ordered placements with source index, bounds, span and an `isOverflow` flag. Bounds use physical coordinates relative to the Wrap, including in RTL.

## Grid

Define the columns shared by all rows. A `layout.GridPlacement` can span cells, and ordinary children fill the next available cells in row order. This heading spans both columns, with income and spending side by side underneath.

```dart
Widget totalsGrid(Widget heading, Widget income, Widget spending) => layout.Grid(
  columns: const [
    layout.Track.minmax(layout.Track.px(0), layout.Track.fr(1)),
    layout.Track.minmax(layout.Track.px(0), layout.Track.fr(2)),
  ],
  columnGap: 12,
  rowGap: 8,
  children: [
    layout.GridPlacement(rowStart: 1, columnStart: 1, columnSpan: 2, child: heading),
    income,
    spending,
  ],
);
```

At 300 px wide the 12 px gap leaves 288 px, so the columns get 96 and 192 px. A percentage uses the grid's inner size before gaps. Two `layout.Track.percent(0.5)` columns would each take 150 px, with the gap adding 12 px of overflow.

### Choose a track size

| Track | Use it for |
| --- | --- |
| `layout.Track.px(80)`, `layout.Track.percent(0.5)` | A fixed logical size or a proportion of a definite grid width or height. |
| `layout.Track.fr(1)` | A weighted share of remaining space. A bare fractional track has a content minimum. Use `layout.Track.minmax(layout.Track.px(0), layout.Track.fr(1))` when it should shrink to zero. |
| `layout.Track.auto()`, `layout.Track.minContent()`, `layout.Track.maxContent()` | Sizing a track from its children. For wrapping text, min-content uses wrapping opportunities and max-content measures the unwrapped line. |
| `layout.Track.minmax(...)`, `layout.Track.fitContent(160)`, `layout.Track.fitContentPercent(0.5)` | Lower and upper sizing rules or a limit for a content-sized track. |
| `layout.Track.repeat(3, [const layout.Track.fr(1)])` | Repeat the same pattern a fixed number of times. |
| `layout.Track.autoFill(...)`, `layout.Track.autoFit([const layout.Track.px(80)])` | Repeat a pattern as often as space allows. Auto-fit collapses empty repeated tracks and their gaps. |

Use `layout.Track.minTrack(a, b)` or `layout.Track.maxTrack(a, b)` to take the smaller or larger of two inflexible sizes, such as 120 px and half the grid's width.

### Place and align cells

- `rowStart` and `columnStart` are one-based grid lines. Negative lines count back from the end of the explicit grid. `rowSpan` and `columnSpan` count tracks and default to one.
- For named areas, pass one string per row, such as `areas: const ['heading heading', 'income spending']`, then use `layout.GridPlacement(area: 'heading', child: title)`. Each name must form a rectangle. A dot leaves a cell unnamed.
- `GridPlacement.area` also accepts a generated edge line such as `heading-end`. An unresolved name uses the first implicit line beyond the explicit grid on each axis. In a one-cell grid, this places the child in row 3, column 3. Children with different unresolved names share that cell.
- `rows` and `columns` define explicit tracks. `autoRows` and `autoColumns` size tracks added during placement. `flow: layout.GridFlow.column` fills by column. `layout.GridFlow.rowDense` and `layout.GridFlow.columnDense` can fill holes left by earlier items.
- `justifyItems` and `alignItems` align children within cells. Override one cell with `justifySelf` or `alignSelf` on `layout.GridPlacement`. `justifyContent` and `alignContent` align the tracks within the grid. These properties use `layout.AlignmentMode`.

## Reordering

Use `layout.ReorderableWrap` for flowing chips, `layout.ReorderableWrap.columns` for independently weighted rows, or `layout.ReorderableGrid` for shared tracks. Wrap each movable child in a `layout.ReorderableItem` with a unique, stable key. Put a `layout.ReorderableDragStartListener` around the handle or the entire item. Ordinary children stay in their original positions.

Both reorderable Wrap constructors accept the same `alignment`, `overflowAlignment` and `runAlignment` settings as `layout.Wrap`. Drag handles and drop targets follow the aligned positions.

This example belongs in a Flutter `State`. Dragging a label past the other labels moves it to the end. The reset button stays in the last column.

```dart
final labels = ['Rent', 'Food', 'Travel'];

void moveLabel(layout.ReorderMove move) => setState(() => move.applyTo(labels));

Widget label(String name) => layout.ReorderableItem(
  key: ValueKey(name),
  child: layout.ReorderableDragStartListener(
    child: Chip(avatar: const Icon(Icons.drag_indicator), label: Text(name)),
  ),
);

Widget priorities() => layout.ReorderableGrid(
  columns: const [layout.Track.fr(1), layout.Track.fr(1), layout.Track.maxContent()],
  columnGap: 8,
  rowGap: 8,
  onMove: moveLabel,
  children: [
    label(labels.first),
    label(labels[1]),
    layout.GridPlacement(columnSpan: 2, child: label(labels.last)),
    layout.GridPlacement(
      columnStart: 3, rowStart: 1, rowSpan: 2,
      child: IconButton(
        icon: const Icon(Icons.restart_alt),
        onPressed: () => setState(() => labels.setAll(0, ['Rent', 'Food', 'Travel'])),
      ),
    ),
  ],
);
```

For a natural Wrap, reuse the same items and callback. These optional guards keep the first label in place. `canDrag` prevents picking it up and `canMove` prevents another label from displacing it.

```dart
layout.ReorderableWrap(
  spacing: 8,
  runSpacing: 8,
  canDrag: (index) => index != 0,
  canMove: (move) => move.finalIndex != 0,
  onMove: moveLabel,
  children: [for (final name in labels) label(name)],
)
```

### Migrating from 1.x

Replace `onReorder: (oldIndex, newIndex) { ... }` with `onMove: (move) { ... }` on both Wrap constructors and Grid. All indices count only movable items. Pass just those items to `move.applyTo(items)`. It updates a mutable list in place, including a fixed-length list.

If you update the list yourself, remove the item at `move.oldIndex` and insert it at `move.finalIndex`. Remove the old forward-index adjustment. For example, moving the first of three labels to the end gives `oldIndex == 0` and `finalIndex == 2`. The equivalent boundary in the original list is `move.insertionIndex == 3`. Use `ReorderMove.fromInsertionIndex` to convert a stored boundary into a move.

### Drag behavior

- **Pickup** checks `canDrag(index)` before showing a preview or calling `onReorderStart(index)`. A denied pickup emits no lifecycle callbacks.
- **Preview** checks `canMove(move)` before rearranging items. Every proposal uses the original pickup index. The drag copy keeps following the pointer across forbidden destinations. Both guards are synchronous and can run more than once.
- **Drop** checks both guards again before calling `onMove(move)`, then calls `onReorderEnd(move.finalIndex)`. A rejected, cancelled or unchanged drop restores the original order and reports the pickup index to `onReorderEnd` without calling `onMove`.
- **Placement** belongs to the slot. Put `GridPlacement` or `WrapItem` outside `ReorderableItem`. A final slot can span two columns while different items move through it. In a column Wrap, a child's flex weight travels with it.
- **Grid order** follows source order across rows in the current text direction. Automatic placement and explicit cells work together. Keep movable cells in reading order without overlap. Dense and column flows are unsupported for reordering.
- **Changes during a drag** can resize the preview. The overlay keeps the source width and its share of `padding`. Set `dragEnabled: false` to cancel and disable dragging. Changing keys, order or `dragMembership` also cancels. Use `dragMembership` when a visible item represents a changing group.
- **Drag copies** use the nearest root `Overlay`, provided by `MaterialApp` or `WidgetsApp`. The copy ignores input, focus and semantics. For children with global keys, external focus nodes or other unique resources, supply a `proxyBuilder` that builds an independent visual copy.

## Measurement and debugging

Grid exposes `RenderLayoutBox.resolvedPlacements` in source order after layout. Each `GridItemPlacement` includes the zero-based child index, one-based logical row and column, spans, the allocated `cellBounds` and the aligned child's `bounds`. Both rectangles use physical coordinates relative to the Grid, including in RTL. Wrap exposes `resolvedRuns`. These immutable snapshots change on live layout. Dry and intrinsic measurements leave them intact.

- **Gaps.** Use finite, nonnegative values for `spacing`, `runSpacing`, `gapBetween`, `columnGap` and `rowGap`. Negative values trigger a debug assertion and count as zero in release builds. A negative `gapBetween` result therefore removes spacing for just that pair in release. NaN and infinities are rejected in every build.
- **Parent constraints.** Grid fills a bounded width and takes its natural height by default, within the parent's constraints. Use `expandWidth` and `expandHeight` to change the fit. On an unbounded main axis, `layout.Expanded` and `layout.Spacer` can divide surplus space when a minimum extent exceeds the children's natural sizes and gaps.
- **Intrinsic size and baselines.** Flutter can ask for a size or text baseline before live layout. These dry measurements preserve the displayed layout. A `LayoutBuilder` can require live layout to answer. For a declared adaptive control, `expandedCross` and `compactCross` supply its cross-axis sizes when that axis is loose. Supply `dryBaseline` if the caller also needs its baseline. An unsupported dry query produces a debug diagnostic and falls back to the smallest permitted size or a null baseline.
- **Inspect geometry.** After layout, use a `GlobalKey` on the container and read its `layout.RenderLayoutBox` with `findRenderObject()`. `resolvedColumns` and `resolvedRows` expose grid track sizes. `overflowBounds` gives the local bounds including overflow. Later grid children paint on top and receive hits first where cells overlap. Set `clipBehavior: Clip.hardEdge` to clip painting to the container.
- **Scrolling and positioning.** Flex, Grid and Wrap lay out in-flow boxes in horizontal writing modes, including RTL. Use Flutter scroll views or slivers for scrolling and lazy lists, and `Stack` for independently positioned children.

Use Flutter keys on children that can reorder to preserve their state and focus. Full constructor signatures and defaults are in the [widget source](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout/lib/src/layout.dart).

### Measuring Flex performance

The [Flutter benchmark](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout/example/benchmark/flex_layout.dart) alternates wide and narrow constraints on mounted widgets. It includes text, fixed boxes, a responsive builder, both example toolbars and nested rows. Run each command separately from `packages/any_layout/example` and read the median microseconds per resize in the console.

```sh
fvm flutter run --release -d chrome -t benchmark/flex_layout.dart
fvm flutter run --release -d chrome --wasm -t benchmark/flex_layout.dart
```

The timer covers layout and any callbacks it triggers. It excludes initial widget construction and painting. The [benchmarks](https://github.com/andry-brill/any_flutter/tree/main/packages/any_layout_engine#benchmarks) for [any_layout_engine](https://pub.dev/packages/any_layout_engine) measure full solves on in-memory trees.

---

[Changelog](https://github.com/andry-brill/any_flutter/blob/main/packages/any_layout/CHANGELOG.md) · [Source](https://github.com/andry-brill/any_flutter/tree/main/packages/any_layout) · [Report an issue](https://github.com/andry-brill/any_flutter/issues) · [Full collection](https://github.com/andry-brill/any_flutter)
