import 'dart:math' as math;

import 'model.dart';
import 'validation.dart';

part 'flex.dart';
part 'auto_shrink.dart';
part 'grid.dart';
part 'wrap.dart';

/// Solves [root] synchronously. Measurement caches are local to this solve.
/// Rounding snaps absolute border edges to device pixels at [pixelRatio].
LayoutResult computeLayout(
  LayoutHost host,
  Object root,
  LayoutInput input, {
  bool round = false,
  double pixelRatio = 1,
}) {
  if (!pixelRatio.isFinite || pixelRatio <= 0) throw ArgumentError.value(pixelRatio, 'pixelRatio');
  final frame = _Solver(host).solve(root, input, FlowDirection.ltr);
  final nodes = <Object, NodeLayout>{};
  double snap(double x) => round ? (x * pixelRatio).round() / pixelRatio : x;
  LayoutRect visit(_Frame f, double px, double py, double parentLeft, double parentTop, {bool visible = true}) {
    final ax = px + f.x, ay = py + f.y;
    final left = snap(ax), top = snap(ay);
    final rect = LayoutRect(left - parentLeft, top - parentTop, snap(ax + f.w) - left, snap(ay + f.h) - top);
    var x = 0.0, y = 0.0, right = rect.width, bottom = rect.height;
    for (final child in f.children) {
      final region = visit(child, ax, ay, left, top, visible: visible && child.visible);
      if (!child.visible) continue;
      x = math.min(x, region.x);
      y = math.min(y, region.y);
      right = math.max(right, region.right);
      bottom = math.max(bottom, region.bottom);
    }
    final overflow = LayoutRect(x, y, right - x, bottom - y);
    GridItemPlacement placement(int index, _Slot slot) {
      final x = ax + slot.x, y = ay + slot.y;
      return GridItemPlacement(
        index: index,
        row: slot.row! + 1,
        column: slot.col! + 1,
        rowSpan: slot.rows,
        columnSpan: slot.cols,
        bounds: nodes[slot.id]!.rect,
        cellBounds: LayoutRect(
          snap(x) - left,
          snap(y) - top,
          snap(x + slot.width) - snap(x),
          snap(y + slot.height) - snap(y),
        ),
      );
    }

    nodes[f.id] = NodeLayout(
      rect,
      f.offer,
      overflow,
      baseline: f.baseline,
      baselineChild: f.baselineChild,
      columns: f.columns,
      rows: f.rows,
      placements: f.slots.isEmpty ? const [] : [for (final (index, slot) in f.slots.indexed) placement(index, slot)],
      visible: visible,
      visibleCount: f.visibleCount,
      collapsible: f.collapsible,
      runs: f.runs.isEmpty ? const [] : [for (final run in f.runs) run.snapshot(nodes)],
    );
    if (x == 0 && y == 0 && right == rect.width && bottom == rect.height) return rect;
    return LayoutRect(rect.x + overflow.x, rect.y + overflow.y, overflow.width, overflow.height);
  }

  visit(frame, 0, 0, 0, 0);
  return LayoutResult(nodes);
}

class _Frame {
  _Frame(
    this.id,
    this.w,
    this.h,
    this.offer, {
    this.baseline,
    this.baselineChild,
    this.children = const [],
    this.columns = const [],
    this.rows = const [],
    this.slots = const [],
    this.runs = const [],
    this.visibleCount = 0,
    this.collapsible = false,
  });
  final Object? baselineChild;
  final Object id;
  final LayoutInput offer;
  double w, h, x = 0, y = 0;
  double? baseline;
  List<_Frame> children;
  final List<double> columns, rows;
  final List<_WrapRun> runs;
  final List<_Slot> slots;
  final int visibleCount;
  final bool collapsible;
  bool visible = true;
}

typedef _Sides = ({double left, double right, double top, double bottom});
_Sides _sides(Edges e, double? basis, FlowDirection dir) {
  if (identical(e, const Edges())) return (left: 0, right: 0, top: 0, bottom: 0);
  double v(Dimension d) => d.resolve(basis) ?? 0;
  return (
    left: v(dir == FlowDirection.ltr ? e.start : e.end),
    right: v(dir == FlowDirection.ltr ? e.end : e.start),
    top: v(e.top),
    bottom: v(e.bottom),
  );
}

double _sum(Iterable<double> values) => values.fold(0.0, (a, b) => a + b);
double _nonneg(double n) => math.max(0.0, n);
({double lead, double between}) _spacing(AlignmentMode align, double spare, int count) {
  if (count == 0) return (lead: 0, between: 0);
  return switch (align) {
    AlignmentMode.end => (lead: spare, between: 0),
    AlignmentMode.center => (lead: spare / 2, between: 0),
    AlignmentMode.spaceBetween when count > 1 => (lead: 0, between: _nonneg(spare) / (count - 1)),
    AlignmentMode.spaceEvenly when spare > 0 => (lead: spare / (count + 1), between: spare / (count + 1)),
    AlignmentMode.spaceAround when spare > 0 => (lead: spare / (2 * count), between: spare / count),
    AlignmentMode.spaceAround || AlignmentMode.spaceEvenly => (lead: spare / 2, between: 0),
    _ => (lead: 0, between: 0),
  };
}

