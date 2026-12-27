part of 'core.dart';

// Arc length is only needed for paint effects. Polynomial corner pieces use
// adaptive Gauss integration. Native rails use their exact length.
class _CornerMeasure {
  final AnyResolvedCorner corner;
  final List<double> times = [0], distances = [0];
  _CornerMeasure(this.corner) {
    for (final s in corner.segments) {
      void visit(double a, double b, double length, int depth) {
        final mid = (a + b) / 2,
            left = _length(s, a, mid),
            right = _length(s, mid, b);
        if (depth < 14 && (left + right - length).abs() > 1e-7) {
          visit(a, mid, left, depth + 1);
          visit(mid, b, right, depth + 1);
        } else {
          times.add(s.from + (s.to - s.from) * b);
          distances.add(distances.last + left + right);
        }
      }

      visit(0, 1, _length(s, 0, 1), 0);
    }
  }
  static double _length(AnyCornerSegment s, double a, double b) {
    if (s.isLine) return (s.end - s.start).distance * (b - a);
    final m = (a + b) / 2,
        h = (b - a) / 2,
        x = h * .5384693101056831,
        y = h * .906179845938664;
    double speed(double u) => s.derivativeAt(u).distance;
    return h *
        (.5688888888888889 * speed(m) +
            .4786286704993665 * (speed(m - x) + speed(m + x)) +
            .2369268850561891 * (speed(m - y) + speed(m + y)));
  }

  double distance(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return distances.last;
    final i = times.indexWhere((v) => v >= t);
    if (times[i] == t) return distances[i];
    final s = corner._segmentAt(t);
    return distances[i - 1] +
        _length(s, (times[i - 1] - s.from) / (s.to - s.from),
            (t - s.from) / (s.to - s.from));
  }

  double at(double d) {
    if (d <= 0) return 0;
    if (d >= distances.last) return 1;
    int l = 0, h = distances.length - 1;
    while (h > l + 1) {
      final i = (l + h) >> 1;
      if (d < distances[i]) {
        h = i;
      } else {
        l = i;
      }
    }
    final s = corner._segmentAt(times[h]), w = s.to - s.from;
    final a = (times[l] - s.from) / w, b = (times[h] - s.from) / w;
    var low = a,
        high = b,
        u = a + (b - a) * (d - distances[l]) / (distances[h] - distances[l]);
    for (int i = 0; i < 30; i++) {
      final error = _length(s, a, u) - (d - distances[l]);
      if (error.abs() < 1e-7) break;
      if (error > 0) {
        high = u;
      } else {
        low = u;
      }
      final trial = u - error / s.derivativeAt(u).distance;
      u = trial > low && trial < high ? trial : (low + high) / 2;
    }
    return s.from + u * w;
  }
}

// A strip consists of a source and a corresponding pair of boundary ranges.
// Each cut is measured once. Corner parameters, including half-corner paint
// ownership, are shared even when the boundaries have different lengths.
sealed class _Section {
  final double low, high, length;
  const _Section(this.low, this.high, this.length);

  double param(double distance);
  double distanceAt(double t);
  Offset point(double t, int which);
  void emit(Path p, double a, double b, bool outside);
}

final class _SideSection extends _Section {
  final AnySegmentChain rail, outer, inner;
  _SideSection(this.rail, this.outer, this.inner) : super(0, 1, rail.length);

  @override
  double param(double distance) => distance <= 0
      ? 0
      : distance >= length
          ? 1
          : distance / length;

  @override
  double distanceAt(double t) => length * t;

  @override
  Offset point(double t, int which) {
    final s = which == 0
        ? rail
        : which == 1
            ? outer
            : inner;
    return s._point(s.length * t);
  }

  @override
  void emit(Path p, double a, double b, bool outside) {
    final s = outside ? outer : inner;
    s._slice(a * s.length, b * s.length).appendTo(p);
  }
}

final class _CornerSection extends _Section {
  final _CornerMeasure measure;
  final AnyResolvedCorner outer, inner;
  final double start;
  _CornerSection(this.measure, this.outer, this.inner, double low, double high)
      : start = measure.distance(low),
        super(low, high, measure.distance(high) - measure.distance(low));

