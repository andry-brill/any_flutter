import 'dart:math' as math;

import 'validation.dart';

/// Horizontal writing direction of the container.
enum FlowDirection { ltr, rtl }

enum LayoutAxis { horizontal, vertical }

enum Wrapping { none, wrap, reverse }

enum AlignmentMode { start, center, end, stretch, baseline, spaceBetween, spaceAround, spaceEvenly }

enum QueryKind { live, dry }

enum IntrinsicSize { none, minContent, maxContent }

enum BaselineKind { alphabetic, ideographic }

enum GridFlow { row, column, rowDense, columnDense }

/// A loose auto child may return unused space to the other items on its flex line.
abstract final class FlexShrink {
  static const double auto = double.infinity;
}

/// How a Flex child uses the main-axis minimum left by its siblings.
enum RemainingMin {
  /// Take exactly the remaining minimum.
  fixed,

  /// Use the remaining minimum as a floor and grow up to the remaining maximum.
  grow,
}

enum BoxSizing { borderBox, contentBox }

/// CSS length. Percentages are fractions of the definite containing dimension.
class Dimension {
  const Dimension.px(this.value) : fraction = false;
  const Dimension.percent(this.value) : fraction = true;
  const Dimension.auto() : value = null, fraction = false;
  final double? value;
  final bool fraction;
  double? resolve(double? basis) => value == null
      ? null
      : fraction
      ? (basis == null ? null : value! * basis)
      : value;
}

const auto = Dimension.auto();
const zero = Dimension.px(0);

/// Logical inline edges and physical top/bottom edges.
class Edges {
  const Edges({this.start = zero, this.end = zero, this.top = zero, this.bottom = zero});
  const Edges.all(Dimension size) : start = size, end = size, top = size, bottom = size;
  final Dimension start, end, top, bottom;
}

/// Declared main-axis metrics. Equality with [threshold] keeps the expanded mode.
class AdaptiveSize {
  const AdaptiveSize({required this.expanded, required this.compact, required this.threshold})
    : assert(
        compact >= 0 && compact <= threshold && threshold <= expanded && expanded < double.infinity,
        'Expected finite extents with 0 <= compact <= threshold <= expanded.',
      );
  final double expanded, compact, threshold;
}

/// Allocation parameters on a Flex child. The default is CSS 0 1 auto.
class FlexChild {
  const FlexChild({
    this.basis = auto,
    this.grow = 0,
    this.shrink = 1,
    this.align,
    this.remainingMin,
    this.weight = 1,
    this.adaptive,
    this.gapBefore,
    this.isSpacer = false,
    bool? looseAllocation,
  }) : looseAllocation = looseAllocation ?? shrink == FlexShrink.auto,
       assert(grow >= 0 && grow < double.infinity),
       assert(shrink >= 0),
       assert(weight > 0 && weight < double.infinity),
       assert(
         gapBefore == null || gapBefore >= 0 && gapBefore < double.infinity,
         'gapBefore must be finite and non-negative',
       );
  final Dimension basis;
  final double grow, shrink;

  /// Measure this item after ordinary siblings on its line, using the space
  /// left in the parent's main-axis constraints. Replaces basis, grow, shrink
  /// and loose allocation. Explicit size bounds still apply.
  final RemainingMin? remainingMin;

  /// Relative share among remaining-minimum items, or among auto peers during a shortage.
  final double weight;

  /// Numeric items default to exact allocation. Auto items default to a loose offer.
  final bool looseAllocation;

  /// Spacers do not form content endpoints for a custom [gapBefore].
  final bool isSpacer;
  final AlignmentMode? align;
  final AdaptiveSize? adaptive;

  /// Overrides the gap from the previous content child on the same line.
  final double? gapBefore;
}

/// A grid item's one-based CSS lines. Negative lines count from the explicit end.
class Cell {
  const Cell({
    this.columnStart,
    this.rowStart,
    this.columnSpan = 1,
    this.rowSpan = 1,
    this.area,
    this.justify,
    this.align,
  }) : assert(columnStart != 0 && rowStart != 0, 'Grid lines must be nonzero.'),
       assert(columnSpan > 0 && rowSpan > 0, 'Grid spans must be positive.');
  final int? columnStart, rowStart;
  final int columnSpan, rowSpan;
  final String? area;
  final AlignmentMode? justify, align;
}

sealed class ContainerStyle {
  const ContainerStyle(this.direction);
  final FlowDirection direction;
}

