# Changelog

## Unreleased

- Give each `Shrinkable` a loose first offer based on the available line space, then redistribute space using the sizes children report. Use `Center(widthFactor: 1)` in a row or `Center(heightFactor: 1)` in a column for content-sized buttons.
- Measure Flex children during live layout, reserve dry measurement for predictions and reuse matching layouts when resizing nested rows.

## 1.0.0

### Added

- Added `ReorderableWrap`, `ReorderableWrap.columns` and `ReorderableGrid`. Use keyed `ReorderableItem` children and a `ReorderableDragStartListener` on each handle. Ordinary children keep their slots.
- Exposed immutable Grid cell and child bounds through `RenderLayoutBox.resolvedPlacements`. Drag targets use the current layout in both text directions.
- Added `Wrap` for content-sized runs and measured overflow actions. Hidden children retain state while leaving painting, hit testing, semantics and focus traversal.
- Added `Wrap.columns` with independent row weights, `Expanded` and `WrapItem` spans. Read visible placements from `RenderLayoutBox.resolvedRuns`.

### Initial implementation (0.1.0 draft)

Initial Flutter adapter for any_layout_engine 0.1.0 with Flex, Row, Column, Grid and placement metadata.

- `Flex`, `Row` and `Column` use the package's own `Flexible`, `Expanded` and `Spacer`. Migrate Flutter flex parents and these children together. `Flexible` and `Expanded` support the same size bounds and self alignment as `FlexItem`.
- Ordinary Flex supports `FlexItem(shrink: FlexShrink.auto)` and `Shrinkable`. Loose auto children return unused space during layout, and optional adaptive thresholds protect expanded presentations.
- Added `minCross`, `maxCross`, `minWidth`, `maxWidth`, `minHeight` and `maxHeight` to both `FlexItem` and `Shrinkable`. Physical and axis-relative bounds combine and apply during stretch.
- Replaced the draft weighted constructors with per-child settings. Use `gapBetween` on any Flex to count one gap across consecutive spacers.