  @override
  double param(double distance) => distance <= 0
      ? low
      : distance >= length
          ? high
          : measure.at(start + distance);

  @override
  double distanceAt(double t) => measure.distance(t) - start;

  @override
  Offset point(double t, int which) => (which == 0
          ? measure.corner
          : which == 1
              ? outer
              : inner)
      .pointAt(t);

  @override
  void emit(Path p, double a, double b, bool outside) =>
      (outside ? outer : inner).appendTo(p, from: a, to: b);
}

class _Track {
  final List<_Section> sections;
  final List<double> starts = [0];
  _Track(this.sections) {
    for (final s in sections) {
      starts.add(starts.last + s.length);
    }
  }
  double get length => starts.last;
  int index(double s) {
    for (int i = 1; i < starts.length; i++) {
      if (starts[i] > s) return i - 1;
    }
    return sections.length - 1;
  }

  Offset point(double s, int which) {
    if (s <= 0) return sections.first.point(sections.first.low, which);
    if (s >= length) return sections.last.point(sections.last.high, which);
    final i = index(s), part = sections[i];
    return part.point(part.param(s - starts[i]), which);
  }

  AnySideFrame frame(double s, double gap, bool isStart,
      [double overhang = 0]) {
    return AnySideFrame._(
        point(s, 1), point(s, 2), directionAt(s), gap, overhang, isStart);
  }

  Offset directionAt(double s) {
    final delta = math.min(.001, length / 4);
    return geometryUnit(point(s + delta, 0) - point(s - delta, 0));
  }

  void append(Path path, double lo, double hi, bool outside) {
    for (int k = 0; k < sections.length; k++) {
      final i = outside ? k : sections.length - 1 - k;
      final part = sections[i], a = starts[i], b = starts[i + 1];
      if (b < lo || a > hi || part.length > 0 && (b == lo || a == hi)) continue;
      final from = lo <= a ? part.low : part.param(lo - a),
          to = hi >= b ? part.high : part.param(hi - a);
      part.emit(path, outside ? from : to, outside ? to : from, outside);
    }
  }
}

// A shifted sharp vertex can trim or extend the supporting curve. Match
// distances by their common normal on the overlapping part. Extra material
// at either end belongs to the first/last visible interval at that vertex.
Iterable<_Section> _matchedSections(_Span s, _Span x, _Span y) sync* {
  (double, double) projection(_Span rail) {
    if (s.length == 0 || rail.length == 0) return (0, 1);
    if (s.k == 0 && rail.k == 0 && geometryDot(s.t, rail.t) > 1 - 1e-10) {
      return (rail.parameter(s.a), rail.parameter(s.b));
    }
    if (s.k * rail.k > 0 &&
        (s.center - rail.center).distance < 1e-6 * math.max(1.0, s.radius)) {
      final scale = s.sweep / rail.sweep;
      final mid = rail.parameter(s.at(.5));
      if (mid + scale / 2 > 0 && mid - scale / 2 < 1) {
        return (mid - scale / 2, mid + scale / 2);
      }
    }
    return (0, 1);
  }

  final a = projection(x), b = projection(y);
  double map((double, double) v, double u) =>
      (v.$1 + u * (v.$2 - v.$1)).clamp(0.0, 1.0);
  final knots = <double>{0, 1};
  for (final v in [a, b]) {
    if (v.$2 <= v.$1) continue;
    for (final t in [0.0, 1.0]) {
      final u = (t - v.$1) / (v.$2 - v.$1);
      if (u > 1e-9 && u < 1 - 1e-9) knots.add(u);
    }
  }
  final cuts = knots.toList()..sort();
  var prev = 0.0, px = 0.0, py = 0.0;
  for (int i = 0; i <= cuts.length; i++) {
    final u = i == cuts.length ? 1.0 : cuts[i];
    final vx = i == cuts.length ? 1.0 : map(a, u),
        vy = i == cuts.length ? 1.0 : map(b, u);
    if (u > prev || vx - px > 1e-9 || vy - py > 1e-9) {
      yield _SideSection(
          AnySegmentChain._([s.slice(prev, u)]),
          AnySegmentChain._([x.slice(px, vx)]),
          AnySegmentChain._([y.slice(py, vy)]));
    }
    prev = u;
    px = vx;
    py = vy;
  }
}