/// CSS Flex with optional per-child [FlexShrink.auto] feedback.
class FlexStyle extends ContainerStyle {
  const FlexStyle({
    this.axis = LayoutAxis.horizontal,
    this.expandMain = false,
    FlowDirection direction = FlowDirection.ltr,
    this.reverse = false,
    this.wrap = Wrapping.none,
    this.gap = 0,
    this.lineGap = 0,
    this.justify = AlignmentMode.start,
    this.align = AlignmentMode.stretch,
    this.alignContent = AlignmentMode.stretch,
  }) : assert(gap >= 0 && gap < double.infinity),
       assert(lineGap >= 0 && lineGap < double.infinity),
       super(direction);
  final LayoutAxis axis;

  /// Fill a bounded main axis while retaining the incoming minimum for
  /// [FlexChild.remainingMin]. Unbounded layouts still size to their content.
  final bool expandMain;

  final bool reverse;
  final Wrapping wrap;
  final double gap, lineGap;
  final AlignmentMode justify, align, alignContent;
}

/// Horizontal runs of loosely measured children or independently weighted rows.
///
/// [justify], [overflowAlignment] and [alignContent] distribute spare space
/// after wrapping. Each supports start, end, center, spaceBetween, spaceAround
/// and spaceEvenly.
class WrapStyle extends ContainerStyle {
  const WrapStyle({
    this.columns,
    this.gap = 0,
    this.runGap = 0,
    this.justify = AlignmentMode.start,
    this.overflowAlignment,
    AlignmentMode? align,
    this.alignContent = AlignmentMode.start,
    FlowDirection direction = FlowDirection.ltr,
    this.maxRuns,
    this.expanded = false,
  }) : assert(columns == null || columns > 0),
       assert(maxRuns == null || maxRuns > 0 && columns == null),
       assert(gap >= 0 && gap < double.infinity),
       assert(runGap >= 0 && runGap < double.infinity),
       assert(justify != AlignmentMode.stretch && justify != AlignmentMode.baseline),
       assert(overflowAlignment != AlignmentMode.stretch && overflowAlignment != AlignmentMode.baseline),
       assert(alignContent != AlignmentMode.stretch && alignContent != AlignmentMode.baseline),
       assert(
         align == null ||
             align == AlignmentMode.start ||
             align == AlignmentMode.end ||
             align == AlignmentMode.center ||
             align == AlignmentMode.stretch ||
             align == AlignmentMode.baseline,
       ),
       align = align ?? (columns == null ? AlignmentMode.start : AlignmentMode.center),
       super(direction);

  final int? columns, maxRuns;
  final double gap, runGap;

  /// Distributes extra width within each run from the logical start edge.
  final AlignmentMode justify;

  /// Overrides [justify] for every run when more than one run is visible.
  /// A Wrap collapsed to a single run still uses [justify].
  final AlignmentMode? overflowAlignment;

  /// Positions children vertically within a run. Defaults to start for
  /// natural runs and center for fixed columns.
  final AlignmentMode align;

  /// Distributes extra height among the visible runs, from top to bottom.
  final AlignmentMode alignContent;

  final bool expanded;
}

/// Placement in a Wrap. An overflow action must be the last child.
class WrapChild {
  const WrapChild({this.span = 1, this.flex = 1, this.gapBefore, this.isOverflow = false})
    : assert(span > 0),
      assert(flex > 0 && flex < double.infinity),
      assert(
        gapBefore == null || gapBefore >= 0 && gapBefore < double.infinity,
        'gapBefore must be finite and non-negative',
      );

  final int span;

  /// Weight of the first column. Each additional column has weight one.
  final double flex;
  final double? gapBefore;
  final bool isOverflow;
}

enum TrackKind {
  fixed,
  percent,
  fr,
  auto,
  minContent,
  maxContent,
  minmax,
  fitContent,
  repeat,
  autoFit,
  autoFill,
  smaller,
  larger,
}

/// A grid track sizing function or repeat expression.
class Track {
  const Track._(
    this.kind, {
    this.value = 0,
    this.minimum,
    this.maximum,
    this._first,
    this.second,
    this.fitContentFraction,
    this.pattern = const [],
    this.count = 1,
  }) : assert(value >= 0 && value < double.infinity, 'Track extent or weight must be finite and nonnegative.'),
       assert(fitContentFraction == null || fitContentFraction >= 0 && fitContentFraction < double.infinity);
  const Track.px(double extent) : this._(TrackKind.fixed, value: extent);

  /// A proportion of the grid's inner size on this axis. Use 0.5 for 50%.
  const Track.percent(double proportion) : this._(TrackKind.percent, value: proportion);

