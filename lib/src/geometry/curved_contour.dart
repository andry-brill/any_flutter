part of 'core.dart';

class _CurveBand {
  final List<AnyCornerFit> fits;
  final List<AnySegmentChain> rails;
  final bool folded;
  late final List<AnyResolvedCorner> corners =
      List.unmodifiable(fits.map((f) => f.corner));
  _CurveBand(this.fits, this.rails, this.folded);

  late final List<AnyCornerSegment> outline = [
    for (int i = 0; i < corners.length; i++) ...[
      ...corners[i].segments,
      ...rails[i]._canonical
    ]
  ];
  // Line-only corners let the entire topology check stay on analytic
  // primitives, including a disk made from two semicircles.
  late final List<_Span>? native =
      corners.every((corner) => corner.segments.every((s) => s.isLine))
          ? [
              for (int i = 0; i < corners.length; i++) ...[
                for (final s in corners[i].segments)
                  if (s.start != s.end) _Span.line(s.start, s.end),
                for (final s in rails[i]._parts) ...s.shortArcs,
              ]
            ]
          : null;
  late final bool crosses =
      native == null ? _segmentsCross(outline, .00025) : _nativeCross(native!);

  Path path(bool reverse) {
    final path = Path();
    if (reverse) {
      corners.first.appendTo(path, from: 1, to: 0, moveTo: true);
      for (var i = corners.length - 1; i >= 0; i--) {
        rails[i].appendTo(path, reverse: true);
        if (i > 0) corners[i].appendTo(path, from: 1, to: 0);
      }
    } else {
      for (var i = 0; i < corners.length; i++) {
        corners[i].appendTo(path, moveTo: i == 0);
        rails[i].appendTo(path);
      }
    }
    return path..close();
  }
}

AnySegmentChain _connect(AnySegmentChain rail, Offset start, Offset end) {
  if ((rail.start - start).distance < 1e-7 &&
      (rail.end - end).distance < 1e-7) {
    return rail;
  }
  return AnySegmentChain._([
    if ((rail.start - start).distance >= 1e-7) _Span.line(start, rail.start),
    ...rail._parts,
    if ((rail.end - end).distance >= 1e-7) _Span.line(rail.end, end)
  ]);
}

/// Allocation is done on physical contacts. A finite requested size is only
/// reduced if it fails locally or competes with an adjacent corner.
class _CurveAllocator {
  final List<AnyCornerFrame> frames;
  final List<AnySegmentChain> sides;
  final List<AnyCornerFit?> fixed;
  final List<AnyResolvedCorner?> refs;
  final List<double> offsets;
  final bool folded;
  _CurveAllocator(this.frames, this.sides, this.fixed, this.refs, this.offsets,
      this.folded);
  int get count => sides.length;
  int prev(int i) => (i - 1) % count;
  AnyCornerFit? fit(int i, AnyCorner setting) {
    if (fixed[i] != null) return fixed[i];
    final f = frames[i],
        left = sides[prev(i)],
        right = sides[i],
        provider = setting.geometry;
    final ref = refs[i];
    final dp = offsets[prev(i)], dn = offsets[i];
    if (f.parallel ||
        (!provider.retainsSingleZeroExtent &&
            (setting.p <= 0 || setting.n <= 0)) ||
        setting.p == 0 && setting.n == 0) {
      final c = provider.resolve(setting, f);
      return AnyCornerFit(c, 0, 0);
    }
    if (left.isLine && right.isLine && ref == null) {
      final c = provider.resolve(setting, f);
      return AnyCornerFit(
          c, math.max(0, c.previousExtent), math.max(0, c.nextExtent));
    }
    if (provider is! AnyCurvedCornerGeometry) {
      throw UnsupportedError(
          '${provider.runtimeType} needs AnyCurvedCornerGeometry at curved join $i.');
    }
    assert(diagnostics.record(diagnostics.GeometryWork.curveFit));
    final context = AnyCornerFitContext._(setting, f, left, right, ref, dp, dn);
    final result = (provider as AnyCurvedCornerGeometry).fitCurved(context);
    if (result != null) {
      final p = result.previousConsumed,
          n = result.nextConsumed,
          c = result.corner;
      if (!p.isFinite ||
          !n.isFinite ||
          p < 0 ||
          n < 0 ||
          p > left.length + 1e-7 ||
          n > right.length + 1e-7 ||
          !c.start.distance.isFinite ||
          !c.end.distance.isFinite ||
          (c.start - context.previousPoint(p)).distance > c.tolerance ||
          (c.end - context.nextPoint(n)).distance > c.tolerance) {
        throw StateError('Invalid curved contact at corner $i.');
      }
    }
    return result;
  }