class _Gap {
  final double start, end;
  // Preserve the two exposed ends independently when cuts overlap.
  final AnySideEnd before, after;
  final AnyMarker? marker;
  const _Gap(this.start, this.end, this.before, this.after, [this.marker]);
}

class _IntervalPaint {
  final AnyContour c;
  _IntervalPaint(this.c);
  late final measures =
      List.generate(c.count, (i) => _CornerMeasure(c.shapeCorners[i]));
  late final tracks = List.generate(c.count, _track);
  AnySegmentChain _rail(List<AnyResolvedCorner> corners, int i) =>
      c._curved?.rail(corners, i) ??
      AnySegmentChain._(
          [_Span.line(corners[i].end, corners[c._wrap(i + 1)].start)]);

  List<int>? _matches(AnySegmentChain source, AnySegmentChain target) {
    final result = <int>[];
    int j = 0;
    for (final s in source._parts) {
      bool match(_Span p) => s.k == 0
          ? p.k == 0 && geometryDot(s.t, p.t) > .999999
          : p.k * s.k > 0 &&
              (s.center - p.center).distance < 1e-6 * math.max(1.0, s.radius);
      while (j < target.pieceCount && !match(target._parts[j])) {
        j++;
      }
      if (j == target.pieceCount) return null;
      result.add(j++);
    }
    return result;
  }

  _Track _track(int i) {
    final j = c._wrap(i + 1), k = c._wrap(i - 1);
    final a = c.outerCorners, b = c.innerCorners;
    final s = _rail(c.shapeCorners, i), x = _rail(a, i), y = _rail(b, i);
    final sections = <_Section>[
      _CornerSection(measures[i], a[i], b[i], c.sides[k].width > 0 ? 0.5 : 0, 1)
    ];
    // An extended outside corner can add a connector on just one rail.
    // Preserve the corresponding arc on each side of that connector.
    final xs = _matches(s, x), ys = _matches(s, y);
    if (xs == null || ys == null) {
      sections.add(_SideSection(s, x, y));
    } else {
      int xi = 0, yi = 0;
      for (int m = 0; m <= s.pieceCount; m++) {
        final a = m == s.pieceCount ? x.pieceCount : xs[m];
        final b = m == s.pieceCount ? y.pieceCount : ys[m];
        if (xi < a || yi < b) {
          final pos = m == s.pieceCount ? s.end : s._parts[m].a;
          sections.add(_SideSection(
              AnySegmentChain._([_Span.line(pos, pos)]),
              x._slice(x._starts[xi], x._starts[a]),
              y._slice(y._starts[yi], y._starts[b])));
        }
        if (m < s.pieceCount) {
          sections
              .addAll(_matchedSections(s._parts[m], x._parts[a], y._parts[b]));
        }
        xi = a + 1;
        yi = b + 1;
      }
    }
    sections.add(_CornerSection(
        measures[j], a[j], b[j], 0, c.sides[j].width > 0 ? 0.5 : 1));
    return _Track(sections);
  }

  late final groups = List.generate(c.count, (i) => c._points[i].boxEdge?.edge);
  late final gaps = List.generate(c.count, (_) => <_Gap>[]);
  final overlays = <(AnyFill, Path)>[];
  late final areas = c._sideAreas();
  bool _same(int a, int b) => groups[a] != null && groups[a] == groups[b];