  /// A weight for sharing leftover space. With 1fr and 2fr, the shares are 1:2.
  const Track.fr(double weight) : this._(TrackKind.fr, value: weight);
  const Track.auto() : this._(TrackKind.auto);
  const Track.minContent() : this._(TrackKind.minContent);
  const Track.maxContent() : this._(TrackKind.maxContent);
  const Track.minmax(Track min, Track max) : this._(TrackKind.minmax, minimum: min, maximum: max);
  const Track.fitContent(double limit) : this._(TrackKind.fitContent, value: limit);
  const Track.fitContentPercent(double fraction) : this._(TrackKind.fitContent, fitContentFraction: fraction);

  /// Pointwise minimum of two inflexible breadths (local Grid fork extension).
  const Track.minTrack(Track a, Track b) : this._(TrackKind.smaller, first: a, second: b);

  /// Pointwise maximum of two inflexible breadths (local Grid fork extension).
  const Track.maxTrack(Track a, Track b) : this._(TrackKind.larger, first: a, second: b);

  factory Track.repeat(int count, List<Track> pattern) => Track._repeat(TrackKind.repeat, count, pattern);
  factory Track.autoFill(List<Track> pattern) => Track._repeat(TrackKind.autoFill, 1, pattern);
  factory Track.autoFit(List<Track> pattern) => Track._repeat(TrackKind.autoFit, 1, pattern);
  factory Track._repeat(TrackKind kind, int count, List<Track> pattern) {
    if (count < 1 || pattern.isEmpty || pattern.any((t) => t.pattern.isNotEmpty)) {
      throw ArgumentError('Expected a positive repeat and nonempty track pattern.');
    }
    return Track._(kind, count: count, pattern: List.unmodifiable(pattern));
  }
  bool get _simple => pattern.isEmpty && kind != TrackKind.minmax && kind != TrackKind.fitContent;
  final TrackKind kind;
  final double value;
  final Track? minimum, maximum, _first, second;

  /// The proportion supplied to [Track.fitContentPercent].
  final double? fitContentFraction;
  final List<Track> pattern;
  final int count;

  // Layout uses the scalar limit directly. Materialize the original public
  // operand only on inspection and preserve its identity for this track.
  static final _percentOperands = Expando<Track>();

  /// The first compound operand, or the percentage limit of a fit-content track.
  Track? get first {
    final fraction = fitContentFraction;
    return fraction == null ? _first : (_percentOperands[this] ??= Track.percent(fraction));
  }

  void _validate() {
    switch (kind) {
      case TrackKind.minmax:
        final min = minimum!, max = maximum!;
        if (min.kind == TrackKind.fr || !min._simple || !max._simple) {
          throw ArgumentError('Invalid minmax sizing function.');
        }
        min._validate();
        max._validate();
      case TrackKind.smaller || TrackKind.larger:
        final a = first!, b = second!;
        if (!a._simple || !b._simple || a.kind == TrackKind.fr || b.kind == TrackKind.fr) {
          throw ArgumentError('Expected two inflexible breadths.');
        }
        a._validate();
        b._validate();
      case TrackKind.repeat || TrackKind.autoFill || TrackKind.autoFit:
        for (final track in pattern) {
          track._validate();
        }
      case TrackKind.fixed || TrackKind.percent || TrackKind.fr || TrackKind.fitContent:
        checkExtent(fitContentFraction ?? value, kind.name);
      case TrackKind.auto || TrackKind.minContent || TrackKind.maxContent:
        break;
    }
  }
}

/// A rectangular CSS grid. Each string in [areas] is one whitespace-separated row.
class GridStyle extends ContainerStyle {
  GridStyle({
    List<Track> columns = const [],
    List<Track> rows = const [],
    this.autoColumns = const Track.auto(),
    this.autoRows = const Track.auto(),
    List<String> areas = const [],
    this.flow = GridFlow.row,
    FlowDirection direction = FlowDirection.ltr,
    double columnGap = 0,
    double rowGap = 0,
    this.justify = AlignmentMode.stretch,
    this.align = AlignmentMode.stretch,
    this.justifyItems = AlignmentMode.stretch,
    this.alignItems = AlignmentMode.stretch,
  }) : columns = List.unmodifiable(columns),
       rows = List.unmodifiable(rows),
       areas = List.unmodifiable(areas),
       columnGap = resolveGap(columnGap, 'columnGap'),
       rowGap = resolveGap(rowGap, 'rowGap'),
       super(direction) {
    if (autoColumns.pattern.isNotEmpty || autoRows.pattern.isNotEmpty) {
      throw ArgumentError('Implicit tracks take a single sizing function.');
    }
    autoColumns._validate();
    autoRows._validate();
    for (final track in this.columns.followedBy(this.rows)) {
      track._validate();
    }
  }
  final List<Track> columns, rows;
  final Track autoColumns, autoRows;
  final List<String> areas;
  final GridFlow flow;
  final double columnGap, rowGap;
  final AlignmentMode justify, align, justifyItems, alignItems;
}

