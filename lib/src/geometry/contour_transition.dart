part of 'core.dart';

/// Internal immutable sample; points and effective boundary geometry are lazy.
/// Nested transitions retain this object, including its interpolation progress.
@internal
class ContourSample {
  final List<Point>? _points;
  final ContourTransition? _transition;
  final double _t;
  ContourSample(List<Point> points)
      : _points = List.unmodifiable(points),
        _transition = null,
        _t = 0;
  ContourSample._animated(ContourTransition transition, double t)
      : _points = null,
        _transition = transition,
        _t = t;

  late final List<Point> points = _points ?? _transition!.points(_t);
  bool get hasBoundaryTransitions => _transition?.changesBoundaries ?? false;
  late final Contour _geometry = contour(
      background: null,
      backgroundBase: ShapeBase.shapeBorder,
      clipBase: ShapeBase.shapeBorder,
      shadowBase: ShapeBase.shapeBorder);

  Contour contour(
      {required Fill? background,
      required ShapeBase backgroundBase,
      required ShapeBase clipBase,
      required ShapeBase shadowBase}) {
    final transition = _transition;
    try {
      return Contour._resolved(
          points, transition?.needsPreparation == true ? transition : null, _t,
          background: background,
          backgroundBase: backgroundBase,
          clipBase: clipBase,
          shadowBase: shadowBase);
    } on _UnfitCurve {
      // A valid local bend can still cross another side during a morph.
      // Keep the complete endpoint sample, including any nested transitions.
      if (transition == null ||
          transition.fixedPoints ||
          !points.any((p) => p.segment is Biarc)) {
        rethrow;
      }
      return transition.endpoint(_t).contour(
          background: background,
          backgroundBase: backgroundBase,
          clipBase: clipBase,
          shadowBase: shadowBase);
    }
  }
}

/// Internal bridge used by the decoration tween. Not exported by public facades.
/// One instance owns the preparation for one pair of point lists and layout.
@internal
class ContourTransition {
  final ContourSample fromSample, toSample;
  late final List<Point> from = fromSample.points, to = toSample.points;
  // Match authored vertices before compacting any endpoint or live frame.
  late final bool compatible = from.length == to.length;
  late final bool fixedPoints = compatible &&
      _matches((a, b) => a.point == b.point && a.segment == b.segment);
  late final bool fixedSource =
      fixedPoints && _matches((a, b) => a.shape == b.shape);
  late final bool changesBoundaries = compatible &&
      (fromSample.hasBoundaryTransitions ||
          toSample.hasBoundaryTransitions ||
          !_matches((a, b) =>
              (a.outer == null) == (b.outer == null) &&
              (a.inner == null) == (b.inner == null)));
  // A changing context cannot amortize source preparation. A subsequent cache
  // hit enables it again; boundary morphs still prepare whenever required.
  bool reusePointContext;
  bool get needsPreparation => reusePointContext || changesBoundaries;
  List<SegmentChain>? _chains;
  _CurveBand? _fixedBand;
  List<CornerFrame>? _frames;
  List<double>? _lengths;
  List<Corner>? _normalizedFrom, _normalizedTo;
  List<ResolvedCorner>? _sourceCorners;
  late final _tracks = <(ShapeBase, int), CornerTransition>{};
  late final _supported = <ShapeBase, bool>{};
  final _overridden = <(int, ShapeBase), bool>{};
  late final _begin = fromSample._geometry;
  late final _end = toSample._geometry;

  ContourTransition(this.fromSample, this.toSample,
      {this.reusePointContext = true});

  ContourSample sample(double t) =>
      compatible ? ContourSample._animated(this, t) : endpoint(t);

  ContourSample endpoint(double t) => t < 0.5 ? fromSample : toSample;

  bool _matches(bool Function(Point, Point) predicate) {
    for (var i = 0; i < from.length; i++) {
      if (!predicate(from[i], to[i])) return false;
    }
    return true;
  }

