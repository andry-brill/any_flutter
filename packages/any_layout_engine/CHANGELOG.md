# Changelog

## Unreleased

- Defer placement of nested Flex children when percentage sizes or stretch depend on the final allocation. Report randomized benchmarks separately for five fixed seeds.
- Measure initial and allocated Flex sizes in the requested mode through `LayoutHost`. A live solve may call a leaf more than once with different constraints.
- Give auto-shrinking children a loose first offer based on the available line space. Set `basis` to the full content size when a control should wait until allocation to select a compact presentation.
- Identify invalid `gapBefore` values in Flex and Wrap assertion messages
  even when the compiler omits the original expression.

## 1.0.0

### Added

- Added `NodeLayout.placements` with the resolved tracks, span, allocated area and aligned bounds of each Grid child.

- Added horizontal Wrap with bounded natural measurement, independent weighted rows, spans, custom gaps, RTL and measured overflow. Layout results include immutable run geometry and visibility.

### Initial implementation (0.1.0 draft)

Initial release of the pure Dart engine for in-flow Flexbox and Grid.

- Introduced `LayoutTree` for building trees and `LayoutHost` for integrating existing render trees. Leaves, Flex containers, and Grid containers share `NodeStyle` for box dimensions, edges, and child placement.
- Implemented Flexbox grow and shrink, wrapping, gaps, alignment, and first baselines. Use `FlexChild(shrink: FlexShrink.auto)` on ordinary Flex lines to share space, return unused extent to siblings, and optionally reserve declared expanded or compact sizes. This replaces the draft container-level weighted flag and child roles.
- Added Grid placement with explicit and implicit tracks, spans, named areas, and dense auto-placement. Track sizing supports percentages, fractional shares, intrinsic sizes, `minmax`, fit-content, and repeating patterns.
- Added synchronous live, dry, and intrinsic leaf measurements. Preferred-size queries are cached for one solve, so changes in content or constraints take effect on the next layout.
- `LayoutResult` exposes immutable parent-relative rectangles, overflow bounds, baselines, and resolved track sizes. Optional rounding snaps edges to device pixels.
- The runnable example checks expected geometry with assertions. The source checkout includes a standalone Flex and Grid benchmark that emits a Markdown table with published Taffy reference times.