/// A node's dimensions, spacing and placement in its parent.
/// With [BoxSizing.borderBox], width and height include padding and border.
class NodeStyle {
  const NodeStyle({
    this.width = auto,
    this.height = auto,
    this.minWidth = auto,
    this.maxWidth = auto,
    this.minHeight = auto,
    this.maxHeight = auto,
    this.padding = const Edges(),
    this.border = const Edges(),
    this.margin = const Edges(),
    this.sizing = BoxSizing.borderBox,
    this.aspectRatio,
    FlexChild? flex,
    WrapChild? wrap,
    Cell? cell,
  }) : flex = flex ?? const FlexChild(),
       wrap = wrap ?? const WrapChild(),
       cell = cell ?? const Cell();
  final Dimension width, height, minWidth, maxWidth, minHeight, maxHeight;
  final Edges padding, border, margin;
  final BoxSizing sizing;
  final double? aspectRatio;
  final FlexChild flex;
  final WrapChild wrap;
  final Cell cell;
}

/// Constraints and percentage basis for one axis. A finite maximum alone is loose.
class AxisOffer {
  const AxisOffer({this.min = 0, this.max = double.infinity, this.basis, this.intrinsic = IntrinsicSize.none})
    : assert(min >= 0 && max >= min);
  const AxisOffer.tight(double size, {double? basis}) : this(min: size, max: size, basis: basis);
  final double min, max;
  final double? basis;
  final IntrinsicSize intrinsic;
  double? get exact => min == max && max.isFinite ? max : null;
  double constrain(double n) => n.clamp(min, max);
  Object get key => (min, max, basis, intrinsic);
}

/// Both axes, measurement phase, and the optional requested first baseline.
class LayoutInput {
  const LayoutInput({
    this.x = const AxisOffer(),
    this.y = const AxisOffer(),
    this.query = QueryKind.live,
    this.baseline,
    this.preferredAxis,
  });
  LayoutInput.tight({required double width, required double height, this.query = QueryKind.live, this.baseline})
    : x = AxisOffer.tight(width, basis: width),
      y = AxisOffer.tight(height, basis: height),
      preferredAxis = null;
  final AxisOffer x, y;
  final QueryKind query;
  final BaselineKind? baseline;

  /// For a speculative size request, the only extent the engine will consume.
  /// A host that needs live layout to supply it may throw [UnsupportedMeasurement].
  final LayoutAxis? preferredAxis;
  Object get key => (x.key, y.key, query, baseline, preferredAxis);
}

/// The content box returned by a leaf. Baseline is relative to its top.
class Measurement {
  const Measurement(this.width, this.height, {this.baseline});
  final double width, height;
  final double? baseline;
}

/// Throw when a host cannot answer a particular speculative query.
class UnsupportedMeasurement extends UnsupportedError {
  UnsupportedMeasurement(super.message);
}

typedef MeasureLeaf = Measurement Function(LayoutInput input);

/// Low-level interface for a host that already owns its node identities.
abstract interface class LayoutHost {
  NodeStyle style(Object node);

  /// Returns the settings for laying out [node]'s children, or null for a leaf.
  ContainerStyle? containerStyle(Object node);
  List<Object> children(Object node);

  /// Measures a leaf under the supplied constraints. A Flex may measure a
  /// child more than once as space is allocated. Live measurements may lay
  /// out the child. Dry measurements must leave visible geometry untouched.
  Measurement measure(Object node, LayoutInput input);
}

/// An in-memory host. The returned identities are stable across solves.
class LayoutTree implements LayoutHost {
  static final _defaultGrid = GridStyle();
  final _owner = Object();

  _TreeNode? _node(Object id) => id is _TreeNode && identical(id.owner, _owner) ? id : null;

  /// Adds a measured or fixed leaf.
  Object leaf({NodeStyle style = const NodeStyle(), MeasureLeaf? measure}) =>
      _TreeNode(_owner, style, null, const [], measure);

  /// Adds a Grid. Omit [layout] to use the default [GridStyle].
  Object grid({NodeStyle style = const NodeStyle(), GridStyle? layout, required List<Object> children}) =>
      _TreeNode(_owner, style, layout ?? _defaultGrid, List.unmodifiable(children), null);

