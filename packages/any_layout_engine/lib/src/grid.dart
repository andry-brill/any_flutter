part of 'solver.dart';

class _Slot {
  _Slot(this.id, this.style, this.col, this.row, this.cols, this.rows);
  final Object id;
  final NodeStyle style;
  int? col, row;
  int cols, rows;
  late double x, y, width, height;

  bool alignsToBaseline(GridStyle grid) => (style.cell.align ?? grid.alignItems) == AlignmentMode.baseline;

  // CSS Grid §11.6: prefer participants in the first occupied row, then use
  // logical column order. Overlapping items keep their source order.
  bool precedesForBaseline(_Slot other, GridStyle grid) {
    if (row != other.row) return row! < other.row!;
    final aligned = alignsToBaseline(grid);
    if (aligned != other.alignsToBaseline(grid)) return aligned;
    return col! < other.col!;
  }
}

class _Tracks {
  _Tracks(this.defs, this.collapse);
  final List<Track> defs;
  final Set<int> collapse;
  List<double> sizes = [], starts = [];
  double extent = 0;
  double span(int start, int count) => starts[start + count - 1] + sizes[start + count - 1] - starts[start];
}

bool _usesTrackPercentage(Track track) => switch (track.kind) {
  TrackKind.percent => true,
  TrackKind.fitContent => track.fitContentFraction != null,
  TrackKind.minmax => _usesTrackPercentage(track.minimum!) || _usesTrackPercentage(track.maximum!),
  TrackKind.smaller || TrackKind.larger => _usesTrackPercentage(track.first!) || _usesTrackPercentage(track.second!),
  _ => false,
};

double? _fixed(Track t, double? basis) {
  if (t.kind == TrackKind.smaller || t.kind == TrackKind.larger) {
    final a = _fixed(t.first!, basis), b = _fixed(t.second!, basis);
    if (a == null || b == null) return null;
    return t.kind == TrackKind.smaller ? math.min(a, b) : math.max(a, b);
  }
  return switch (t.kind) {
    TrackKind.fixed => t.value,
    TrackKind.percent when basis != null => t.value * basis,
    _ => null,
  };
}

double _breadth(Track t, double? basis, double min, double max, bool minimum) {
  if (t.kind == TrackKind.smaller || t.kind == TrackKind.larger) {
    final a = _breadth(t.first!, basis, min, max, minimum), b = _breadth(t.second!, basis, min, max, minimum);
    return t.kind == TrackKind.smaller ? math.min(a, b) : math.max(a, b);
  }
  return _fixed(t, basis) ??
      switch (t.kind) {
        TrackKind.maxContent => max,
        TrackKind.minContent => min,
        TrackKind.fitContent => math.min(max, switch (t.fitContentFraction) {
          null => t.value,
          final fraction => basis == null ? double.infinity : fraction * basis,
        }),
        _ => minimum ? min : max,
      };
}

_Tracks _expand(List<Track> source, double? size, double gap) {
  double breadth(Track t) {
    final max = _fixed(t.maximum ?? t, size), min = _fixed(t.minimum ?? t, size);
    return math.max(1, math.max(min ?? 0, max ?? 0));
  }

  final repeats = source.where((t) => t.kind == TrackKind.autoFill || t.kind == TrackKind.autoFit);
  if (repeats.length > 1) throw ArgumentError('Only one automatic repeat is allowed per axis.');
  var autoCount = 1;
  if (size != null && repeats.isNotEmpty) {
    final repeat = repeats.single;
    final other = [
      for (final t in source)
        if (t != repeat) ...(t.pattern.isEmpty ? [t] : [for (var j = 0; j < t.count; j++) ...t.pattern]),
    ];
    final available = size + gap - _sum(other.map((t) => breadth(t) + gap));
    autoCount = math.max(1, (available / _sum(repeat.pattern.map((t) => breadth(t) + gap))).floor());
  }
  final defs = <Track>[], collapse = <int>{};
  for (final t in source) {
    if (t.pattern.isEmpty) {
      defs.add(t);
      continue;
    }
    final count = t.kind == TrackKind.repeat ? t.count : autoCount;
    for (var j = 0; j < count; j++) {
      for (final p in t.pattern) {
        if (t.kind == TrackKind.autoFit) collapse.add(defs.length);
        defs.add(p);
      }
    }
  }
  return _Tracks(defs, collapse);
}