AxisOffer _inner(
  AxisOffer outer,
  Dimension preferred,
  Dimension minimum,
  Dimension maximum,
  double inset,
  BoxSizing sizing,
) {
  if (inset == 0 &&
      (outer.exact != null || preferred.value == null && minimum.value == null && maximum.value == null)) {
    return outer;
  }
  double? content(Dimension d) {
    final n = d.resolve(outer.basis);
    return n == null ? null : _nonneg(n - (sizing == BoxSizing.borderBox ? inset : 0));
  }

  final minOuter = _nonneg(outer.min - inset), maxOuter = _nonneg(outer.max - inset);
  final lo = (content(minimum) ?? 0).clamp(minOuter, maxOuter);
  final hi = (content(maximum) ?? double.infinity).clamp(lo, maxOuter);
  final exact = outer.exact != null ? minOuter : content(preferred)?.clamp(lo, hi);
  return AxisOffer(min: exact ?? lo, max: exact ?? hi, basis: outer.basis, intrinsic: outer.intrinsic);
}

class _Solver {
  _Solver(this.host);
  final LayoutHost host;
  // A scalar prediction has no offsets or live host state to carry into placement.
  final _extents = <(Object, Object, FlowDirection, LayoutAxis, LayoutAxis?), double>{};
  final _sizes = <(Object, Object), Measurement>{};
  final _lastLive = <Object, (LayoutInput, Measurement)>{};
  Measurement measure(Object node, LayoutInput input) {
    if (input.query == QueryKind.dry) {
      if (input.preferredAxis != null) return host.measure(node, input); // Already cached by extent().
      return _sizes.putIfAbsent((node, input.key), () => host.measure(node, input));
    }
    final last = _lastLive[node];
    if (last != null && last.$1.key == input.key) return last.$2;
    final size = host.measure(node, input);
    _lastLive[node] = (input, size);
    return size;
  }

  double extent(Object node, LayoutInput input, FlowDirection dir, LayoutAxis axis, {LayoutAxis? ignorePreferredAxis}) {
    // An extent is just a preliminary dimension. Live and dry offers have
    // separate keys, and the final frame still solves the whole subtree.
    final key = (node, input.key, dir, axis, ignorePreferredAxis);
    final cached = _extents[key];
    if (cached != null) return cached;
    final f = solve(node, input, dir, requestedAxis: axis, ignorePreferredAxis: ignorePreferredAxis);
    return _extents[key] = axis == LayoutAxis.horizontal ? f.w : f.h;
  }

  _Frame solve(
    Object node,
    LayoutInput input,
    FlowDirection inherited, {
    LayoutAxis? requestedAxis,
    LayoutAxis? ignorePreferredAxis,
    bool naturalFlex = false,
  }) {
    final style = host.style(node);
    final container = host.containerStyle(node);
    final dir = container?.direction ?? inherited;
    final p = _sides(style.padding, input.x.basis, dir), b = _sides(style.border, input.x.basis, dir);
    final left = p.left + b.left, top = p.top + b.top;
    final dx = left + p.right + b.right, dy = top + p.bottom + b.bottom;
    var x = _inner(
      input.x,
      ignorePreferredAxis == LayoutAxis.horizontal ? auto : style.width,
      style.minWidth,
      style.maxWidth,
      dx,
      style.sizing,
    );
    var y = _inner(
      input.y,
      ignorePreferredAxis == LayoutAxis.vertical ? auto : style.height,
      style.minHeight,
      style.maxHeight,
      dy,
      style.sizing,
    );
    final ratio = style.aspectRatio;
    if (ratio != null && ratio > 0) {
      if (x.exact != null && y.exact == null) {
        y = AxisOffer.tight(y.constrain(x.exact! / ratio), basis: y.basis);
      } else if (y.exact != null && x.exact == null) {
        x = AxisOffer.tight(x.constrain(y.exact! * ratio), basis: x.basis);
      }
    }
    // A container may stop after sizing one axis. A live leaf still needs
    // a full layout request, even inside a perpendicular Flex.
    final preferred = container == null && input.query == QueryKind.live ? null : requestedAxis;
    final offer = LayoutInput(x: x, y: y, query: input.query, baseline: input.baseline, preferredAxis: preferred);
    if (requestedAxis != null && (requestedAxis == LayoutAxis.horizontal ? x : y).exact != null) {
      return _Frame(node, (x.exact ?? 0) + dx, (y.exact ?? 0) + dy, offer);
    }
    final _Frame f;
    switch (container) {
      case FlexStyle flex:
        f = _flex(this, node, flex, offer, requestedAxis, naturalFlex);
      case GridStyle grid:
        f = _grid(this, node, grid, offer, requestedAxis);
      case WrapStyle wrap:
        f = _wrap(this, node, wrap, offer);
      case null:
        final skip = input.query == QueryKind.dry && x.exact != null && y.exact != null && input.baseline == null;
        final m = skip ? Measurement(x.exact!, y.exact!) : measure(node, offer);
        if (!m.width.isFinite || !m.height.isFinite) throw StateError('Nonfinite leaf size for $node.');
        f = _Frame(node, x.constrain(m.width), y.constrain(m.height), offer, baseline: m.baseline);
    }
    f.w += dx;
    f.h += dy;
    if (f.baseline != null) f.baseline = f.baseline! + top;
    if (left != 0 || top != 0) {
      for (final c in f.children) {
        c.x += left;
        c.y += top;
      }
      for (final slot in f.slots) {
        slot.x += left;
        slot.y += top;
      }
    }
    return f;
  }
}
