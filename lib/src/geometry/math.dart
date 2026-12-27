import 'dart:math' as math;
import 'dart:ui';

double geometryDot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;
double geometryCross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;
Offset geometryUnit(Offset a) => a.distance == 0 ? Offset.zero : a / a.distance;
Offset geometryLeft(Offset a) => Offset(-a.dy, a.dx);
double geometryAngle(Offset a, Offset b) =>
    math.atan2(geometryCross(a, b), geometryDot(a, b));
const double geometryAngleTolerance = 1e-10;

Offset geometryLineMeeting(
    Offset a, Offset u, Offset b, Offset v, Offset fallback) {
  final det = geometryCross(u, v);
  if (det.abs() <= geometryAngleTolerance * u.distance * v.distance) {
    return fallback;
  }
  return a + u * (geometryCross(b - a, v) / det);
}

(double, double, Offset)? geometryIntersection(
    Offset a, Offset b, Offset c, Offset d) {
  final ab = b - a, cd = d - c, det = geometryCross(ab, cd);
  if (det.abs() < 1e-12) return null;
  final t = geometryCross(c - a, cd) / det, u = geometryCross(c - a, ab) / det;
  if (t <= 1e-8 || t >= 1 - 1e-8 || u <= 1e-8 || u >= 1 - 1e-8) return null;
  return (t, u, a + ab * t);
}

// A scalar intersection solver for the exceptional non-circular offsets.
// Refine sign changes and bracket stationary contacts separately.
Iterable<double> geometryRoots(double Function(double) f,
    {int count = 64}) sync* {
  var u = 0.0, fu = f(0), older = fu;
  if (fu.abs() < 1e-9) yield 0;
  for (var i = 1; i <= count; i++) {
    final v = i / count, fv = f(v);
    if (fv.abs() < 1e-9) yield v;
    if (fu * fv < 0) {
      var lo = u, hi = v;
      for (int j = 0; j < 48; j++) {
        final mid = (lo + hi) / 2;
        if (f(mid) * fu > 0) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      yield (lo + hi) / 2;
    } else if (i > 1 && fu.abs() < older.abs() && fu.abs() < fv.abs()) {
      var lo = u - 1 / count, hi = v;
      for (int j = 0; j < 48; j++) {
        final x = (2 * lo + hi) / 3, y = (lo + 2 * hi) / 3;
        if (f(x).abs() < f(y).abs()) {
          hi = y;
        } else {
          lo = x;
        }
      }
      if (f((lo + hi) / 2).abs() < 1e-8) yield (lo + hi) / 2;
    }
    older = fu;
    u = v;
    fu = fv;
  }
}