typedef _Area = ({int col, int row, int cols, int rows});
({int cols, int rows, Map<String, _Area> named}) _areas(List<String> lines) {
  final cells = [for (final line in lines) line.trim().split(RegExp(r'\s+'))];
  final width = cells.firstOrNull?.length ?? 0;
  final named = <String, _Area>{};
  for (var y = 0; y < cells.length; y++) {
    if (cells[y].length != width) throw ArgumentError('Named area rows must have equal lengths.');
    for (var x = 0; x < width; x++) {
      final name = cells[y][x];
      if (RegExp(r'^\.+$').hasMatch(name)) continue;
      final prev = named[name];
      if (prev == null) {
        named[name] = (col: x, row: y, cols: 1, rows: 1);
        continue;
      }
      final first = math.min(x, prev.col);
      named[name] = (
        col: first,
        row: prev.row,
        cols: math.max(x + 1, prev.col + prev.cols) - first,
        rows: y - prev.row + 1,
      );
    }
  }
  for (final e in named.entries) {
    final a = e.value;
    for (var y = a.row; y < a.row + a.rows; y++) {
      for (var x = a.col; x < a.col + a.cols; x++) {
        if (cells[y][x] != e.key) throw ArgumentError('Nonrectangular grid area ${e.key}');
      }
    }
  }
  return (cols: width, rows: cells.length, named: named);
}

_Area _namedPlacement(String name, Map<String, _Area> areas, int explicitColumns, int explicitRows) {
  final area = areas[name];
  if (area != null) return area;

  // CSS Grid §8.3: the name can also identify a line generated by a template area.
  // Both edges then use the same line, giving the item a one-track span.
  final isStart = name.endsWith('-start');
  if (isStart || name.endsWith('-end')) {
    final owner = areas[name.substring(0, name.lastIndexOf('-'))];
    if (owner != null) {
      final col = isStart ? owner.col : owner.col + owner.cols;
      final row = isStart ? owner.row : owner.row + owner.rows;
      return (col: col, row: row, cols: 1, rows: 1);
    }
  }
  // The explicit end line has zero-based index equal to the track count.
  // The next line is the first implicit line matching an unresolved name.
  return (col: explicitColumns + 1, row: explicitRows + 1, cols: 1, rows: 1);
}

