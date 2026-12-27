import 'dart:math' as math;
import 'dart:ui';
import 'package:any_borders/any_borders.dart';

/// A two-segment corner. p/n are edge contact lengths; bend controls the
/// intermediate point, with 0.5 producing a straight bevel.
class NotchCorner extends Corner {
  final double bend;
  const NotchCorner({super.p = 20, super.n = 20, this.bend = 1 / 3})
      : assert(bend > 0 && bend <= 0.5);

  @override
  CornerGeometry get geometry => const NotchCornerGeometry();

  @override
  NotchCorner copyWith({double? p, double? n, double? bend}) =>
      NotchCorner(p: p ?? this.p, n: n ?? this.n, bend: bend ?? this.bend);

  @override
  NotchCorner lerpTo(covariant NotchCorner other, double t) => copyWith(
      p: lerpDouble(p, other.p, t),
      n: lerpDouble(n, other.n, t),
      bend: lerpDouble(bend, other.bend, t));

  @override
  bool operator ==(Object other) =>
      other is NotchCorner &&
      other.runtimeType == runtimeType &&
      other.p == p &&
      other.n == n &&
      other.bend == bend;
  @override
  int get hashCode => Object.hash(runtimeType, p, n, bend);
}

/// Uses only public contracts. No engine registration or changes are needed.
class NotchCornerGeometry extends CornerGeometry
    implements CurvedCornerGeometry {
  const NotchCornerGeometry();

  // Walk the two sides by physical distance. The notch retains its cut
  // lengths when the border moves to a concentric or a parallel side.
  @override
  CornerFit? fitCurved(CornerFitContext context) {
    final corner = context.settings as NotchCorner;
    if (corner.p > context.previous.length || corner.n > context.next.length) {
      return null;
    }
    final a = context.previousPoint(corner.p), b = context.nextPoint(corner.n);
    final v = context.frame.vertex;
    final bend = v + (a - v + (b - v)) * corner.bend;
    return CornerFit(
        resolved(corner, context.frame, _facets(a, bend, b),
            parameters: corner),
        corner.p,
        corner.n);
  }

  @override
  CornerTraits traitsFor(Corner source, Corner? parameters, double? radius) =>
      source.p == 0 && source.n == 0
          ? CornerTraits.sharpDirect
          : CornerTraits.direct;

  List<CornerSegment> _facets(Offset start, Offset bend, Offset end) => [
        CornerSegment.line(start, bend, to: .5),
        CornerSegment.line(bend, end, from: .5),
      ];

  @override
  ResolvedCorner buildReversal(Corner settings, CornerFrame frame, Offset start,
      Offset end, double sweep) {
    final corner = settings as NotchCorner;
    final halfChord = (start - end) / 2;
    // The circular tip rises by half the chord length times tan(sweep / 4).
    // A bend of 0.5 flattens the two facets into a single bevel.
    final rise = (1 - 2 * corner.bend) * math.tan(sweep / 4);
    final middle =
        (start + end) / 2 + Offset(-halfChord.dy, halfChord.dx) * rise;
    return resolved(corner, frame, _facets(start, middle, end));
  }

  @override
  ResolvedCorner resolve(Corner settings, CornerFrame frame) {
    final corner = settings as NotchCorner;
    final sharp = resolveDegenerate(corner, frame);
    if (sharp != null) return sharp;
    final previous = frame.previousRay * corner.p;
    final next = frame.nextRay * corner.n;
    final middle = frame.vertex + (previous + next) * corner.bend;
    return resolved(corner, frame,
        _facets(frame.vertex + previous, middle, frame.vertex + next),
        parameters: corner);
  }

  /// This example keeps cut lengths at the shifted side intersection. It is an
  /// authored boundary policy, not a constant-distance offset of the notch.
  @override
  ResolvedCorner buildBoundary(ResolvedCorner source, Corner parameters,
          CornerFrame shifted, double previousDistance, double nextDistance) =>
      parameters.geometry.resolve(parameters, shifted);
}