  // Each box profile is one logical side, including any intermediate bends.
  void _cuts(int first, int last) {
    final info = c._points[first].boxEdge, side = c.sides[first];
    final start = side.start, end = side.end;
    if (start == null && end == null && (info == null || info.breaks.isEmpty)) {
      return;
    }
    final base = <double>[0];
    for (int i = first; i <= last; i++) {
      base.add(base.last + tracks[i].length);
    }
    final raw = <_Gap>[
      if (start != null && start.trim > 0) _Gap(0, start.trim, start, start),
      if (end != null && end.trim > 0)
        _Gap(base.last - end.trim, base.last, end, end),
    ];
    if (info != null) {
      for (final b in info.breaks) {
        final horizontal = b.axis == Axis.horizontal;
        if (horizontal != info.edge.isOdd || b.length == 0) continue;
        final rect = info.bounds;
        final target = horizontal
            ? rect.top + b.position * rect.height
            : rect.left + b.position * rect.width;
        final expected =
            base.last * (info.edge < 2 ? b.position : 1 - b.position);
        double? intersection(double cut) {
          double? best;
          for (int i = first; i <= last; i++) {
            final track = tracks[i];
            for (int j = 0; j < track.sections.length; j++) {
              final s = track.sections[j];
              if (s.length == 0) continue;
              for (final t in geometryRoots((u) {
                final p = s.point(s.low + (s.high - s.low) * u, 0);
                return (horizontal ? p.dy : p.dx) - cut;
              }, count: 32)) {
                final d = base[i - first] +
                    track.starts[j] +
                    s.distanceAt(s.low + (s.high - s.low) * t);
                if (best == null ||
                    (d - expected).abs() < (best - expected).abs()) {
                  best = d;
                }
              }
            }
          }
          if (best != null) return best;
          // A gap can run past either end of an edge. Project that limit
          // onto the corresponding corner split in traversal order.
          double axis(Offset p) => horizontal ? p.dy : p.dx;
          final start = axis(tracks[first].point(0, 0));
          final finish = axis(tracks[last].point(tracks[last].length, 0));
          if (start < finish) {
            if (cut <= start) return 0;
            if (cut >= finish) return base.last;
          } else if (start > finish) {
            if (cut >= start) return 0;
            if (cut <= finish) return base.last;
          }
          return null;
        }

        final a = intersection(target - b.length / 2),
            z = intersection(target + b.length / 2);
        if (a != null && z != null) {
          final ends = b.ends;
          raw.add(_Gap(math.min(a, z), math.max(a, z), ends, ends, b.marker));
        }
      }
    }
    raw.sort((a, b) => a.start.compareTo(b.start));
    final merged = <_Gap>[];
    for (final g in raw) {
      final lo = math.max(0.0, g.start), hi = math.min(base.last, g.end);
      if (hi <= lo) continue;
      if (merged.isNotEmpty && lo <= merged.last.end) {
        final old = merged.removeLast();
        merged.add(_Gap(old.start, math.max(hi, old.end), old.before,
            hi > old.end ? g.after : old.after, old.marker ?? g.marker));
      } else {
        merged.add(_Gap(lo, hi, g.before, g.after, g.marker));
      }
    }
    for (final g in merged) {
      final mid = (g.start + g.end) / 2;
      for (int i = first; i <= last; i++) {
        final a = base[i - first], b = base[i - first + 1];
        if (g.end <= a || g.start >= b) continue;
        gaps[i].add(_Gap(g.start - a, g.end - a, g.before, g.after));
        final marker = g.marker;
        if (marker != null && mid >= a && mid < b && c.sides[i].width > 0) {
          _marker(
              i,
              tracks[i].frame(mid - a, g.end - g.start, false, marker.overhang),
              marker);
        }
      }
    }
  }

  void _pointMarker(int i, AnyMarker marker) {
    final j = c._wrap(i - 1), prev = c.sides[j], side = c.sides[i];
    final joint = c.frames[i];
    var tangent = c.shapeCorners[i].tangentAt(.5);
    if (tangent == Offset.zero) {
      tangent = geometryUnit(joint.nextRay - joint.previousRay);
      if (tangent == Offset.zero) tangent = joint.nextRay;
    }
    // The point stays at the original paint split, even with unequal trims.
    // Generated vertices inside a profile have no trims of their own.
    final gap =
        _same(j, i) ? 0.0 : (prev.end?.trim ?? 0.0) + (side.start?.trim ?? 0.0);
    final frame = AnySideFrame._(c.outerCorners[i].pointAt(.5),
        c.innerCorners[i].pointAt(.5), tangent, gap, marker.overhang, false);
    _marker(i, frame, marker, previous: j);
  }

