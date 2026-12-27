import 'dart:math' as math;
import 'dart:ui';
import '../utils.dart';
import '../geometry/core.dart';
import '../geometry/math.dart';
import 'corner_converter.dart';

/// A circular fillet when p == n, including at non-right-angle vertices.
/// Elliptical settings scale the two rays of the unit circular fillet.
class RoundedCorner extends AnyCorner {
  final CornerConverter converter;
  const RoundedCorner(
      {double radius = 0, this.converter = CornerConverter.base})
      : super(p: radius, n: radius);
  const RoundedCorner.elliptical(
      {super.p = 0, super.n = 0, this.converter = CornerConverter.base});
  const RoundedCorner.infinity({this.converter = CornerConverter.base})
      : super(p: double.infinity, n: double.infinity);
  @override
  AnyCornerGeometry get geometry => const RoundedCornerGeometry();

  @override
  RoundedCorner copyWith({double? p, double? n, CornerConverter? converter}) =>
      RoundedCorner.elliptical(
          p: p ?? this.p,
          n: n ?? this.n,
          converter: converter ?? this.converter);
  @override
  RoundedCorner lerpTo(covariant RoundedCorner other, double t) => copyWith(
      p: lerpDouble(p, other.p, t),
      n: lerpDouble(n, other.n, t),
      converter: AnyUtils.pickLerp(converter, other.converter, t));
  @override
  bool operator ==(Object other) =>
      other is RoundedCorner &&
      p == other.p &&
      n == other.n &&
      converter == other.converter;
  @override
  int get hashCode => Object.hash(runtimeType, p, n, converter);
}