List<_Slot> _place(_Solver solver, Object id, GridStyle s, _Tracks columns, _Tracks rows) {
  final areas = _areas(s.areas);
  void extend(_Tracks tracks, int length, Track implicit) {
    while (tracks.defs.length < length) {
      tracks.defs.add(implicit);
    }
  }

  extend(columns, areas.cols, s.autoColumns);
  extend(rows, areas.rows, s.autoRows);
  final explicitColumns = columns.defs.length, explicitRows = rows.defs.length;
  int? line(int? css, int count) => css == null
      ? null
      : css > 0
      ? css - 1
      : count + css + 1;
  final slots = <_Slot>[];
  int colMin = 0, rowMin = 0;
  for (final node in solver.host.children(id)) {
    final style = solver.host.style(node), c = style.cell;
    if (c.columnStart == 0 || c.rowStart == 0 || c.columnSpan < 1 || c.rowSpan < 1) {
      throw ArgumentError('Grid lines must be nonzero and spans positive.');
    }
    final name = c.area;
    final area = name == null ? null : _namedPlacement(name, areas.named, explicitColumns, explicitRows);
    final x = area?.col ?? line(c.columnStart, explicitColumns), y = area?.row ?? line(c.rowStart, explicitRows);
    slots.add(_Slot(node, style, x, y, area?.cols ?? c.columnSpan, area?.rows ?? c.rowSpan));
    colMin = math.min(colMin, x ?? 0);
    rowMin = math.min(rowMin, y ?? 0);
  }
  void prepend(_Tracks tracks, int count, Track implicit) {
    if (count == 0) return;
    final shifted = tracks.collapse.map((i) => i + count).toList();
    tracks.collapse
      ..clear()
      ..addAll(shifted);
    tracks.defs.insertAll(0, List.filled(count, implicit));
  }

  prepend(columns, -colMin, s.autoColumns);
  prepend(rows, -rowMin, s.autoRows);
  for (final slot in slots) {
    if (slot.col != null) slot.col = slot.col! - colMin;
    if (slot.row != null) slot.row = slot.row! - rowMin;
    extend(columns, (slot.col ?? 0) + slot.cols, s.autoColumns);
    extend(rows, (slot.row ?? 0) + slot.rows, s.autoRows);
  }
  final columnFlow = s.flow == GridFlow.column || s.flow == GridFlow.columnDense;
  final dense = s.flow == GridFlow.rowDense || s.flow == GridFlow.columnDense;
  final occupied = <(int, int)>{};
  int? major(_Slot i) => columnFlow ? i.col : i.row;
  int? minor(_Slot i) => columnFlow ? i.row : i.col;
  int minorSpan(_Slot i) => columnFlow ? i.rows : i.cols;
  int majorSpan(_Slot i) => columnFlow ? i.cols : i.rows;
  void reserve(_Slot i, int m, int n) {
    i.col = columnFlow ? m : n;
    i.row = columnFlow ? n : m;
    extend(columns, i.col! + i.cols, s.autoColumns);
    extend(rows, i.row! + i.rows, s.autoRows);
    for (var a = m; a < m + majorSpan(i); a++) {
      for (var b = n; b < n + minorSpan(i); b++) {
        occupied.add((a, b));
      }
    }
  }

  bool fits(_Slot i, int m, int n) {
    for (var a = m; a < m + majorSpan(i); a++) {
      for (var b = n; b < n + minorSpan(i); b++) {
        if (occupied.contains((a, b))) return false;
      }
    }
    return true;
  }

  for (final i in slots) {
    if (major(i) != null && minor(i) != null) reserve(i, major(i)!, minor(i)!);
  }
  final ends = <int, int>{};
  for (final i in slots) {
    if (major(i) == null || minor(i) != null) continue;
    final m = major(i)!;
    var n = dense ? 0 : ends[m] ?? 0;
    while (!fits(i, m, n)) {
      n++;
    }
    reserve(i, m, n);
    ends[m] = n + minorSpan(i);
  }
  var m = 0, n = 0;
  final minorCount = (columnFlow ? rows : columns).defs.length;
  for (final i in slots) {
    if (major(i) != null) continue;
    if (dense) {
      m = 0;
      n = 0;
    }
    final fixed = minor(i);
    if (fixed != null) {
      if (fixed < n) m++;
      n = fixed;
      while (!fits(i, m, n)) {
        m++;
      }
    } else {
      while (true) {
        if (n + minorSpan(i) > minorCount) {
          n = 0;
          m++;
        }
        if (fits(i, m, n)) break;
        n++;
      }
    }
    reserve(i, m, n);
  }
  for (final i in slots) {
    for (var x = i.col!; x < i.col! + i.cols; x++) {
      columns.collapse.remove(x);
    }
    for (var y = i.row!; y < i.row! + i.rows; y++) {
      rows.collapse.remove(y);
    }
  }
  return slots;
}

// CSS Grid §11.7.1. Freeze tracks whose base exceeds their share.
double _flexFraction(List<int> indices, List<Track> functions, List<double> base, double space) {
  final active = List.of(indices);
  while (active.isNotEmpty) {
    final fr = _nonneg(space) / math.max(1, _sum(active.map((j) => functions[j].value)));
    final frozen = active.where((j) => base[j] > fr * functions[j].value).toSet();
    if (frozen.isEmpty) return fr;
    space -= _sum(frozen.map((j) => base[j]));
    active.removeWhere(frozen.contains);
  }
  return 0;
}

class _GridPass {
  _GridPass(this.solver, this.s, this.input, this.columns, this.rows, this.items);
  final _Solver solver;
  final GridStyle s;
  final LayoutInput input;
  final _Tracks columns, rows;
  final List<_Slot> items;
  _Sides margin(_Slot i) =>
      _sides(i.style.margin, columns.starts.isEmpty ? null : columns.span(i.col!, i.cols), s.direction);
  final ascents = <int, double>{};
  double baselineInset(_Slot i, _Frame f) {
    if (!i.alignsToBaseline(s)) return 0;
    return _nonneg((ascents[i.row] ?? 0) - margin(i).top - (f.baseline ?? f.h));
  }