  void _marker(int i, AnySideFrame f, AnyMarker marker, {int? previous}) {
    assert(diagnostics.record(diagnostics.GeometryWork.marker));
    final side = c.sides[i];
    final fill = marker.fill ??
        (previous != null && (!side.hasFill || side.width == 0)
            ? c.sides[previous]
            : side);
    if (!fill.hasFill || f.width == 0 && marker.overhang == 0) return;
    var path = marker.buildPath(f);
    if (marker.overhang == 0) {
      final clip = previous == null
          ? areas[i]
          : _combinePaths(PathOperation.union, areas[previous], areas[i]);
      path = _combinePaths(PathOperation.intersect, path, clip);
    } else if (marker.requiresOverhangClip) {
      // Bound custom art across the border while allowing it to extend
      // along the tangent. The built-in slashes already use this height.
      final h = f.width / 2 + marker.overhang;
      final bounds = path.getBounds();
      final reach = (bounds.center - f.center).distance +
          bounds.width +
          bounds.height +
          h;
      final clip = Path()
        ..addPolygon([
          f.at(-reach, -h),
          f.at(reach, -h),
          f.at(reach, h),
          f.at(-reach, h)
        ], true);
      path = _combinePaths(PathOperation.intersect, path, clip);
    }
    overlays.add((fill, path));
  }

  bool _sameRun(int i, int j) {
    final s = c.sides[i], t = c.sides[j], a = s.dash, b = t.dash;
    return s.width > 0 &&
        t.width > 0 &&
        a != null &&
        b != null &&
        (a.flow == AnyDashFlow.continuous || _same(i, j)) &&
        a._samePattern(b);
  }

  bool _continuous(int i, int j) {
    // Separately fitted corners still have a shared painted join.
    final s = c.sides[i], t = c.sides[j];
    if (s.dash?.flow.usesPhase == false && t.dash?.flow.usesPhase == false) {
      return s.width > 0 && t.width > 0;
    }
    return _sameRun(i, j);
  }

  List<List<(double, double)>> _ranges() {
    final all = List.generate(c.count, (_) => <(double, double)>[]);
    // A run crossing index zero starts after the previous discontinuity.
    // A wholly continuous contour starts at vertex zero.
    int first = 0;
    while (first < c.count && _sameRun(c._wrap(first - 1), first)) {
      first++;
    }
    final limit = first + c.count;
    while (first < limit) {
      final i = c._wrap(first), side = c.sides[i], dash = side.dash;
      if (side.width == 0 || dash == null) {
        if (side.width > 0) all[i].add((0.0, tracks[i].length));
        first++;
        continue;
      }

      // A box profile can have many tracks on the same authored edge.
      int last = first;
      var length = tracks[i].length, width = side.width;
      while (last + 1 < limit && _sameRun(c._wrap(last), c._wrap(last + 1))) {
        last++;
        final j = c._wrap(last);
        length += tracks[j].length;
        width = math.max(width, c.sides[j].width);
      }

      // Split increasing intervals once at each track boundary. Keep exact
      // endpoints so _roundRuns recognizes joins through changes of fill.
      int track = first;
      double base = 0;
      void paint(double lo, double hi) {
        while (track <= last) {
          final j = c._wrap(track), span = tracks[j].length;
          final end = base + span;
          if (lo < end && hi > base) {
            all[j].add(
                (lo <= base ? 0 : lo - base, hi >= end ? span : hi - base));
          }
          if (hi < end) break;
          base = end;
          track++;
        }
      }

      final layout = dash.flow.usesPhase
          ? _PeriodicDashLayout(dash, length, width)
          : _CornerDashLayout(dash, length, width);
      layout.emit(tracks[i].sections.first.length,
          tracks[c._wrap(last)].sections.last.length, paint);
      first = last + 1;
    }
    return all;
  }

  // Round caps can reach the next side, even when that side has no dash
  // body of its own. Collect them before resolving per-side gaps and fills.
  late final _roundPaths = List.generate(c.count, (_) => Path());
  late final _clippedCaps = List<List<_Span>?>.filled(c.count, null);
  late final _splits = List.generate(c.count, (i) {
    final t = tracks[i];
    return _Span.line(t.point(0, 1), t.point(0, 2));
  });