  /// Adds a Flex. Omit [layout] to use the default [FlexStyle].
  Object flex({
    NodeStyle style = const NodeStyle(),
    FlexStyle layout = const FlexStyle(),
    required List<Object> children,
  }) => _TreeNode(_owner, style, layout, List.unmodifiable(children), null);

  /// Adds a Wrap. Set [WrapStyle.columns] for fixed-column rows.
  Object wrap({
    NodeStyle style = const NodeStyle(),
    WrapStyle layout = const WrapStyle(),
    required List<Object> children,
  }) => _TreeNode(_owner, style, layout, List.unmodifiable(children), null);

  @override
  NodeStyle style(Object node) => _node(node)!.style;
  @override
  ContainerStyle? containerStyle(Object node) => _node(node)!.layout;
  @override
  List<Object> children(Object node) => _node(node)!.children;
  @override
  Measurement measure(Object node, LayoutInput input) => _node(node)?.measure?.call(input) ?? const Measurement(0, 0);
}

class _TreeNode {
  const _TreeNode(this.owner, this.style, this.layout, this.children, this.measure);
  final Object owner;
  final NodeStyle style;
  final ContainerStyle? layout;
  final List<Object> children;
  final MeasureLeaf? measure;
}

/// A parent-relative border box or overflow region in logical units.
class LayoutRect {
  const LayoutRect(this.x, this.y, this.width, this.height);
  final double x, y, width, height;
  double get right => x + width;
  double get bottom => y + height;
  LayoutRect union(LayoutRect other) {
    final left = math.min(x, other.x), top = math.min(y, other.y);
    return LayoutRect(left, top, math.max(right, other.right) - left, math.max(bottom, other.bottom) - top);
  }

  @override
  String toString() => '($x, $y, $width × $height)';
}

/// A visible child in source order, with bounds relative to its Wrap.
class RunPlacement {
  const RunPlacement(this.index, this.bounds, {this.span = 1, this.isOverflow = false});
  final int index, span;
  final LayoutRect bounds;
  final bool isOverflow;
}

/// One measured row and its visible placements in logical order.
class LayoutRun {
  LayoutRun(this.bounds, List<RunPlacement> children) : children = List.unmodifiable(children);
  final LayoutRect bounds;
  final List<RunPlacement> children;
}

/// A Grid child's logical tracks and physical rectangles relative to the Grid.
class GridItemPlacement {
  const GridItemPlacement({
    required this.index,
    required this.row,
    required this.column,
    required this.rowSpan,
    required this.columnSpan,
    required this.bounds,
    required this.cellBounds,
  });

  /// Zero-based index in the source children.
  final int index;

  /// One-based positions in the resolved tracks, including implicit tracks.
  final int row, column;
  final int rowSpan, columnSpan;

  /// Final border box after alignment and margins.
  final LayoutRect bounds;

  /// Allocated area before alignment, including gaps inside a span.
  final LayoutRect cellBounds;
}

/// Committed geometry, the final content offer and the local overflow bounds.
class NodeLayout {
  NodeLayout(
    this.rect,
    this.offer,
    this.overflow, {
    this.baseline,
    this.baselineChild,
    List<double> columns = const [],
    List<double> rows = const [],
    List<GridItemPlacement> placements = const [],
    List<LayoutRun> runs = const [],
    this.visible = true,
    this.visibleCount = 0,
    this.collapsible = false,
  }) : runs = runs.isEmpty ? const [] : List.unmodifiable(runs),
       placements = placements.isEmpty ? const [] : List.unmodifiable(placements),
       columns = columns.isEmpty ? const [] : List.unmodifiable(columns),
       rows = rows.isEmpty ? const [] : List.unmodifiable(rows);

  /// Direct child supplying the container's first baseline, when available.
  final Object? baselineChild;
  final LayoutRect rect, overflow;
  final LayoutInput offer;
  final double? baseline;
  final List<double> columns, rows;

  /// Resolved Grid children in source order. Empty for other layout kinds.
  final List<GridItemPlacement> placements;
  final List<LayoutRun> runs;
  final bool visible, collapsible;

  /// Visible Wrap children, excluding the optional overflow action.
  final int visibleCount;
}

/// Immutable snapshot independent of previous and subsequent solves.
class LayoutResult {
  LayoutResult(Map<Object, NodeLayout> nodes) : nodes = Map.unmodifiable(nodes);
  final Map<Object, NodeLayout> nodes;
  NodeLayout operator [](Object node) => nodes[node]!;
}