  _Frame measured(
    _Slot i,
    IntrinsicSize intrinsic,
    bool horizontal, {
    bool finalLayout = false,
    double? width,
    double? height,
  }) {
    final style = i.style, m = margin(i), cell = style.cell;
    AxisOffer axis(bool x, double? avail) {
      final d = x ? style.width : style.height;
      final align = x ? (cell.justify ?? s.justifyItems) : (cell.align ?? s.alignItems);
      final edges = style.margin;
      final hasAuto = x
          ? (edges.start.value == null || edges.end.value == null)
          : (edges.top.value == null || edges.bottom.value == null);
      final basis = avail; // Grid area establishes the containing block when resolved.
      final margins = x ? m.left + m.right : m.top + m.bottom;
      final func = horizontal == x ? intrinsic : IntrinsicSize.none;
      if (avail != null && d.resolve(basis) == null && align == AlignmentMode.stretch && !hasAuto) {
        final min = (x ? style.minWidth : style.minHeight).resolve(basis) ?? 0,
            max = (x ? style.maxWidth : style.maxHeight).resolve(basis) ?? double.infinity;
        return AxisOffer.tight(_nonneg(avail - margins).clamp(min, math.max(min, max)), basis: basis);
      }
      final limit = avail == null || d.resolve(basis) != null ? double.infinity : _nonneg(avail - margins);
      return AxisOffer(max: limit, basis: basis, intrinsic: func);
    }

    final x = axis(true, width), y = axis(false, height);
    final query = finalLayout ? input.query : QueryKind.dry;
    LayoutInput request(QueryKind q) => LayoutInput(
      x: x,
      y: y,
      query: q,
      baseline: input.baseline ?? (i.alignsToBaseline(s) ? BaselineKind.alphabetic : null),
    );
    try {
      return solver.solve(i.id, request(query), s.direction);
    } on UnsupportedMeasurement {
      if (input.query == QueryKind.dry || finalLayout) rethrow;
      return solver.solve(i.id, request(QueryKind.live), s.direction);
    }
  }