  // Equal-width concentric fillets keep a round end between the two rails.
  // Sharp, reversed or nonconcentric corners still need a band clip.
  late final _concentric = List.generate(c.count, (i) {
    final outer = c.outerCorners[i], inner = c.innerCorners[i];
    final a = outer.center, b = inner.center;
    final r = outer.circleRadius, s = inner.circleRadius;
    if (a == null || b == null || r == null || s == null) return false;
    final prev = c.sides[c._wrap(i - 1)], side = c.sides[i];
    return prev.width == side.width &&
        prev.align == side.align &&
        (a - b).distance < 1e-7 &&
        ((r - s) * c.frames[i].convexity - side.width).abs() < 1e-7;
  });

  bool _directCaps(int i) =>
      c._simpleSidePartition() && _concentric[i] && _concentric[c._wrap(i + 1)];

  // _meet works on infinite supporting curves. Only follow the pattern
  // across a finite paint split that the cap actually reaches.
  bool _reaches(_Span arc, _Span split) {
    final nearest = split.at(split.parameter(arc.center).clamp(0.0, 1.0));
    return (nearest - arc.center).distanceSquared <= arc.radius * arc.radius;
  }

  // A sharp or folded join can cut a cap along a curve or through several
  // pieces of material. Give each reachable side a copy to clip against its
  // own disjoint area. Never cross a pattern restart or a skipped edge.
  void _clipCap(_Span arc, int i, bool start) {
    for (int step = 0; step < c.count; step++) {
      (_clippedCaps[i] ??= []).add(arc);
      final j = c._wrap(i + (start ? -1 : 1));
      if (!_continuous(i, j) || !_reaches(arc, _splits[start ? i : j])) break;
      i = j;
    }
  }

  Path _withClippedCaps(Path body, Path area, List<_Span> arcs) {
    Path join({required bool flatten}) {
      final caps = Path();
      for (final arc in arcs) {
        caps.moveTo(arc.a.dx, arc.a.dy);
        if (flatten) {
          // Chord sagitta <= radius * angle^2 / 8. Match the corner
          // tolerance, including its relative bound at very large scales.
          final tolerance = math.max(.001, arc.radius * 1e-7);
          final n = (arc.sweep.abs() * math.sqrt(arc.radius / (8 * tolerance)))
              .ceil();
          for (int k = 1; k <= n; k++) {
            final p = arc.at(k / n);
            caps.lineTo(p.dx, p.dy);
          }
        } else {
          arc.append(caps);
        }
        caps.close();
      }
      final ends = _combinePaths(PathOperation.intersect, caps, area);
      final result = _combinePaths(PathOperation.union, body, ends);
      // CanvasKit defers PathOps until the result is read.
      if (kIsWeb) result.getBounds();
      return result;
    }

    try {
      return join(flatten: false);
    } catch (error) {
      // A conic tangent to a short rail can fail even after operand
      // normalization. CanvasKit reports a binding error for a null path.
      if (!kIsWeb && error is! StateError) rethrow;
      return join(flatten: true);
    }
  }

  void _roundCap(Path path, _Span arc, int i, bool start) {
    // Each split replaces a subarc by its chord. The next owner gets the
    // omitted arc closed by the same chord, with no overlap or extra cap.
    // Short profile pieces can take several splits, including across index 0.
    var owner = i;
    var current = path;
    var piece = arc;
    for (int step = 0; step < c.count; step++) {
      if (!_directCaps(owner)) {
        current.lineTo(piece.b.dx, piece.b.dy);
        _clipCap(piece, owner, start);
        break;
      }
      final next = c._wrap(owner + (start ? -1 : 1));
      final split = _splits[start ? owner : next];
      if (split.length == 0 || !_reaches(piece, split)) {
        piece.append(current);
        break;
      }
      final hits = _meet(split, piece);
      if (hits.length != 2) {
        piece.append(current);
        break;
      }
      final u = piece.parameter(hits.first), v = piece.parameter(hits.last);
      if (math.min(u, v) < -1e-8 || math.max(u, v) > 1 + 1e-8) {
        piece.append(current);
        break;
      }
      final lo = math.min(u, v).clamp(0.0, 1.0);
      final hi = math.max(u, v).clamp(0.0, 1.0);
      if (lo > 0) piece.slice(0, lo).append(current);
      final end = piece.at(hi);
      current.lineTo(end.dx, end.dy);
      if (hi < 1) piece.slice(hi, 1).append(current);
      if (owner != i) current.close();
      if (!_continuous(owner, next) || next == i) return;
      piece = piece.slice(lo, hi);
      owner = next;
      current = _roundPaths[owner]..moveTo(piece.a.dx, piece.a.dy);
    }
    if (owner != i) current.close();
  }