  List<Point> points(double t) => Point.lerp(from, to, t)!;

  List<Corner> normalizeSources(List<CornerFrame> frames, List<double> lengths,
      List<int>? owners, double t) {
    // Fixed point coordinates imply identical owners in both endpoints.
    List<Corner> normalize(List<Point> points) => _normalizeSettings(
        List.generate(frames.length, (i) => points[owners?[i] ?? i].shape),
        frames,
        lengths);
    _normalizedFrom ??= normalize(from);
    if (fixedSource) return _normalizedFrom!;
    _normalizedTo ??= normalize(to);
    return _normalizeSettings(
        List.generate(
            frames.length,
            (i) => Corner._lerpResolved(
                _normalizedFrom![i], _normalizedTo![i], t)),
        frames,
        lengths);
  }

  // Boundary caches use authored indices. Each endpoint can have different
  // neighbors, and a missing vertex has no resolved corner to interpolate.
  bool overridesCorner(int i, ShapeBase base) {
    if (!changesBoundaries) return false;
    if (base == ShapeBase.zeroBorder) base = ShapeBase.outerBorder;
    return _overridden.putIfAbsent((i, base), () => _overridesCorner(i, base));
  }

  bool _overridesCorner(int i, ShapeBase base) {
    final changes = switch (base) {
      ShapeBase.outerBorder => (from[i].outer == null) != (to[i].outer == null),
      ShapeBase.innerBorder => (from[i].inner == null) != (to[i].inner == null),
      _ => false,
    };
    bool sampledBoundary(ContourSample sample) =>
        sample.hasBoundaryTransitions &&
        (sample._geometry._boundaryFallback(base) != null ||
            (sample._geometry._transition?.overridesCorner(i, base) ?? false));
    return (changes ||
            sampledBoundary(fromSample) ||
            sampledBoundary(toSample)) &&
        _begin._resolvedIndex(i) != null &&
        _end._resolvedIndex(i) != null;
  }

  // A discrete boundary retains both its local curves and topology-correct
  // filled area. Selecting authored point descriptors would lose nested samples.
  // Zero boundaries follow the outer boundary's policy but keep their own curves.
  Contour? boundaryFallback(ShapeBase base, double t, List<int>? owners) {
    if (!changesBoundaries || base == ShapeBase.shapeBorder) return null;
    if (base == ShapeBase.zeroBorder) base = ShapeBase.outerBorder;
    // Never substitute a complete boundary indexed by different vertices.
    if (!listEquals(owners, _begin._owners) ||
        !listEquals(owners, _end._owners)) {
      return null;
    }
    final supported = _supported.putIfAbsent(base, () {
      // Reversal profiles can morph directly on the live offsets, even on a
      // contracted boundary whose raw outline contains a discarded fold.
      var needsOutline = false;
      for (var i = 0; i < _begin.count; i++) {
        if (overridesCorner(_begin._authoredIndex(i), base) &&
            !(_begin.frames[i].backtracking && _end.frames[i].backtracking)) {
          needsOutline = true;
          break;
        }
      }
      if (!needsOutline) return true;
      bool representedByOutline(Contour c) {
        final corners = c._corners(base);
        final explicit =
            base == ShapeBase.outerBorder ? c._explicitOuter : c._explicitInner;
        if (explicit.any((v) => v) || c._directBand(base)) return true;
        try {
          return _combinePaths(
                  PathOperation.xor, c._areaFor(base), c._outlineFor(corners))
              .computeMetrics()
              .isEmpty;
        } on StateError {
          return false;
        }
      }

      return representedByOutline(_begin) && representedByOutline(_end);
    });
    return supported ? null : endpoint(t)._geometry;
  }