  void sizeAxis(bool horizontal, {double? percentBasis}) {
    final tracks = horizontal ? columns : rows, constraint = horizontal ? input.x : input.y;
    final align = horizontal ? s.justify : s.align, gap = horizontal ? s.columnGap : s.rowGap;
    final basis = percentBasis ?? constraint.exact;
    if (horizontal) columns.starts = [];
    final n = tracks.defs.length;
    if (!horizontal) {
      for (final i in items.where((i) => i.alignsToBaseline(s))) {
        final f = measured(i, IntrinsicSize.none, false, width: columns.span(i.col!, i.cols));
        ascents[i.row!] = math.max(ascents[i.row!] ?? 0, margin(i).top + (f.baseline ?? f.h));
      }
    }
    final mins = [
      for (final t in tracks.defs)
        t.minimum ?? (t.kind == TrackKind.fr || t.kind == TrackKind.fitContent ? const Track.auto() : t),
    ];
    final maxes = [for (final t in tracks.defs) t.maximum ?? t];
    final bases = [for (var j = 0; j < n; j++) tracks.collapse.contains(j) ? 0.0 : _fixed(mins[j], basis) ?? 0.0];
    final limits = [
      for (var j = 0; j < n; j++)
        tracks.collapse.contains(j) ? 0.0 : math.max(bases[j], _fixed(maxes[j], basis) ?? bases[j]),
    ];
    bool active(int j) => !tracks.collapse.contains(j);
    double gutters(int start, int span) {
      var visible = 0;
      for (var j = start; j < start + span; j++) {
        if (active(j)) visible++;
      }
      return math.max(0, visible - 1) * gap;
    }

    int start(_Slot i) => horizontal ? i.col! : i.row!;
    int span(_Slot i) => horizontal ? i.cols : i.rows;
    final ordered = List.of(items)..sort((a, b) => span(a).compareTo(span(b)));
    // Items of equal span contribute independently against the same starting bases.
    for (var k = 0; k < ordered.length;) {
      final length = span(ordered[k]), planned = List.of(bases), plannedLimits = List.of(limits);
      while (k < ordered.length && span(ordered[k]) == length) {
        final i = ordered[k++], a = start(i);
        final crossesFlex = length > 1 && maxes.getRange(a, a + length).any((t) => t.kind == TrackKind.fr);
        final eligible = [
          for (var j = a; j < a + length; j++)
            if (active(j) && (!crossesFlex || maxes[j].kind == TrackKind.fr) && _fixed(mins[j], basis) == null) j,
        ];
        final growable = [
          for (var j = a; j < a + length; j++)
            if (active(j) && (!crossesFlex || maxes[j].kind == TrackKind.fr) && _fixed(maxes[j], basis) == null) j,
        ];
        // With a definite track budget, fractional maxima resolve from the
        // remaining space. A fixed minimum needs no content contribution.
        if (eligible.isEmpty &&
            (growable.isEmpty || basis != null && growable.every((j) => maxes[j].kind == TrackKind.fr))) {
          continue;
        }
        final m = margin(i), width = horizontal ? null : columns.span(i.col!, i.cols);
        double contribution(IntrinsicSize intrinsic) {
          double? height;
          if (horizontal && i.style.aspectRatio != null) {
            final fixedRows = rows.defs.skip(i.row!).take(i.rows).map((t) => _fixed(t, input.y.exact));
            if (fixedRows.every((v) => v != null)) height = _sum(fixedRows.cast<double>()) + s.rowGap * (i.rows - 1);
          }
          final f = measured(i, intrinsic, horizontal, width: width, height: height);
          return horizontal ? f.w + m.left + m.right : f.h + m.top + m.bottom + baselineInset(i, f);
        }

        final min = contribution(IntrinsicSize.minContent);
        final max = contribution(IntrinsicSize.maxContent);
        final current = gutters(a, length) + _sum(bases.getRange(a, a + length));
        final ceiling = gutters(a, length) + _sum(limits.getRange(a, a + length));
        for (final j in eligible) {
          final specifiedMin = (horizontal ? i.style.minWidth : i.style.minHeight).resolve(basis);
          final desired = mins[j].kind == TrackKind.auto && specifiedMin != null
              ? specifiedMin + (horizontal ? m.left + m.right : m.top + m.bottom)
              : _breadth(mins[j], basis, min, max, true);
          // A multi-track span crossing flexible tracks has a zero automatic minimum.
          if (crossesFlex && mins[j].kind == TrackKind.auto && specifiedMin == null) continue;
          planned[j] = math.max(planned[j], bases[j] + _nonneg(desired - current) / eligible.length);
        }
        if (crossesFlex) {
          final available = max - ceiling + _sum(growable.map((j) => limits[j]));
          final unit = _flexFraction(growable, maxes, limits, available);
          for (final j in growable) {
            plannedLimits[j] = math.max(plannedLimits[j], unit * maxes[j].value);
          }
        } else {
          for (final j in growable) {
            final desired = _breadth(maxes[j], basis, min, max, false);
            plannedLimits[j] = math.max(plannedLimits[j], limits[j] + _nonneg(desired - ceiling) / growable.length);
          }
        }
      }
      for (var j = 0; j < n; j++) {
        bases[j] = planned[j];
        limits[j] = math.max(planned[j], plannedLimits[j]);
      }
    }
    final gutter = gutters(0, n);
    final flex = [
      for (var j = 0; j < n; j++)
        if (active(j) && maxes[j].kind == TrackKind.fr && maxes[j].value > 0) j,
    ];
    var natural = 0.0;
    var fraction = 0.0;
    for (final j in flex) {
      fraction = math.max(fraction, limits[j] / math.max(1, maxes[j].value));
    }
    for (var j = 0; j < n; j++) {
      natural += constraint.intrinsic == IntrinsicSize.minContent
          ? bases[j]
          : maxes[j].kind == TrackKind.fr
          ? math.max(bases[j], fraction * maxes[j].value)
          : limits[j];
    }
    final extent = percentBasis ?? constraint.constrain(natural + gutter);
    var remaining = _nonneg(extent - gutter - _sum(bases));
    final growing = [
      for (var j = 0; j < n; j++)
        if (maxes[j].kind != TrackKind.fr && bases[j] < limits[j]) j,
    ];
    while (remaining > 1e-9 && growing.isNotEmpty) {
      final share = remaining / growing.length;
      for (final j in growing) {
        final add = math.min(share, limits[j] - bases[j]);
        bases[j] += add;
        remaining -= add;
      }
      growing.removeWhere((j) => limits[j] - bases[j] < 1e-9);
    }
    final fr =
        constraint.exact == null &&
            percentBasis == null &&
            extent == natural + gutter &&
            constraint.intrinsic != IntrinsicSize.minContent
        ? fraction
        : _flexFraction(flex, maxes, bases, remaining + _sum(flex.map((j) => bases[j])));
    for (final j in flex) {
      bases[j] = math.max(bases[j], fr * maxes[j].value);
    }
    var free = extent - gutter - _sum(bases);
    if (free > 0 && align == AlignmentMode.stretch) {
      final autos = [
        for (var j = 0; j < n; j++)
          if (active(j) && maxes[j].kind == TrackKind.auto) j,
      ];
      for (final j in autos) {
        bases[j] += free / autos.length;
      }
      if (autos.isNotEmpty) free = 0;
    }
    final spacing = _spacing(align, free, n - tracks.collapse.length);
    var cursor = spacing.lead, seen = false;
    tracks.starts = [];
    for (var j = 0; j < n; j++) {
      if (active(j) && seen) cursor += gap + spacing.between;
      tracks.starts.add(cursor);
      cursor += bases[j];
      seen |= active(j);
    }
    tracks.sizes = bases;
    tracks.extent = extent;
  }
}