  void _roundRuns(List<List<(double, double)>> runs) {
    for (int i = 0; i < c.count; i++) {
      final side = c.sides[i];
      if (side.dash?.cap != AnyDashCap.round || !side.hasFill) continue;
      final t = tracks[i];
      final prev = c._wrap(i - 1), next = c._wrap(i + 1);
      final joinPrev = _continuous(prev, i) &&
          runs[prev].isNotEmpty &&
          runs[prev].last.$2 == tracks[prev].length;
      final joinNext = _continuous(i, next) &&
          runs[next].isNotEmpty &&
          runs[next].first.$1 == 0;
      for (final (lo, hi) in runs[i]) {
        assert(diagnostics.record(diagnostics.GeometryWork.intervals));
        _strip(_roundPaths[i], t, lo, hi, null, null,
            roundStart: lo == 0 && joinPrev ? null : i,
            roundEnd: hi == t.length && joinNext ? null : i);
      }
    }
  }

  Path _roundMask(int i, Path original) {
    final t = tracks[i];
    var mask = _roundPaths[i];
    if (!c._simpleSidePartition()) {
      mask = _combinePaths(PathOperation.intersect, mask, original);
    }
    final caps = _clippedCaps[i];
    if (caps != null) mask = _withClippedCaps(mask, original, caps);
    // A break cuts through all the paint on its side, including incoming
    // caps. Avoid intersecting complete dashes with coincident side rails.
    if (gaps[i].isEmpty) return mask;
    final cuts = Path();
    for (final g in gaps[i]) {
      if (g.start <= 0 && g.end >= t.length) return Path();
      _strip(cuts, t, math.max(0.0, g.start), math.min(t.length, g.end),
          g.start > 0 ? g : null, g.end < t.length ? g : null,
          cut: true);
    }
    return _combinePaths(PathOperation.difference, mask, cuts);
  }

  void _cap(
      Path path,
      _Track track,
      double s,
      bool reverse,
      AnySideEnd? style,
      double outsideAt,
      double insideAt,
      int? roundSide,
      double room,
      bool cut) {
    final a = track.point(outsideAt, 1), b = track.point(insideAt, 2);
    // Subtracting a gap traverses its two ends in the opposite direction.
    final target = reverse ? a : b;
    if (style != null) {
      final frame =
          AnySideFrame._(a, b, track.directionAt(s), room, 0, reverse != cut);
      final pieces = style.buildSegments(frame);
      if (pieces.isEmpty ||
          (pieces.first.start - a).distance > .001 ||
          (pieces.last.end - b).distance > .001) {
        throw ArgumentError('Side ends must run from outer to inner.');
      }
      for (int j = 0; j < pieces.length; j++) {
        final p = pieces[j];
        if (![p.start, p.end, p.control1, p.control2]
                .every((q) => q.distance.isFinite) ||
            j > 0 && (pieces[j - 1].end - p.start).distance > .001) {
          throw ArgumentError('Side ends must be finite and connected.');
        }
      }
      for (final p in reverse ? pieces.reversed : pieces) {
        p.appendTo(path, reverse: reverse);
      }
      return;
    }
    if (roundSide != null && (a - b).distance > 1e-9) {
      final dir = geometryCross(track.directionAt(s), b - a) >= 0 ? 1.0 : -1.0;
      _roundCap(path, _Span.arc(reverse ? b : a, target, dir * math.pi),
          roundSide, reverse);
      return;
    }
    path.lineTo(target.dx, target.dy);
  }