/// Geometry implementation for [RoundedCorner].
class RoundedCornerGeometry extends AnyCornerGeometry
    implements AnyCurvedCornerGeometry {
  const RoundedCornerGeometry();

  @override
  AnyCornerTransition? prepareTransition(
      AnyResolvedCorner from, AnyResolvedCorner to) {
    // Only exact built-in descriptors opt into this shortcut. Custom providers
    // can supply their own transition; derived non-descriptor curves use the
    // shared canonical segment route.
    final a = from.parameters, b = to.parameters;
    if (from.source.runtimeType != RoundedCorner ||
        to.source.runtimeType != RoundedCorner ||
        a?.runtimeType != RoundedCorner ||
        b?.runtimeType != RoundedCorner) {
      return null;
    }
    return parameterTransition(a!, b!);
  }

  @override
  double contactScale(AnyCorner corner, AnyCornerFrame frame) =>
      frame.cotangentHalfAngle;
  @override
  bool get retainsSingleZeroExtent => false;

  @override
  AnyCornerTraits traitsFor(
      AnyCorner source, AnyCorner? parameters, double? radius) {
    if (source.runtimeType != RoundedCorner) return AnyCornerTraits.none;
    // The usual source/parameter pair is owned by this provider. Keep that
    // constant result local, without another provider dispatch per curve.
    if (parameters?.runtimeType == RoundedCorner) {
      return source.p == 0 && source.n == 0
          ? AnyCornerTraits.sharpRectangle
          : AnyCornerTraits.rectangle;
    }
    final direct = parameters != null || radius != null && radius > 0;
    if (!direct) return AnyCornerTraits.none;
    final sharp = source.p == 0 && source.n == 0;
    final rectangle = parameters != null &&
        parameters.geometry.isRectangularDescriptor(parameters);
    return rectangle
        ? (sharp ? AnyCornerTraits.sharpRectangle : AnyCornerTraits.rectangle)
        : (sharp ? AnyCornerTraits.sharpDirect : AnyCornerTraits.direct);
  }

  @override
  AnyResolvedCorner resolve(AnyCorner settings, AnyCornerFrame frame) {
    final corner = settings as RoundedCorner;
    final sharp = resolveDegenerate(corner, frame);
    if (sharp != null) return sharp;
    final u = frame.previousRay,
        v = frame.nextRay,
        p = math.max(0.0, corner.p),
        n = math.max(0.0, corner.n);
    final centerUnit = (u + v) / geometryCross(u, v).abs();
    final startUnit = u * frame.cotangentHalfAngle - centerUnit;
    final endUnit = v * frame.cotangentHalfAngle - centerUnit;
    final startAngle = math.atan2(startUnit.dy, startUnit.dx);
    final sweep = geometryAngle(startUnit, endUnit);
    final center = frame.vertex + frame.affine(centerUnit, p, n);
    final contact = frame.cotangentHalfAngle;
    final curve = AnyCornerCurve((t) {
      if (t == 0) return frame.vertex + u * (p * contact);
      if (t == 1) return frame.vertex + v * (n * contact);
      final a = startAngle + sweep * t;
      return center + frame.affine(Offset(math.cos(a), math.sin(a)), p, n);
    }, (t) {
      final a = startAngle + sweep * t;
      final derivative =
          frame.affine(Offset(-math.sin(a), math.cos(a)), p, n) * sweep;
      if (t == 0) return -u * derivative.distance;
      if (t == 1) return v * derivative.distance;
      return derivative;
    });
    final extent = math.max(p, n) * math.max(1, frame.cotangentHalfAngle);
    final tolerance = math.max(0.001, 1e-7 * extent);
    return resolved(corner, frame,
        directArc(curve, sweep, frame.affineStretch(p, n), tolerance),
        parameters: corner,
        center: center,
        circleRadius: p == n ? p : null,
        geometryState: null,
        tolerance: tolerance);
  }

  @override
  bool isRectangularDescriptor(AnyCorner corner) =>
      corner.runtimeType == RoundedCorner;

  @override
  AnyResolvedCorner buildBoundary(AnyResolvedCorner source, AnyCorner settings,
      AnyCornerFrame shifted, double dp, double dn) {
    final corner = settings as RoundedCorner;
    final frame = source.frame;
    final converter = corner.converter;
    var p = _grow(corner.p, -frame.convexity * dn);
    var n = _grow(corner.n, -frame.convexity * dp);
    if (converter == CornerConverter.equal) {
      p = corner.p;
      n = corner.n;
    }
    if (converter == CornerConverter.preserveRatio &&
        corner.p > 0 &&
        corner.n > 0) {
      final kp = p / corner.p, kn = n / corner.n;
      final k = frame.convexity * (dp + dn) >= 0
          ? math.min(kp, kn)
          : math.max(kp, kn);
      p = corner.p * k;
      n = corner.n * k;
    }
    final c = corner.copyWith(p: p, n: n);
    final boundary = c.geometry.resolve(c, shifted);
    return resolved(source.source, shifted, boundary.segments,
        parameters: boundary.parameters,
        center: boundary.center,
        circleRadius: boundary.circleRadius,
        tolerance: boundary.tolerance);
  }

  @override
  AnyCornerFit? fitCurved(AnyCornerFitContext context) =>
      context.settings.p == context.settings.n
          ? _fitCircle(context)
          : _fitEllipse(context);

  // The original affine fillet can be reused exactly when the rays through
  // its two contacts agree on the same virtual vertex.
  (Offset, AnyCornerFrame)? _contactEquation(
      AnyCornerFitContext context, double p, double n) {
    final settings = context.settings, frame = context.frame;
    final u = context.previousTangent(p), v = context.nextTangent(n);
    final f = AnyCornerFrame.fromEdges(frame.vertex, u, v, frame.winding);
    if (f.parallel || f.convexity != frame.convexity) return null;
    final c = f.cotangentHalfAngle;
    final a = context.previousPoint(p) + u * (settings.p * c);
    final b = context.nextPoint(n) - v * (settings.n * c);
    return (a - b, AnyCornerFrame.fromEdges((a + b) / 2, u, v, frame.winding));
  }

  AnyCornerFit? _roundAt(AnyCornerFitContext context, double p, double n) {
    final settings = context.settings, frame = context.frame;
    final eq = _contactEquation(context, p, n);
    if (eq == null ||
        eq.$1.distance >
            1e-7 * math.max(1.0, math.max(settings.p, settings.n))) {
      return null;
    }
    final c = settings.geometry.resolve(settings, eq.$2);
    if ((c.start - context.previousPoint(p)).distance > c.tolerance / 4 ||
        (c.end - context.nextPoint(n)).distance > c.tolerance / 4) {
      return null;
    }
    return AnyCornerFit(
        resolved(context.reference?.source ?? settings, frame, c.segments,
            center: c.center,
            circleRadius: c.circleRadius,
            parameters: settings,
            tolerance: c.tolerance),
        p,
        n);
  }

  // A circular fillet is the intersection of the two loci of centers.
  // Test finite arc extents after projection to avoid the far circle root.
  AnyCornerFit? _fitCircle(AnyCornerFitContext context) {
    final settings = context.settings, frame = context.frame;
    final previous = context.previous, next = context.next;
    final r = settings.p, d = frame.convexity * frame.winding * r;
    AnyCornerFit? best;
    double cost = double.infinity;
    for (int i = previous.pieceCount - 1; i >= 0; i--) {
      final a = previous.pieceAt(i),
          base = previous.length - previous.pieceStart(i + 1);
      if (base > cost) break;
      final aa = a.offset(d);
      if (aa == null) continue;
      for (int j = 0; j < next.pieceCount; j++) {
        final b = next.pieceAt(j);
        if (base + next.pieceStart(j) > cost) break;
        final bb = b.offset(d);
        if (bb == null) continue;
        for (final center in aa.supportIntersections(bb)) {
          final u = aa.fractionAt(center), v = bb.fractionAt(center);
          if (u == null || v == null) continue;
          final p = base + a.length * (1 - u);
          final n = next.pieceStart(j) + b.length * v;
          if (p + n >= cost) continue;
          final fit = _roundAt(context, p, n);
          if (fit != null) {
            best = fit;
            cost = p + n;
          }
        }
      }
    }
    return best;
  }

  AnyCornerFit? _fitEllipse(AnyCornerFitContext context) {
    final settings = context.settings, frame = context.frame;
    final previous = context.previous, next = context.next;
    final scale = frame.cotangentHalfAngle;
    for (int i = previous.pieceCount - 1; i >= 0; i--) {
      final a = previous.pieceAt(i);
      final lo = previous.length - previous.pieceStart(i + 1),
          hi = lo + a.length;
      for (int j = 0; j < next.pieceCount; j++) {
        final b = next.pieceAt(j),
            min = next.pieceStart(j),
            max = min + b.length;
        // The contact tangents rotate by -k dp and k dn. Differentiate
        // tan(|turn|/2) on this primitive pair, keeping its turn sign.
        AnyCornerFit? solve(double p, double n) {
          for (var it = 0; it < 22; it++) {
            final eq = _contactEquation(context, p, n);
            if (eq == null) break;
            final e = eq.$1, f = eq.$2;
            if (e.distance < 1e-8) return _roundAt(context, p, n);
            final u = -f.previousRay, v = f.nextRay, c = f.cotangentHalfAngle;
            final deriv = f.convexity * f.winding * (1 + c * c) / 2;
            final w = (u * settings.p + v * settings.n) * deriv;
            final dx =
                -u + (w - geometryLeft(u) * (settings.p * c)) * a.curvature;
            final dy =
                -v + (w + geometryLeft(v) * (settings.n * c)) * b.curvature;
            final det = geometryCross(dx, dy);
            if (det.abs() < 1e-13) break;
            final dp = -geometryCross(e, dy) / det,
                dn = -geometryCross(dx, e) / det;
            var step = 1.0;
            while (step > 1e-6) {
              final x = (p + dp * step).clamp(lo, hi),
                  y = (n + dn * step).clamp(min, max);
              final trial = _contactEquation(context, x, y);
              if (trial != null &&
                  trial.$1.distanceSquared < e.distanceSquared) {
                p = x;
                n = y;
                break;
              }
              step *= .5;
            }
            if (step <= 1e-6) break;
          }
          return null;
        }

        final seed = solve((settings.p * scale).clamp(lo, hi),
            (settings.n * scale).clamp(min, max));
        if (seed != null) return seed;
        // Subdivide the angular domain when a tangent is parallel or the
        // straight seed points at the wrong branch.
        for (final f in const [.5, .125, .875]) {
          for (final g in const [.5, .125, .875]) {
            final hit = solve(lo + a.length * f, min + b.length * g);
            if (hit != null) return hit;
          }
        }
      }
    }
    return null;
  }
}

double _grow(double r, double distance) {
  if (distance <= 0) return math.max(0, r + distance);
  if (r >= distance) return r + distance;
  final q = r / distance - 1;
  return r + distance * (1 + q * q * q);
}
