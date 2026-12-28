# Changelog

## Unreleased

## 1.2.0

### Wrap alignment

- Added optional `overflowAlignment` to `Wrap`, `Wrap.columns`, `ReorderableWrap`
  and `ReorderableWrap.columns`. It accepts all six Flutter `WrapAlignment`
  values and overrides `alignment` for every run when multiple runs are visible.
  A single visible run or an omitted override keeps the existing alignment.
- Updated `any_layout_engine` to `^1.2.0` and added a **When wrapped** control
  to the account preview.

## 1.1.0

### Wrap alignment

- Added `alignment` and `runAlignment` to `Wrap`, `Wrap.columns`,
  `ReorderableWrap` and `ReorderableWrap.columns`. Both accept all six
  Flutter `WrapAlignment` values and default to `WrapAlignment.start`.
- Each run positions its children independently in LTR and RTL. Runs share
  extra height after wrapping. Alignment preserves custom gaps, weighted
  spans, overflow actions and the existing `crossAxisAlignment` defaults.
- Updated `any_layout_engine` to `^1.1.0`. The account preview now includes
  controls for chip and run alignment.

## 1.0.0

### Flex and adaptive sizing

- Added `Flex`, `Row` and `Column` with `Flexible`, `Expanded`, `Spacer` and per-child
  alignment. Use `gapBetween` to count one gap across consecutive spacers.
- Added `FlexItem` and `Shrinkable` with physical and axis-relative size bounds.
  With `FlexShrink.auto`, children first measure against the available line
  space. Siblings share any unused space. Adaptive thresholds can reserve room
  for expanded or compact content.
- Flex measures children during live layout, uses dry measurement for predictions
  and reuses matching layouts when resizing nested rows.

### Grid, Wrap and reordering

- Added `Grid` with named areas, spans and automatic placement. Read immutable
  cell and child bounds from `RenderLayoutBox.resolvedPlacements`.
- Added `Wrap` for content-sized runs and measured overflow actions. Hidden
  children retain state while leaving painting, hit testing, semantics and focus traversal.
- Added `Wrap.columns` with independent row weights, `Expanded` and `WrapItem`
  spans. Inspect visible placements through `RenderLayoutBox.resolvedRuns`.
- Added `ReorderableWrap`, `ReorderableWrap.columns` and `ReorderableGrid`.
  Use `ReorderableDragStartListener` on handles to move keyed `ReorderableItem`
  children in either text direction. Other children keep their slots.
