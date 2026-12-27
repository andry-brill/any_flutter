part of 'core.dart';

const _minChord = 1e-12;

// Only geometric failures may switch a tween to an endpoint. Invalid
// arguments, provider errors and unsupported features must still surface.
class _UnfitCurve extends ArgumentError {
  _UnfitCurve(super.message);
}

bool _coincident(Offset a, Offset b) {
  final dx = a.dx - b.dx;
  if (dx.abs() > _minChord) return false;
  final dy = a.dy - b.dy;
  return dx * dx + dy * dy <= _minChord * _minChord;
}

/// Geometry from a [Point] to the next active point. Directions use the
/// contour's coordinates, or the local edge axes in a box profile.
sealed class Segment {
  const Segment();

  /// Resolve a side independently of its corner trims and paint.
  SegmentChain resolve(Offset start, Offset end) {
    final chord = end - start;
    if (!chord.distance.isFinite || chord.distance <= _minChord) {
      throw ArgumentError('A segment needs distinct finite endpoints.');
    }
    return _build(start, end);
  }

  SegmentChain _build(Offset a, Offset b);
  (double, double) _headings(Offset chord);

  static Segment _lerp(
      Segment a, Segment b, Offset from, Offset to, Offset live, double t) {
    if (t <= 0 || a == b) return a;
    if (t >= 1) return b;
    if (a is! Biarc && b is! Biarc) {
      final angle =
          lerpDouble(a is Arc ? a.sweep : 0.0, b is Arc ? b.sweep : 0.0, t)!;
      return angle == 0 ? const Line() : Arc.sweep(angle);
    }
    // A collapsed chord has no heading. Use the direction in which the
    // edge opens so a biarc keeps its authored tangents as it grows.
    if (from.distanceSquared <= _minChord * _minChord) from = to;
    if (to.distanceSquared <= _minChord * _minChord) to = from;
    if (live.distanceSquared <= _minChord * _minChord) live = from;
    final x = a._headings(from), y = b._headings(to);
    // Headings are signed angles relative to the chord. Keep them on this
    // branch: wrapping at ±pi can turn a forward bend back through its join.
    final heading = live.direction;
    Offset direction(double start, double end) =>
        Offset.fromDirection(heading + lerpDouble(start, end, t)!);

    return Biarc(
        startTangent: direction(x.$1, y.$1), endTangent: direction(x.$2, y.$2));
  }
}

final class Line extends Segment {
  const Line();
  @override
  bool operator ==(Object other) => other is Line;
  @override
  int get hashCode => runtimeType.hashCode;
  @override
  SegmentChain _build(Offset a, Offset b) => SegmentChain._([_Span.line(a, b)]);
  @override
  (double, double) _headings(Offset chord) => (0, 0);
}

/// Signed sweep in radians, positive clockwise in Flutter screen coordinates.
/// [bulge] is tan(sweep/4). Use two half circles for a full circle.
final class Arc extends Segment {
  final double? _bulge, _sweep;
  const Arc({required double bulge})
      : _bulge = bulge,
        _sweep = null;
  const Arc.sweep(double radians)
      : _sweep = radians,
        _bulge = null;
  double get sweep => _sweep ?? 4 * math.atan(_bulge!);
  double get bulge => _bulge ?? math.tan(_sweep! / 4);
  @override
  (double, double) _headings(Offset chord) => (-sweep / 2, sweep / 2);
  @override
  SegmentChain _build(Offset a, Offset b) {
    final w = sweep;
    if (!w.isFinite || w.abs() >= 2 * math.pi) {
      throw ArgumentError(
          'Arc sweep must be finite and less than a full turn.');
    }
    return SegmentChain._(_Span.arc(a, b, w).shortArcs);
  }

  @override
  bool operator ==(Object other) => other is Arc && other.sweep == sweep;
  @override
  int get hashCode => sweep.hashCode;
}

