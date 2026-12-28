part of 'solver.dart';

class _WrapItem {
  _WrapItem(this.id, this.index, this.style, this.gap);
  final Object id;
  final int index;
  final WrapChild style;
  final double gap;
  double get weight => style.flex + (style.span - 1);
  late _Frame frame;
  double start = 0;
}

class _WrapRun {
  final items = <_WrapItem>[];
  int columns = 0;
  double weight = 0;
  double height = 0, ascent = 0;
  double get width => items.isEmpty ? 0 : items.last.start + items.last.frame.w;

  void add(_WrapItem item) {
    item.start = items.isEmpty ? 0 : width + item.gap;
    items.add(item);
  }

  void resolveHeight(AlignmentMode align) {
    var descent = 0.0;
    for (final item in items) {
      final frame = item.frame;
      height = math.max(height, frame.h);
      if (align == AlignmentMode.baseline) {
        final a = frame.baseline ?? frame.h;
        ascent = math.max(ascent, a);
        descent = math.max(descent, frame.h - a);
      }
    }
    height = math.max(height, ascent + descent);
  }

  LayoutRun snapshot(Map<Object, NodeLayout> nodes) {
    final placements = <RunPlacement>[];
    LayoutRect? bounds;
    for (final item in items) {
      final rect = nodes[item.id]!.rect;
      bounds = bounds?.union(rect) ?? rect;
      placements.add(RunPlacement(item.index, rect, span: item.style.span, isOverflow: item.style.isOverflow));
    }
    return LayoutRun(bounds!, placements);
  }
}

const _wrapTolerance = 1e-10;