  // Find the last locally feasible value. Keep the lower bracket valid even
  // at a tangency where two circle roots coalesce.
  double limit(double upper, bool Function(double) valid) {
    double lo = 0, hi = upper;
    for (int j = 0; j < 40; j++) {
      final mid = (lo + hi) / 2;
      if (valid(mid)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  _CurveBand resolve(List<AnyCorner> requested) {
    if (requested.any((s) => s is _LerpCorner)) {
      final a =
          resolve([for (final c in requested) c is _LerpCorner ? c.from : c]);
      final b =
          resolve([for (final c in requested) c is _LerpCorner ? c.to : c]);
      return resolve(List.generate(count, (i) {
        final c = requested[i];
        return c is _LerpCorner
            ? AnyCorner._lerpResolved(
                a.corners[i].source, b.corners[i].source, c.t)
            : c;
      }));
    }
    final settings = [
      for (final c in requested)
        c.copyWith(p: math.max(0, c.p), n: math.max(0, c.n))
    ];
    if (requested.any((c) =>
        c.p.isNaN ||
        c.n.isNaN ||
        c.p == double.negativeInfinity ||
        c.n == double.negativeInfinity)) {
      throw ArgumentError('Invalid curved corner dimensions.');
    }
    final fits = List<AnyCornerFit?>.filled(count, null);
    for (int i = 0; i < count; i++) {
      final c = settings[i];
      if (fixed[i] != null) {
        fits[i] = fixed[i];
        continue;
      }
      if (!c.p.isFinite || !c.n.isFinite) continue;
      fits[i] = fit(i, c);
      if (fits[i] == null) {
        if (refs[i] != null) {
          // An exhausted automatic corner leaves a sharp boundary, without
          // changing the requested source dimensions.
          settings[i] = c * 0;
        } else {
          settings[i] = c * limit(1, (t) => fit(i, c * t) != null);
        }
        fits[i] = fit(i, settings[i]);
      }
    }
    for (int i = 0; i < count; i++) {
      if (fits[i] != null) continue;
      final c = settings[i], j = prev(i), k = (i + 1) % count;
      final p = math.max(0.0, sides[j].length - (fits[j]?.nextConsumed ?? 0));
      final n =
          math.max(0.0, sides[i].length - (fits[k]?.previousConsumed ?? 0));
      // Split the original side between two unbounded neighbours. The
      // earlier visit may already have taken its half from the remainder.
      final a = requested[j].n.isInfinite ? sides[j].length / 2 : p,
          b = requested[k].p.isInfinite ? sides[i].length / 2 : n;
      AnyCorner at(double r) =>
          c.copyWith(p: c.p.isInfinite ? r : c.p, n: c.n.isInfinite ? r : c.n);
      bool valid(double r) {
        final hit = fit(i, at(r));
        return hit != null &&
            hit.previousConsumed <= a &&
            hit.nextConsumed <= b;
      }

      double high = math.max(1.0, math.max(a, b));
      if (frames[i].parallel) {
        high = 0;
      } else {
        for (int j = 0; j < 32 && valid(high); j++) {
          high *= 2;
        }
      }
      settings[i] = at(limit(high, valid));
      fits[i] = fit(i, settings[i]) ?? fit(i, c.copyWith(p: 0, n: 0));
    }
    var folds = folded;
    for (int pass = 0; pass < 8; pass++) {
      final scales = List.filled(count, 1.0);
      bool conflict = false;
      for (int i = 0; i < count; i++) {
        final j = (i + 1) % count, available = sides[i].length;
        if (fits[i]!.nextConsumed + fits[j]!.previousConsumed <=
            available + 1e-9) {
          continue;
        }
        final left = fixed[i] == null && refs[i] == null,
            right = fixed[j] == null && refs[j] == null;
        if (!left && !right) {
          folds = true;
          continue;
        }
        final scale = limit(1, (s) {
          final a = left ? fit(i, settings[i] * s) : fits[i],
              b = right ? fit(j, settings[j] * s) : fits[j];
          return a != null &&
              b != null &&
              a.nextConsumed + b.previousConsumed <= available;
        });
        if (left) scales[i] = math.min(scales[i], scale);
        if (right) scales[j] = math.min(scales[j], scale);
        conflict = true;
      }
      if (!conflict) break;
      for (int i = 0; i < count; i++) {
        if (scales[i] == 1) continue;
        settings[i] = settings[i] * scales[i];
        fits[i] = fit(i, settings[i]) ?? fit(i, settings[i] * 0);
      }
    }
    final out = fits.cast<AnyCornerFit>();
    final rails = <AnySegmentChain>[];
    for (int i = 0; i < count; i++) {
      final a = out[i], b = out[(i + 1) % count], s = sides[i];
      final lo = a.nextConsumed, hi = s.length - b.previousConsumed;
      if (hi < lo - 1e-8) folds = true;
      final rail = s._slice(lo, hi);
      rails.add(_connect(rail, a.corner.end, b.corner.start));
    }
    return _CurveBand(out, rails, folds);
  }
}

class _CurvedContour {
  final AnyContour owner;
  final List<AnySegmentChain> source;
  final Map<List<AnyResolvedCorner>, _CurveBand> boundaries = Map.identity();
  int get count => source.length;
  int prev(int i) => (i - 1) % count;
  _CurvedContour(this.owner)
      : source = owner._transition?._chains ??
            List.generate(owner.count, (i) {
              final a = owner._points[i], b = owner._points[owner._wrap(i + 1)];
              return a.segment.resolve(a.point, b.point);
            });

  void prepare() {
    final o = owner, transition = o._transition;
    if (transition?._frames != null) {
      o.frames = transition!._frames!;
      o.sideLength = transition._lengths!;
    } else {
      assert(diagnostics.record(diagnostics.GeometryWork.curves));
      final origin = source.first.start;
      final area = source.fold<double>(0, (a, c) => a + c._area2(origin));
      if (!area.isFinite || area.abs() < 1e-12) {
        throw ArgumentError('A contour must enclose a nonzero area.');
      }
      o.sideLength = List.unmodifiable(source.map((s) => s.length));
      o.frames = List.unmodifiable(List.generate(
          count,
          (i) => AnyCornerFrame._fromEdges(
              source[i].start,
              source[prev(i)]._parts.last.tangent(1),
              source[i]._parts.first.t,
              area.sign)));
      if (transition?.fixedPoints ?? false) {
        transition!._frames = o.frames;
        transition._lengths = o.sideLength;
        transition._chains = source;
      }
    }
    final cached = transition?._fixedBand;
    if (cached != null) {
      o.shapeCorners = save(cached);
      return;
    }
    final allocator = _CurveAllocator(
        o.frames,
        source,
        List.filled(count, null),
        List.filled(count, null),
        List.filled(count, 0.0),
        false);
    var band = allocator.resolve([for (final p in o._points) p.shape]);
    if (band.crosses || band.folded) {
      final actual = [for (final c in band.corners) c.source];
      _CurveBand fit(double scale) =>
          allocator.resolve([for (final c in actual) c * scale]);
      band = fit(0);
      if (band.crosses) {
        throw ArgumentError(
            'Self-intersecting source outlines are unsupported.');
      }
      var lo = 0.0, hi = 1.0;
      for (int step = 0; step < 28; step++) {
        final mid = (lo + hi) / 2, trial = fit(mid);
        if (trial.crosses || trial.folded) {
          hi = mid;
        } else {
          lo = mid;
          band = trial;
        }
      }
    }
    o.shapeCorners = save(band);
    if (transition?.fixedSource ?? false) transition!._fixedBand = band;
  }

  List<AnyResolvedCorner> save(_CurveBand band) {
    boundaries[band.corners] = band;
    return band.corners;
  }

  // Offset a side before corner allocation. At a genuine smooth width change
  // the whole side leads into the averaged contact. Variable offsets are
  // only needed on the two sides incident to such an anchor.
  AnySegmentChain ramp(int i, double start, double end, double d) {
    final s = source[i];
    if (s.isLine) {
      return AnySegmentChain._([
        _Span.line(s.start + geometryLeft(s._tangent(0)) * start,
            s.end + geometryLeft(s._tangent(s.length)) * end)
      ]);
    }
    final parts = <_Span>[];
    for (int j = 0; j < s.pieceCount; j++) {
      final p = s._parts[j];
      final a = j == 0 ? start : d, b = j == s.pieceCount - 1 ? end : d;
      if (a == b) {
        parts.add(p.offset(a));
        continue;
      }
      // Ease the change to zero slope at an internal biarc joint.
      double value(double t) => j > 0
          ? t * t
          : j < s.pieceCount - 1
              ? t * (2 - t)
              : t;
      double slope(double t) => j > 0
          ? 2 * t
          : j < s.pieceCount - 1
              ? 2 - 2 * t
              : 1;
      Offset pos(double t) =>
          p.at(t) + geometryLeft(p.tangent(t)) * (a + (b - a) * value(t));
      Offset vel(double t) =>
          p.tangent(t) * (p.length * (1 - p.k * (a + (b - a) * value(t)))) +
          geometryLeft(p.tangent(t)) * ((b - a) * slope(t));
      void fit(double low, double high, int depth) {
        final mid = (low + high) / 2;
        final candidate =
            AnyBiarc(startTangent: vel(low), endTangent: vel(high))
                .resolve(pos(low), pos(high));
        bool acceptable = true;
        for (int k = 1; k < 8; k++) {
          final q = pos(low + (high - low) * k / 8);
          if (!candidate._parts.any((span) {
            final u = span.parameter(q).clamp(0.0, 1.0);
            return (span.at(u) - q).distance <= .00025;
          })) {
            acceptable = false;
            break;
          }
        }
        if (acceptable) {
          parts.addAll(candidate._parts);
          return;
        }
        if (depth >= 18 || parts.length >= 4096) {
          throw StateError('Alignment ramp exceeds accuracy budget.');
        }
        fit(low, mid, depth + 1);
        fit(mid, high, depth + 1);
      }

      fit(0, 1, 0);
    }
    return AnySegmentChain._(parts);
  }

  List<AnyResolvedCorner> band(AnyShapeBase base, List<AnyCorner?> overrides) {
    final o = owner, zero = base == AnyShapeBase.zeroBorder;
    final fallback = o._boundaryFallback(base);
    if (fallback != null) {
      final corners = fallback._corners(base),
          b = fallback._curved?.boundaries[corners];
      if (b != null) save(b);
      return corners;
    }
    final offsets = List.generate(count, (i) => o._offsetForBase(i, base));
    if (!zero &&
        !overrides.any((e) => e != null) &&
        offsets.every((d) => d == 0) &&
        !(o._transition?.changesBoundaries ?? false)) {
      return o.shapeCorners;
    }
    final reference = zero ? o.outerCorners : o.shapeCorners;
    final winding = o.frames.first.winding;
    final change = List.generate(
        count,
        (i) =>
            !zero &&
            o._straightVertices.contains(i) &&
            offsets[prev(i)] != offsets[i]);
    final rails = <AnySegmentChain>[];
    var folded = false;
    for (int i = 0; i < count; i++) {
      final d = offsets[i] * winding, j = (i + 1) % count, s = source[i];
      if (s._parts.any((p) => 1 - p.k * d <= 1e-12)) {
        folded = true;
        rails.add(AnySegmentChain._([
          for (final p in s._parts)
            if (1 - p.k * d <= 1e-12)
              _Span(p.center, p.center, p.t, 0, 0)
            else
              p.offset(d)
        ]));
      } else if (change[i] || change[j]) {
        rails.add(ramp(i, change[i] ? (d + offsets[prev(i)] * winding) / 2 : d,
            change[j] ? (d + offsets[j] * winding) / 2 : d, d));
      } else {
        rails.add(s._offset(d));
      }
    }
    final starts = List.filled(count, 0.0),
        ends = [for (final s in rails) s.length];
    final frames = <AnyCornerFrame>[];
    for (int i = 0; i < count; i++) {
      final j = prev(i), f = o.frames[i];
      final a = rails[j]._parts.last, b = rails[i]._parts.first;
      if (f.backtracking) {
        frames.add(f);
        continue;
      }
      if ((a.b - b.a).distance < 1e-8) {
        frames.add(AnyCornerFrame._fromEdges(
            (a.b + b.a) / 2, a.tangent(1), b.t, winding));
        continue;
      }
      // The nearest supporting intersection is the unfilleted displaced
      // vertex. The exterior may require an extension past the original end.
      Offset? best;
      double score = double.infinity, pa = 1, pb = 0;
      if (a.length > 0 && b.length > 0) {
        for (final pt in _meet(a, b)) {
          final u = a.parameter(pt, 1), v = b.parameter(pt, 0);
          if ((a.sweep * (u - 1)).abs() > math.pi ||
              (b.sweep * v).abs() > math.pi) {
            continue;
          }
          final cost = (a.length * (1 - u)).abs() + (b.length * v).abs();
          if (cost < score) {
            score = cost;
            best = pt;
            pa = u;
            pb = v;
          }
        }
      }
      if (best == null) {
        folded = true;
        frames.add(AnyCornerFrame._fromEdges(
            (a.b + b.a) / 2, a.tangent(1), b.t, winding));
      } else {
        ends[j] += (pa - 1) * a.length;
        starts[i] = pb * b.length;
        frames.add(AnyCornerFrame._fromEdges(
            best, a.tangent(pa), b.tangent(pb), winding));
      }
    }
    for (int i = 0; i < count; i++) {
      if (starts[i] > ends[i]) folded = true;
      rails[i] = _connect(
          rails[i]._slice(starts[i], ends[i]),
          frames[i].backtracking ? rails[i].start : frames[i].vertex,
          frames[(i + 1) % count].backtracking
              ? rails[i].end
              : frames[(i + 1) % count].vertex);
    }
    final fixed = List<AnyCornerFit?>.filled(count, null);
    final refs = List<AnyResolvedCorner?>.filled(count, null);
    final descriptors = <AnyCorner>[];
    final distances = zero ? o.sideOutsideOffset : offsets;
    for (int i = 0; i < count; i++) {
      final prevIndex = prev(i), f = frames[i], ref = reference[i];
      final dp = distances[prevIndex], dn = distances[i];
      final override = overrides[i];
      final transition = o._transitionCorner(i, base, f);
      if (transition != null) {
        final parameters = transition.parameters;
        if (parameters != null &&
            parameters.geometry is AnyCurvedCornerGeometry &&
            (!rails[prevIndex].isLine || !rails[i].isLine)) {
          // A compatible descriptor transition can be solved again on the
          // live supports. Its ray contacts would cut across a curved side.
          descriptors.add(parameters);
        } else {
          descriptors.add(transition.source);
          fixed[i] = _fixedContact(transition, rails[prevIndex], rails[i]);
        }
      } else if (o.frames[i].backtracking) {
        final turn = o._reversalFrame(i, (j) => o.shapeCorners[j]);
        final setting = zero ? ref.source : o._reversalSetting(i, base);
        final corner = zero
            ? ref.source.geometry.resolveZeroBoundary(ref,
                previousDistance: dp, nextDistance: dn)
            : o._blendReversal(setting, turn, dp, dn);
        descriptors.add(corner.source);
        fixed[i] = AnyCornerFit(corner, 0, 0);
      } else if (override != null || change[i]) {
        descriptors.add(override ?? o._points[i].shape);
      } else {
        // Let the provider convert dimensions first. Its contacts on a pair
        // of rays are reusable only if those are the actual incident sides.
        final provider = ref.source.geometry;
        final useReference = provider.usesCurvedReference(ref);
        final derived = useReference
            ? ref
            : zero
                ? provider.resolveZeroBoundary(ref,
                    previousDistance: dp, nextDistance: dn)
                : provider.resolveBoundary(ref,
                    previousDistance: dp, nextDistance: dn);
        if (!useReference &&
            rails[prevIndex].isLine &&
            rails[i].isLine &&
            (derived.frame.vertex - f.vertex).distance < 1e-8 &&
            (derived.frame.previousRay - f.previousRay).distance < 1e-8 &&
            (derived.frame.nextRay - f.nextRay).distance < 1e-8) {
          descriptors.add(derived.source);
          fixed[i] = _fixedContact(derived, rails[prevIndex], rails[i]);
        } else {
          refs[i] = ref;
          descriptors.add(derived.parameters ?? derived.source);
        }
      }
    }
    return save(_CurveAllocator(frames, rails, fixed, refs, distances, folded)
        .resolve(descriptors));
  }

  AnyCornerFit _fixedContact(
      AnyResolvedCorner corner, AnySegmentChain left, AnySegmentChain right) {
    double amount(AnySegmentChain s, Offset p, bool prev) {
      if (s.isLine) {
        return geometryDot(p - (prev ? s.end : s.start), s._parts.first.t) *
            (prev ? -1 : 1);
      }
      double best = double.infinity, result = 0;
      for (int i = 0; i < s.pieceCount; i++) {
        final span = s._parts[i], t = span.parameter(p).clamp(0.0, 1.0);
        final diff = (p - span.at(t)).distance;
        if (diff < best) {
          best = diff;
          final len = s._starts[i] + t * span.length;
          result = prev ? s.length - len : len;
        }
      }
      return result;
    }

    return AnyCornerFit(corner, amount(left, corner.start, true),
        amount(right, corner.end, false));
  }
}

extension _CurveStrips on _CurvedContour {
  AnySegmentChain rail(List<AnyResolvedCorner> corners, int i) =>
      boundaries[corners]?.rails[i] ??
      AnySegmentChain._(
          [_Span.line(corners[i].end, corners[(i + 1) % count].start)]);

  Path sweep(List<AnyResolvedCorner> a, List<AnyResolvedCorner> b, int i,
      bool simple) {
    final j = (i + 1) % count;
    final from = owner.sides[prev(i)].width > 0 ? 0.5 : 0.0,
        to = owner.sides[j].width > 0 ? 0.5 : 1.0;
    final left = rail(a, i), right = rail(b, i);
    Path strip(List<AnyResolvedCorner> x, List<AnyResolvedCorner> y,
        AnySegmentChain u, AnySegmentChain v) {
      final path = Path();
      x[i].appendTo(path, from: from, moveTo: true);
      u.appendTo(path);
      x[j].appendTo(path, to: to);
      final p = y[j].pointAt(to);
      path.lineTo(p.dx, p.dy);
      y[j].appendTo(path, from: to, to: 0);
      v.appendTo(path, reverse: true);
      y[i].appendTo(path, from: 1, to: from);
      return path..close();
    }

    if (simple) {
      return owner.frames.first.winding > 0
          ? strip(a, b, left, right)
          : strip(b, a, right, left);
    }
    final segments = _stripSegments(
        [...a[i]._range(from, 1), ...left._canonical, ...a[j]._range(0, to)],
        [...b[i]._range(from, 1), ...right._canonical, ...b[j]._range(0, to)]);
    if (!_segmentsCross(segments, .00025)) {
      return _curveArea(segments) >= 0
          ? strip(a, b, left, right)
          : strip(b, a, right, left);
    }
    final area = _SweepArea();
    _sweepCorner(area, a[i], b[i], from, 1);
    _sweepCorner(area, _asCorner(left, a[i]), _asCorner(right, b[i]), 0, 1);
    _sweepCorner(area, a[j], b[j], 0, to);
    return area.finish();
  }

  AnyResolvedCorner _asCorner(AnySegmentChain rail, AnyResolvedCorner anchor) {
    final pieces = <AnyCornerSegment>[];
    final list = rail._canonical;
    for (int i = 0; i < list.length; i++) {
      final s = list[i];
      pieces.add(AnyCornerSegment(s.start, s.control1, s.control2, s.end,
          from: i / list.length, to: (i + 1) / list.length, isLine: s.isLine));
    }
    return _resolved(anchor.source, anchor.frame, pieces);
  }
}