/// Balanced, tangent-continuous pair of circular arcs. Tangents point in
/// traversal order. Their magnitudes do not control the shape.
///
/// Provide finite, nonzero tangents. The two arcs must join smoothly with
/// at most a half turn each. [resolve] throws [ArgumentError] if no such
/// balanced pair exists.
final class Biarc extends Segment {
  final Offset startTangent, endTangent;
  const Biarc({required this.startTangent, required this.endTangent});
  @override
  (double, double) _headings(Offset chord) =>
      (geometryAngle(chord, startTangent), geometryAngle(chord, endTangent));
  @override
  SegmentChain _build(Offset a, Offset b) {
    for (final tangent in [startTangent, endTangent]) {
      if (!tangent.distance.isFinite || tangent.distance == 0) {
        throw ArgumentError('Biarc tangents must be finite and nonzero.');
      }
    }
    final u = geometryUnit(startTangent),
        v = geometryUnit(endTangent),
        z = b - a;
    final l = z.distance, dir = z / l, inv = u - v;
    final aa = inv.distanceSquared, bb = geometryDot(dir, u + v);
    final root = math.sqrt(bb * bb + aa);
    // Solve for equal tangent distances in chord units. The perpendicular
    // parallel case is two semicircles, with an infinite tangent distance.
    Offset joint;
    if (aa < 1e-24 && bb.abs() < 1e-12) {
      joint = (a + b) / 2;
    } else {
      if (aa < 1e-24 && bb < 0) {
        throw _UnfitCurve('The two tangents face away from the chord.');
      }
      final d = bb >= 0 ? l / (root + bb) : l * (root - bb) / aa;
      joint = a + (z + inv * d) / 2;
    }
    final w1 = 2 * geometryAngle(u, joint - a);
    final w2 = 2 * geometryAngle(b - joint, v);
    if ((joint - a).distance <= 1e-12 ||
        (b - joint).distance <= 1e-12 ||
        !joint.distance.isFinite ||
        w1.abs() > math.pi + 1e-8 ||
        w2.abs() > math.pi + 1e-8) {
      throw _UnfitCurve(
          'A simple balanced biarc cannot satisfy these directions.');
    }
    final left = _Span.arc(a, joint, w1), right = _Span.arc(joint, b, w2);
    if ((left.tangent(1) - right.tangent(0)).distance > 1e-7) {
      throw _UnfitCurve('The biarc would reverse at its internal joint.');
    }
    if ((left.k - right.k).abs() * l < 1e-12 && (w1 + w2).abs() <= math.pi) {
      return SegmentChain._([_Span.arc(a, b, w1 + w2)]);
    }
    return SegmentChain._([left, right]);
  }

  @override
  bool operator ==(Object other) =>
      other is Biarc &&
      other.startTangent == startTangent &&
      other.endTangent == endTangent;
  @override
  int get hashCode => Object.hash(startTangent, endTangent);
}

Offset _rotate(Offset p, double a) {
  final c = math.cos(a), s = math.sin(a);
  return Offset(p.dx * c - p.dy * s, p.dy * c + p.dx * s);
}

/// A circular primitive parameterized by fraction of signed sweep, or a line
/// (k == 0). Avoid subtracting large circle centers for near-straight arcs.
class _Span {
  final Offset a, b, t;
  final double k, length;
  _Span(this.a, this.b, this.t, this.k, this.length);
  factory _Span.line(Offset a, Offset b) {
    final z = b - a, l = z.distance;
    return _Span(a, b, l == 0 ? Offset.zero : z / l, 0, l);
  }
  factory _Span.arc(Offset a, Offset b, double w) {
    final z = b - a, l = z.distance;
    if (w.abs() < 1e-13 || l == 0) return _Span.line(a, b);
    final k = 2 * math.sin(w / 2) / l;
    return _Span(a, b, _rotate(z / l, -w / 2), k, w / k);
  }
  double get sweep => k * length;
  double get radius => 1 / k.abs();
  late final Offset center = a + geometryLeft(t) / k;
  Offset tangent(double u) => k == 0 ? t : _rotate(t, sweep * u);
  Offset at(double u) {
    if (u == 0) return a;
    if (u == 1) return b;
    if (k == 0) return a + (b - a) * u;
    final half = sweep * u / 2;
    return a + _rotate(t, half) * (2 * math.sin(half) / k);
  }