_Frame _wrap(_Solver solver, Object id, WrapStyle style, LayoutInput input) {
  final gap = resolveGap(style.gap, 'gap'), runGap = resolveGap(style.runGap, 'runGap');
  final columns = style.columns, limit = style.maxRuns;
  if (columns != null && columns <= 0) throw ArgumentError.value(columns, 'columns');
  if (limit != null && (limit <= 0 || columns != null)) {
    throw ArgumentError('maxRuns requires a positive limit on a natural Wrap.');
  }
  final children = solver.host.children(id);
  final items = <_WrapItem>[];
  _WrapItem? action;
  for (var index = 0; index < children.length; index++) {
    final child = children[index], config = solver.host.style(child).wrap;
    if (config.span < 1 || config.span > (columns ?? 1)) throw ArgumentError.value(config.span, 'span');
    checkExtent(config.flex, 'flex', positive: true);
    if (columns == null && config.flex != 1) throw ArgumentError('Wrap weights require fixed columns.');
    if (columns != null && config.gapBefore != null) throw ArgumentError('Fixed columns require uniform spacing.');
    final item = _WrapItem(
      child,
      index,
      config,
      config.gapBefore == null ? gap : resolveGap(config.gapBefore!, 'gapBefore'),
    );
    if (config.isOverflow) {
      if (limit == null || index != children.length - 1) {
        throw ArgumentError('The overflow action must be the last child of a Wrap with maxRuns.');
      }
      action = item;
    } else {
      items.add(item);
    }
  }

  // Fixed rows can be grouped before measurement. Unoccupied columns still
  // reserve their default share without any additional child identities.
  final runs = <_WrapRun>[];
  if (columns != null) {
    for (final item in items) {
      if (runs.isEmpty || runs.last.columns + item.style.span > columns) {
        runs.add(_WrapRun()..weight = columns.toDouble());
      }
      final run = runs.last;
      run.columns += item.style.span;
      run.weight += item.style.flex - 1;
      run.items.add(item);
    }
  }

  double intrinsicWidth(IntrinsicSize type) {
    final offer = LayoutInput(
      x: AxisOffer(intrinsic: type),
      query: QueryKind.dry,
    );
    double extent(Object child) => solver.extent(child, offer, style.direction, LayoutAxis.horizontal);
    var result = 0.0;
    if (columns == null) {
      // The intrinsic query precedes line breaking. Measure all authored
      // children, including the action, and leave gaps to actual placement.
      for (final child in children) {
        final width = extent(child);
        result = type == IntrinsicSize.minContent ? math.max(result, width) : result + width;
      }
    } else {
      for (final run in runs) {
        var unit = 0.0;
        for (final item in run.items) {
          unit = math.max(unit, (extent(item.id) - gap * (item.style.span - 1)) / item.weight);
        }
        result = math.max(result, unit * run.weight + gap * (columns - 1));
      }
    }
    return result;
  }

  if (input.x.intrinsic != IntrinsicSize.none) {
    return _Frame(id, input.x.constrain(intrinsicWidth(input.x.intrinsic)), input.y.min, input);
  }
  var available = input.x.max;
  if (columns != null && available.isInfinite && items.isNotEmpty) {
    if (input.query == QueryKind.live) throw ArgumentError('Fixed-column Wrap requires bounded width.');
    available = intrinsicWidth(IntrinsicSize.maxContent);
  }
  final baseline = input.baseline ?? (style.align == AlignmentMode.baseline ? BaselineKind.alphabetic : null);
  _Frame measure(_WrapItem item, {double? width, double? height}) {
    final x = width == null ? AxisOffer(max: available, basis: input.x.exact) : AxisOffer.tight(width, basis: width);
    final y = height == null ? const AxisOffer() : AxisOffer.tight(height, basis: height);
    return solver.solve(item.id, LayoutInput(x: x, y: y, query: input.query, baseline: baseline), style.direction);
  }

  bool fits(_WrapRun run, _WrapItem item) =>
      run.items.isEmpty || run.width + item.gap + item.frame.w <= available + _wrapTolerance;
  void append(_WrapItem item) {
    if (runs.isEmpty || !fits(runs.last, item)) runs.add(_WrapRun());
    runs.last.add(item);
  }

  if (columns == null) {
    for (final item in items) {
      item.frame = measure(item);
      append(item);
    }
  } else {
    final budget = available - gap * (columns - 1);
    for (final run in runs) {
      var x = 0.0;
      for (final item in run.items) {
        item.start = x;
        item.frame = measure(item, width: _nonneg(budget * item.weight / run.weight + gap * (item.style.span - 1)));
        x += item.frame.w + gap;
      }
    }
  }

  final collapsible = limit != null && runs.length > limit;
  var visibleCount = items.length;
  if (action != null) {
    action.frame = measure(action);
    action.frame.visible = collapsible;
  }
  if (collapsible) {
    if (style.expanded) {
      if (action != null) append(action);
    } else {
      runs.length = limit;
      final last = runs.last;
      visibleCount = last.items.last.index + 1;
      if (action != null) {
        // Only the last retained run can lose items to the action.
        while (!fits(last, action)) {
          last.items.removeLast();
          visibleCount--;
        }
        last.add(action);
      }
      for (var i = visibleCount; i < items.length; i++) {
        items[i].frame.visible = false;
      }
    }
  }

  // Only the final visible items contribute to run sizes and free space.
  var naturalWidth = 0.0, naturalHeight = 0.0;
  for (final run in runs) {
    run.resolveHeight(style.align);
    naturalWidth = math.max(naturalWidth, run.width);
    if (run != runs.first) naturalHeight += runGap;
    naturalHeight += run.height;
  }
  final width = input.x.constrain(columns != null && runs.isNotEmpty ? available : naturalWidth);
  final height = input.y.constrain(naturalHeight);
  final justify = runs.length > 1 ? style.overflowAlignment ?? style.justify : style.justify;
  final runSpacing = _spacing(style.alignContent, _nonneg(height - naturalHeight), runs.length);
  var top = runSpacing.lead;
  Object? source;
  double? distance;
  for (final run in runs) {
    if (run != runs.first) top += runGap + runSpacing.between;
    final spacing = _spacing(justify, _nonneg(width - run.width), run.items.length);
    var shift = spacing.lead;
    for (final item in run.items) {
      if (style.align == AlignmentMode.stretch && item.frame.h != run.height) {
        item.frame = measure(item, width: item.frame.w, height: run.height);
      }
      final frame = item.frame;
      final start = item.start + shift;
      frame.x = style.direction == FlowDirection.ltr ? start : width - start - frame.w;
      shift += spacing.between;
      frame.y =
          top +
          (style.align == AlignmentMode.baseline
              ? run.ascent - (frame.baseline ?? frame.h)
              : _spacing(style.align, run.height - frame.h, 1).lead);
      if (source == null && frame.baseline != null) {
        source = item.id;
        distance = frame.y + frame.baseline!;
      }
    }
    top += run.height;
  }
  return _Frame(
    id,
    width,
    height,
    input,
    children: [for (final item in items) item.frame, if (action != null) action.frame],
    runs: runs,
    visibleCount: visibleCount,
    collapsible: collapsible,
    baseline: distance,
    baselineChild: source,
  );
}