  ResolvedCorner? corner(int i, ShapeBase base, CornerFrame frame, double t) {
    if (frame.backtracking || !overridesCorner(i, base)) return null;
    final track = _tracks.putIfAbsent((base, i), () {
      final ai = _begin._resolvedIndex(i)!, bi = _end._resolvedIndex(i)!;
      final a = _begin._corners(base)[ai], b = _end._corners(base)[bi];
      // A saved discrete boundary may be anchored to a different frame than
      // its sample's interpolated source/widths. Express its complete curves
      // in the current endpoint frame so a later retarget starts exactly there.
      if (_begin._boundaryFallback(base) != null ||
          _end._boundaryFallback(base) != null) {
        CornerFrame reference(Contour c, int index) => c.frames[index].shifted(
            c._offsetForBase(c._wrap(index - 1), base),
            c._offsetForBase(index, base));
        return _SegmentCornerTransition(a, b,
            fromFrame: reference(_begin, ai), toFrame: reference(_end, bi));
      }
      final first = a.source.geometry, second = b.source.geometry;
      return first.prepareTransition(a, b) ??
          (identical(first, second) ? null : second.prepareTransition(a, b)) ??
          _SegmentCornerTransition(a, b);
    });
    return track.resolve(frame, t);
  }
}

// Match the union of canonical intervals exactly; never flatten/refit endpoints.
// Work in the incident-ray basis so moving vertices/angles retain side tangents.
class _SegmentCornerTransition extends CornerTransition {
  final ResolvedCorner from, to;
  final CornerFrame fromFrame, toFrame;
  late final List<(CornerSegment, CornerSegment)> pairs = _prepare();
  _SegmentCornerTransition(this.from, this.to,
      {CornerFrame? fromFrame, CornerFrame? toFrame})
      : fromFrame = fromFrame ?? from.frame,
        toFrame = toFrame ?? to.frame;

  List<(CornerSegment, CornerSegment)> _prepare() {
    final breaks = {
      0.0,
      1.0,
      ...from.segments.map((s) => s.to),
      ...to.segments.map((s) => s.to)
    }.toList()
      ..sort();
    var ai = 0, bi = 0;
    final result = <(CornerSegment, CornerSegment)>[];
    for (var i = 0; i + 1 < breaks.length; i++) {
      final low = breaks[i], high = breaks[i + 1];
      while (from.segments[ai].to <= low) {
        ai++;
      }
      while (to.segments[bi].to <= low) {
        bi++;
      }
      CornerSegment piece(CornerSegment s, CornerFrame frame) {
        final part = s.range((low - s.from) / (s.to - s.from),
            (high - s.from) / (s.to - s.from));
        Offset local(Offset p) {
          final delta = p - frame.vertex;
          if (frame.parallel) return delta;
          final det = geometryCross(frame.previousRay, frame.nextRay);
          return Offset(geometryCross(delta, frame.nextRay) / det,
              geometryCross(frame.previousRay, delta) / det);
        }

        return CornerSegment(local(part.start), local(part.control1),
            local(part.control2), local(part.end),
            from: low, to: high, isLine: part.isLine);
      }

      result.add((
        piece(from.segments[ai], fromFrame),
        piece(to.segments[bi], toFrame)
      ));
    }
    return result;
  }

  @override
  ResolvedCorner resolve(CornerFrame frame, double t) {
    Offset world(Offset p, CornerFrame endpoint) => endpoint.parallel
        ? frame.vertex + p
        : frame.vertex + frame.previousRay * p.dx + frame.nextRay * p.dy;
    Offset point(Offset a, Offset b) =>
        Offset.lerp(world(a, fromFrame), world(b, toFrame), t)!;
    final segments = [
      for (final (a, b) in pairs)
        CornerSegment(point(a.start, b.start), point(a.control1, b.control1),
            point(a.control2, b.control2), point(a.end, b.end),
            from: a.from, to: a.to, isLine: a.isLine && b.isLine)
    ];
    return _resolved(t < 0.5 ? from.source : to.source, frame, segments,
        tolerance: math.max(from.tolerance, to.tolerance),
        traits: from.traits.directCandidate && to.traits.directCandidate
            ? CornerTraits.direct
            : CornerTraits.none);
  }
}