  // Sweep angles in [-pi,pi] allow branch selection with a single signed
  // rotation. Pick the representative closest to the requested endpoint.
  double parameter(Offset p, [double near = 0.5]) {
    if (length == 0) return 0;
    if (k == 0) return geometryDot(p - a, t) / length;
    final ref = at(near);
    return near + geometryAngle(ref - center, p - center) / sweep;
  }

  _Span slice(double u, double v) {
    if (u == 0 && v == 1) return this;
    final f = v >= u ? 1.0 : -1.0;
    return _Span(at(u), at(v), tangent(u) * f, k * f, length * (v - u).abs());
  }

  List<_Span> get shortArcs =>
      sweep.abs() <= math.pi ? [this] : [slice(0, .5), slice(.5, 1)];
  _Span offset(double d) {
    if (d == 0) return this;
    final factor = 1 - k * d;
    if (factor.abs() < 1e-12) return _Span(center, center, t, 0, 0);
    return _Span(a + geometryLeft(t) * d, b + geometryLeft(tangent(1)) * d,
        factor > 0 ? t : -t, k / factor.abs(), length * factor.abs());
  }

  double area2(Offset origin) {
    final chord = geometryCross(a - origin, b - origin);
    if (k == 0) return chord;
    final w = sweep;
    return chord +
        (w.abs() < 1e-3
            ? length * length * w * (1 - w * w / 20) / 6
            : (w - math.sin(w)) / (k * k));
  }

  late final Rect bounds = _bounds();
  Rect _bounds() {
    Rect box = Rect.fromPoints(a, b);
    if (k != 0) {
      for (final v in const [
        Offset(1, 0),
        Offset(-1, 0),
        Offset(0, 1),
        Offset(0, -1)
      ]) {
        final u = geometryAngle(t, v) / sweep;
        if (u > 0 && u < 1) {
          box = box.expandToInclude(Rect.fromPoints(at(u), at(u)));
        }
      }
    }
    return box;
  }

  void append(Path path) {
    if (k == 0) {
      path.lineTo(b.dx, b.dy);
      return;
    }
    final n = (sweep.abs() / (math.pi / 2)).ceil().clamp(1, 4);
    final w = sweep / n, weight = math.cos(w / 2);
    for (int i = 0; i < n; i++) {
      final v = at(i / n) + tangent(i / n) * (math.tan(w / 2) / k),
          q = at((i + 1) / n);
      path.conicTo(v.dx, v.dy, q.dx, q.dy, weight);
    }
  }

  // Only the legacy cubic topology and folded-strip fallback need this view.
  List<CornerSegment> get canonical => k == 0
      ? [CornerSegment.line(a, b)]
      : _directArc(
          CornerCurve(at, (u) => tangent(u) * length), sweep, radius, 0.001);
}

/// Read-only view of one line or circular arc in a segment chain.
/// Fractions run from 0 to 1 along the piece. Offset pieces share the
/// original fraction, including when the two lengths differ.
extension type const SegmentPiece._(_Span _span) {
  double get length => _span.length;
  double get curvature => _span.k;
  Offset pointAt(double fraction) => _span.at(fraction);

  /// Signed deviation from the infinite supporting line or circle.
  double supportError(Offset point) => _span.k == 0
      ? geometryCross(point - _span.a, _span.t)
      : (point - _span.center).distance - _span.radius;

  /// Fraction of a point on the support, or null outside this finite piece.
  double? fractionAt(Offset point) {
    final t = _span.parameter(point);
    return _inside(t) ? t.clamp(0.0, 1.0) : null;
  }

  /// Null if the offset reaches or crosses the arc center.
  SegmentPiece? offset(double distance) {
    if (!distance.isFinite) throw ArgumentError.value(distance, 'distance');
    return 1 - curvature * distance <= 1e-12
        ? null
        : SegmentPiece._(_span.offset(distance));
  }