_Frame _grid(_Solver solver, Object id, GridStyle s, LayoutInput input, LayoutAxis? requestedAxis) {
  final columns = _expand(s.columns, input.x.exact, s.columnGap), rows = _expand(s.rows, input.y.exact, s.rowGap);
  final items = _place(solver, id, s, columns, rows);
  final pass = _GridPass(solver, s, input, columns, rows, items);
  void size(bool x) {
    pass.sizeAxis(x);
    final tracks = x ? columns : rows, offer = x ? input.x : input.y;
    if (offer.exact == null && tracks.defs.any(_usesTrackPercentage)) {
      pass.sizeAxis(x, percentBasis: tracks.extent);
    }
  }

  size(true);
  if (requestedAxis == LayoutAxis.horizontal) return _Frame(id, columns.extent, 0, input);
  size(false);
  if (requestedAxis == LayoutAxis.vertical) return _Frame(id, columns.extent, rows.extent, input);
  final children = <_Frame>[];
  _Slot? baselineSource;
  double? baseline;
  for (final i in items) {
    final w = columns.span(i.col!, i.cols), h = rows.span(i.row!, i.rows), c = i.style.cell;
    i.x = s.direction == FlowDirection.ltr ? columns.starts[i.col!] : columns.extent - columns.starts[i.col!] - w;
    i.y = rows.starts[i.row!];
    i.width = w;
    i.height = h;
    final f = pass.measured(i, IntrinsicSize.none, true, finalLayout: true, width: w, height: h);
    final m = pass.margin(i), edge = i.style.margin;
    double offset(double free, Dimension start, Dimension end, AlignmentMode align) {
      if (start.value == null || end.value == null) {
        return start.value == null ? _nonneg(free) / (end.value == null ? 2 : 1) : 0;
      }
      return _spacing(align, free, 1).lead;
    }

    final start =
        columns.starts[i.col!] +
        (s.direction == FlowDirection.ltr ? m.left : m.right) +
        offset(w - f.w - m.left - m.right, edge.start, edge.end, c.justify ?? s.justifyItems);
    f.x = s.direction == FlowDirection.ltr ? start : columns.extent - start - f.w;
    f.y =
        rows.starts[i.row!] +
        m.top +
        offset(h - f.h - m.top - m.bottom, edge.top, edge.bottom, c.align ?? s.alignItems) +
        pass.baselineInset(i, f);
    children.add(f);
    if (baselineSource == null || i.precedesForBaseline(baselineSource, s)) {
      baselineSource = i;
      // A host may omit an unrequested baseline. Synthesize the bottom edge
      // only when the child was asked and has no baseline of its own.
      final distance = f.baseline ?? (f.offer.baseline == null ? null : f.h);
      baseline = distance == null ? null : f.y + distance;
    }
  }
  return _Frame(
    id,
    columns.extent,
    rows.extent,
    input,
    children: children,
    slots: items,
    columns: columns.sizes,
    rows: rows.sizes,
    baselineChild: baselineSource?.id,
    baseline: baseline,
  );
}
