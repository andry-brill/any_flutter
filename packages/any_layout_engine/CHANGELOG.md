# Changelog

## Unreleased

## 2.0.0

### Flex sizing

- Added `FlexChild.remainingMin` for rows and columns. `RemainingMin.fixed`
  allocates the remaining minimum exactly. `RemainingMin.grow` offers the
  range up to the remaining maximum, which can be unbounded.
- Resolve ordinary siblings, margins and gaps before measuring participants.
  Each line shares its remaining space by `weight` within explicit size bounds.
- Added `FlexStyle.expandMain` to fill a bounded main axis while preserving
  the incoming minimum for these children. The default keeps content sizing.
- Benchmarked both `remainingMin` modes in a scrolling column and a mixed
  row. Run the benchmark with `--remaining-min` to isolate these cases.

## 1.2.0

### Wrap

- Added `WrapStyle.overflowAlignment` to override `justify` for every run
  when multiple runs are visible, including fixed-column rows and expanded
  layouts. A single visible run or an omitted override keeps `justify`.

## 1.1.0

### Wrap

- Added `WrapStyle.justify` for children within each run and
  `WrapStyle.alignContent` for runs within the container. Both support
  `start`, `end`, `center`, `spaceBetween`, `spaceAround` and `spaceEvenly`.
- Both options default to `start`, preserving existing layouts. Alignment
  respects RTL, custom gaps, weighted columns and visible overflow actions.

## 1.0.0

### Layout and measurement

- Added `computeLayout` for synchronous layout in pure Dart. Use `LayoutTree`
  to build trees or `LayoutHost` to integrate an existing render tree.
  `NodeStyle` describes dimensions, edges and placement.
- Added live, dry and intrinsic measurement. Preferred sizes are cached for
  one solve. A live solve can measure a leaf again under different constraints.
- `LayoutResult` exposes immutable parent-relative rectangles, overflow bounds,
  baselines and resolved tracks. Optional rounding snaps edges to device pixels.

### Flexbox, Grid and Wrap

- Flexbox supports grow, shrink, wrapping, gaps, alignment and first baselines.
  Auto-shrinking children receive a loose first offer and return unused space
  to siblings. Use `basis` or adaptive thresholds to control compact sizing.
- Nested Flex placement waits for the final allocation when percentage sizes
  or stretch depend on it.
- Grid supports explicit and implicit tracks, spans, named areas and dense
  auto-placement. Size tracks with percentages, fractional shares, intrinsic
  sizes, `minmax`, fit-content or repeats. `NodeLayout.placements` exposes
  each child's tracks, span, allocated area and aligned bounds.
- Horizontal Wrap supports bounded natural measurement, independent weighted
  rows, spans, custom gaps, RTL and measured overflow. Results include
  immutable run geometry and visibility.
- Flex and Wrap assertions identify invalid `gapBefore` values.

### Examples and verification

- Added a runnable example with geometry assertions, conformance fixtures
  and Flex and Grid benchmarks. Randomized results report five fixed seeds
  separately alongside published Taffy reference times.