  /// Intersections of the two infinite supports. Use [fractionAt] on each
  /// piece to select just the contacts within both finite intervals.
  List<Offset> supportIntersections(SegmentPiece other) =>
      _meet(_span, other._span);
}

/// Immutable physical-distance view of one logical side.
class SegmentChain {
  final List<_Span> _parts;
  final List<double> _starts;
  SegmentChain._(this._parts) : _starts = _prefix(_parts);
  static List<double> _prefix(List<_Span> parts) {
    final offsets = <double>[0];
    for (final p in parts) {
      offsets.add(offsets.last + p.length);
    }
    return offsets;
  }

  int get pieceCount => _parts.length;
  SegmentPiece pieceAt(int index) => SegmentPiece._(_parts[index]);

  /// Distance to the start of the piece. At [pieceCount] returns [length].
  double pieceStart(int index) => _starts[index];

  /// Nearest contact distance along the chain from its start (or end).
  /// The supporting line extends infinitely in both directions.
  double? lineContact(Offset origin, Offset direction, {bool fromEnd = false}) {
    if (!origin.distance.isFinite ||
        !direction.distance.isFinite ||
        direction == Offset.zero) {
      throw ArgumentError(
          'A line needs a finite point and a nonzero finite direction.');
    }
    return _hitSupport(this, fromEnd, _Span.line(origin, origin + direction));
  }

  /// Nearest contact distance with a circle, measured from the selected end.
  double? circleContact(Offset center, double radius, {bool fromEnd = false}) {
    if (!center.distance.isFinite) throw ArgumentError.value(center, 'center');
    if (!radius.isFinite || radius <= 0) {
      throw ArgumentError.value(radius, 'radius');
    }
    final v = Offset(radius, 0);
    return _hitSupport(
        this,
        fromEnd,
        _Span(center + v, center - v, const Offset(0, 1), 1 / radius,
            math.pi * radius));
  }

  double get length => _starts.last;
  Offset get start => _parts.first.a;
  Offset get end => _parts.last.b;
  bool get isLine => pieceCount == 1 && _parts.single.k == 0;
  Rect get bounds =>
      _parts.map((e) => e.bounds).reduce((a, b) => a.expandToInclude(b));
  double _area2(Offset origin) =>
      _parts.fold(0.0, (v, e) => v + e.area2(origin));
  int _index(double s) {
    var l = 0, h = _parts.length;
    while (l + 1 < h) {
      final m = (l + h) >> 1;
      if (s < _starts[m]) {
        h = m;
      } else {
        l = m;
      }
    }
    return l;
  }

  double _u(int i, double s) =>
      _parts[i].length == 0 ? 0 : (s - _starts[i]) / _parts[i].length;
  Offset _point(double s) {
    final i = _index(s);
    return _parts[i].at(_u(i, s));
  }

  Offset _tangent(double s) {
    final i = _index(s);
    return _parts[i].tangent(_u(i, s));
  }

  Offset pointAtDistance(double s) => _point(s.clamp(0.0, length));
  Offset tangentAtDistance(double s) => _tangent(s.clamp(0.0, length));
  Offset normalAtDistance(double s) => geometryLeft(tangentAtDistance(s));
  SegmentChain range(double from, double to) =>
      _slice(from.clamp(0.0, length), to.clamp(0.0, length));
  SegmentChain reversed() => _slice(length, 0);
  SegmentChain _slice(double from, double to) {
    if (from == 0 && to == length) return this;
    final low = math.min(from, to), high = math.max(from, to);
    final i = _index(low), j = _index(high);
    final result = <_Span>[];
    for (var m = i; m <= j; m++) {
      final u = m == i ? _u(m, low) : 0.0, v = m == j ? _u(m, high) : 1.0;
      if (v != u || i == j) result.add(_parts[m].slice(u, v));
    }
    return SegmentChain._(
        from <= to ? result : [for (final p in result.reversed) p.slice(1, 0)]);
  }