  void _strip(
      Path path, _Track t, double lo, double hi, _Gap? before, _Gap? after,
      {int? roundStart, int? roundEnd, bool cut = false}) {
    final startEnd = cut ? before?.before : before?.after;
    final finishEnd = cut ? after?.after : after?.before;
    ({double outer, double inner}) contacts(
        double s, _Gap? g, AnySideEnd? style, bool isStart) {
      if (g == null || style == null) return (outer: s, inner: s);
      final limit = math.min((hi - lo) * .45, (g.end - g.start) * .45);
      final delta = style.boundaryOffsets(isStart: isStart, limit: limit);
      if (!delta.outer.isFinite || !delta.inner.isFinite) {
        throw ArgumentError('Side end offsets must be finite.');
      }
      double clamp(double d) =>
          (s + d.clamp(-limit, limit)).clamp(0.0, t.length);
      return (outer: clamp(delta.outer), inner: clamp(delta.inner));
    }

    final (outer: u, inner: x) = contacts(lo, before, startEnd, !cut);
    final (outer: v, inner: y) = contacts(hi, after, finishEnd, cut);
    final start = t.point(u, 1);
    path.moveTo(start.dx, start.dy);
    t.append(path, u, v, true);
    _cap(path, t, hi, false, finishEnd, v, y, roundEnd,
        after == null ? 0 : after.end - after.start, cut);
    t.append(path, x, y, false);
    _cap(path, t, lo, true, startEnd, u, x, roundStart,
        before == null ? 0 : before.end - before.start, cut);
    path.close();
  }

  Path _sideMask(int i, List<(double, double)> ranges, Path original) {
    final side = c.sides[i];
    if (side.dash?.cap == AnyDashCap.round) return _roundMask(i, original);
    final cuts = gaps[i];
    if (cuts.isEmpty && side.dash == null) return original;
    final path = Path(), t = tracks[i];
    int first = 0;
    for (final (start, end) in ranges) {
      var pos = start;
      _Gap? before;
      void paint(double finish, _Gap? after) {
        if (finish <= pos) return;
        assert(diagnostics.record(diagnostics.GeometryWork.intervals));
        _strip(path, t, pos, finish, before, after);
      }

      while (first < cuts.length && cuts[first].end < start) {
        first++;
      }
      for (int j = first; j < cuts.length; j++) {
        final g = cuts[j];
        if (g.start > end) break;
        paint(g.start, g);
        pos = math.max(g.end, pos);
        before = g;
      }
      paint(end, null);
    }
    if (!c._simpleSidePartition() ||
        cuts.any(
            (g) => g.before.requiresClipping || g.after.requiresClipping)) {
      return _combinePaths(PathOperation.intersect, path, original);
    }
    return path;
  }

  AnyRegions build() {
    assert(diagnostics.record(diagnostics.GeometryWork.distanceMap));
    final bg = c.backgroundPath, fill = c.background;
    for (int i = 0; i < c.count;) {
      int last = i;
      while (last + 1 < c.count && _same(i, last + 1)) {
        last++;
      }
      _cuts(i, last);
      for (int j = i; j <= last; j++) {
        final marker = c._points[j].marker;
        if (marker != null) _pointMarker(j, marker);
      }
      i = last + 1;
    }
    final runs = _ranges();
    _roundRuns(runs);
    final groups = <AnySide>[], paths = <Path>[], refs = <Path>[];
    for (int i = 0; i < c.count; i++) {
      final side = c.sides[i];
      if (side.width == 0 || !side.hasFill) continue;
      final original = areas[i];
      final mask = _sideMask(i, runs[i], original);
      var k = groups.indexWhere((s) => s.isSameAs(side));
      if (k < 0) {
        k = groups.length;
        groups.add(side);
        paths.add(Path());
        refs.add(Path());
      }
      refs[k].addPath(original, Offset.zero);
      paths[k].addPath(mask, Offset.zero);
    }
    final visible = [
      for (int i = 0; i < paths.length; i++)
        if (!paths[i].getBounds().isEmpty) i
    ];
    return AnyRegions(
        background: bg != null && fill != null ? (fill, bg) : null,
        regions:
            List.unmodifiable([for (final i in visible) (groups[i], paths[i])]),
        overlays: List.unmodifiable(overlays),
        fillReferences: List.unmodifiable([for (final i in visible) refs[i]]));
  }
}