  /// Signed distance along (-tangent.dy, tangent.dx). Returns null if a
  /// piece reaches or passes its center of curvature.
  /// The contour engine resolves those folds using swept areas.
  SegmentChain? offset(double distance) {
    if (!distance.isFinite) throw ArgumentError.value(distance, 'distance');
    if (_parts.any((p) => 1 - p.k * distance <= 1e-12)) return null;
    return _offset(distance);
  }

  SegmentChain _offset(double d) =>
      d == 0 ? this : SegmentChain._([for (final p in _parts) p.offset(d)]);
  void appendTo(Path path, {bool moveTo = false, bool reverse = false}) {
    if (moveTo) {
      final p = reverse ? end : start;
      path.moveTo(p.dx, p.dy);
    }
    if (reverse) {
      for (final p in _parts.reversed) {
        p.slice(1, 0).append(path);
      }
    } else {
      for (final p in _parts) {
        p.append(path);
      }
    }
  }

  late final List<CornerSegment> _canonical = [
    for (final p in _parts) ...p.canonical
  ];
}

// Same interior-crossing rule as geometryIntersection. Bounds prune most
// pairs before solving the two supporting curves. Tangent contact is allowed.
bool _nativeCross(List<_Span> spans) {
  final ordered = spans.where((s) => s.length > 0).toList()
    ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
  bool interior(double t) => t > 1e-8 && t < 1 - 1e-8;
  for (int i = 0; i < ordered.length; i++) {
    final a = ordered[i], x = a.bounds;
    for (int j = i + 1; j < ordered.length; j++) {
      final b = ordered[j], y = b.bounds;
      if (y.left > x.right) break;
      if (y.bottom < x.top || y.top > x.bottom) continue;
      if (a.k == 0 && b.k == 0) {
        if (geometryIntersection(a.a, a.b, b.a, b.b) != null) return true;
        continue;
      }
      for (final p in _meet(a, b)) {
        final u = a.parameter(p), v = b.parameter(p);
        if (interior(u) &&
            interior(v) &&
            geometryCross(a.tangent(u), b.tangent(v)).abs() > 1e-9) {
          return true;
        }
      }
    }
  }
  return false;
}

bool _inside(double t) => t >= -1e-8 && t <= 1 + 1e-8;
double? _hitSupport(SegmentChain side, bool previous, _Span support) {
  double? best;
  for (var i = 0; i < side.pieceCount; i++) {
    final part = side._parts[i];
    for (final pt in _meet(part, support)) {
      final t = part.parameter(pt);
      if (!_inside(t)) continue;
      final s = side._starts[i] + t.clamp(0.0, 1.0) * part.length;
      final d = previous ? side.length - s : s;
      if (best == null || d < best) best = d;
    }
  }
  return best;
}

// Intersections of infinite supporting curves. Callers select the finite
// branch using each primitive's own signed parameter and orientation.
List<Offset> _meet(_Span a, _Span b) {
  if (a.k == 0 && b.k == 0) {
    final det = geometryCross(a.t, b.t);
    if (det.abs() < geometryAngleTolerance) return const [];
    return [a.a + a.t * (geometryCross(b.a - a.a, b.t) / det)];
  }
  if (b.k == 0) return _meet(b, a);
  if (a.k == 0) {
    final z = b.center - a.a, p = a.a + a.t * geometryDot(z, a.t);
    final dist = geometryCross(z, a.t).abs();
    final h2 = (b.radius - dist) * (b.radius + dist);
    if (h2 < -1e-10 * math.max(1.0, b.radius)) return const [];
    if (h2 <= 0) return [p];
    final h = a.t * math.sqrt(h2);
    return [p + h, p - h];
  }
  final z = b.center - a.center, d = z.distance, r = a.radius, s = b.radius;
  if (d <= 1e-12 || d > r + s + 1e-9 || d < (r - s).abs() - 1e-9) {
    return const [];
  }
  final x = (d + (r - s) * (r + s) / d) / 2, unit = z / d;
  final p = a.center + unit * x, h2 = (r - x) * (r + x);
  if (h2 <= 0) return [p];
  final h = geometryLeft(unit) * math.sqrt(h2);
  return [p + h, p - h];
}
