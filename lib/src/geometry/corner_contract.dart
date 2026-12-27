part of 'core.dart';

/// Local guarantees for one resolved curve. Global contour checks still apply.
/// See README.md, Custom corners. Arbitrary geometry defaults to [none],
/// including geometry returned by a custom provider.
class CornerTraits {
  final bool directCandidate;
  final bool rectangularBand;
  final bool sharpSource;
  const CornerTraits(
      {this.directCandidate = false,
      this.rectangularBand = false,
      this.sharpSource = false});
  static const none = CornerTraits();
  static const direct = CornerTraits(directCandidate: true);
  static const sharpDirect =
      CornerTraits(directCandidate: true, sharpSource: true);
  static const rectangle =
      CornerTraits(directCandidate: true, rectangularBand: true);
  static const sharpRectangle = CornerTraits(
      directCandidate: true, rectangularBand: true, sharpSource: true);
}

/// Stateless geometry policy selected by a [Corner].
/// Providers own local construction; the engine owns allocation and topology.
abstract class CornerGeometry {
  const CornerGeometry();

  /// Converts p/n to incident-edge contact lengths. The shared allocator handles
  /// parallel frames, infinity and proportional scaling before construction.
  double contactScale(Corner corner, CornerFrame frame) => 1;
  bool get retainsSingleZeroExtent => false;

  /// A provider can derive curved offsets directly from its saved state.
  /// In that case the allocator passes the reference to fitCurved without
  /// first constructing an intermediate boundary on straight rays.
  bool usesCurvedReference(ResolvedCorner reference) => false;
  ResolvedCorner resolve(Corner corner, CornerFrame frame);

  /// Optional specialization for a transition between resolved boundaries.
  /// Return null to use shared, exactly subdivided canonical curve interpolation.
  /// Preparation is lazy and reused while the endpoint point context is stable.
  CornerTransition? prepareTransition(ResolvedCorner from, ResolvedCorner to) =>
      null;

  /// Use only when these descriptors fully represent the resolved endpoints.
  /// They are already fitted; evaluation must not allocate their contacts again.
  @protected
  CornerTransition parameterTransition(Corner from, Corner to) =>
      _ParameterCornerTransition(from, to);

  /// Derive a boundary from normalized source geometry. Distances are signed
  /// along the material-facing normal (positive inward).
  /// Handles shared zero-distance and parallel-frame behavior.
  ResolvedCorner resolveBoundary(ResolvedCorner source,
      {required double previousDistance, required double nextDistance}) {
    final dp = previousDistance, dn = nextDistance;
    final frame = source.frame;
    final shifted = frame.shifted(dp, dn);
    final corner = source.parameters ?? source.source;
    if (dp == 0 && dn == 0) return source;
    if (frame.parallel) {
      if (frame.backtracking) {
        return _resolveReversal(
            source, shifted, frame._turnEdges ?? frame, dp, dn);
      }
      // The two incident edges share one contact even when their offsets
      // differ. The contour fits the bend between the resulting sloped edges.
      return resolved(source.source, shifted,
          [CornerSegment.line(shifted.vertex, shifted.vertex)],
          parameters: corner);
    }
    return corner.geometry.buildBoundary(source, corner, shifted, dp, dn);
  }

  /// Connects the two distinct offset contacts at a 180-degree turn.
  /// The signed [sweep] wraps the exposed tip from [start] to [end], in
  /// radians. Its magnitude is pi for retracing rails and smaller when a
  /// neighboring corner consumes a rail and reaches the tip at an angle.
  /// The contour splits adjacent side paints at parameter 0.5.
  @protected
  ResolvedCorner buildReversal(Corner corner, CornerFrame frame, Offset start,
          Offset end, double sweep) =>
      circularReversal(corner, frame, start, end, sweep);

  /// Circular segment with fixed contacts. Negating [sweep] recesses the arc.
  @protected
  ResolvedCorner circularReversal(Corner corner, CornerFrame frame,
          Offset start, Offset end, double sweep) =>
      _turnArc(corner, frame, start, end, sweep);

  ResolvedCorner _resolveReversal(ResolvedCorner source, CornerFrame shifted,
      CornerFrame tangents, double dp, double dn) {
    final corner = source.source;
    final start = source.start + tangents.previousNormal * dp;
    final end = source.end + tangents.nextNormal * dn;
    if (start == end) {
      return resolved(corner, shifted, [CornerSegment.line(start, end)],
          parameters: source.parameters);
    }
    final forward = -tangents.previousRay - tangents.nextRay;
    final sweep = math.pi - tangents.angle;
    final direction = geometryDot(geometryLeft(start - end), forward);
    return buildReversal(
        corner, shifted, start, end, direction >= 0 ? sweep : -sweep);
  }

  /// Nonparallel, nonzero boundary policy after the common early returns.
  @protected
  ResolvedCorner buildBoundary(ResolvedCorner source, Corner parameters,
      CornerFrame shifted, double previousDistance, double nextDistance);

  /// Providers may retain the actual reference in [ResolvedCorner.geometryState].
  ResolvedCorner resolveZeroBoundary(ResolvedCorner outer,
      {required double previousDistance, required double nextDistance}) {
    if (outer.frame.backtracking) {
      // The offsets return to one source point even when an exhausted rail
      // used the tangent of its neighbor to construct its painted contact.
      return resolve(
          outer.source, outer.frame.shifted(previousDistance, nextDistance));
    }
    final descriptor = outer.parameters ?? outer.source;
    final source = descriptor.geometry.resolve(descriptor, outer.frame);
    return descriptor.geometry.resolveBoundary(source,
        previousDistance: previousDistance, nextDistance: nextDistance);
  }

  /// Descriptor support consulted by providers, never by the contour engine.
  bool isRectangularDescriptor(Corner corner) => false;

  @protected
  CornerTraits traitsFor(Corner source, Corner? parameters, double? radius) =>
      CornerTraits.none;

  /// Trusted builder shared with built-ins. Supply finite, contiguous canonical
  /// segments. Use [ResolvedCorner] to validate arbitrary segment data.
  @protected
  ResolvedCorner resolved(
          Corner source, CornerFrame frame, List<CornerSegment> segments,
          {Corner? parameters,
          Offset? center,
          double? circleRadius,
          double tolerance = 0.001,
          Object? geometryState}) =>
      _resolved(source, frame, segments,
          parameters: parameters,
          center: center,
          circleRadius: circleRadius,
          tolerance: tolerance,
          geometryState: geometryState);

  @protected
  ResolvedCorner? resolveDegenerate(Corner corner, CornerFrame frame) {
    if (!corner.p.isFinite || !corner.n.isFinite) {
      throw ArgumentError(
          'Resolve finite corner dimensions before constructing geometry.');
    }
    if (frame.parallel ||
        (!retainsSingleZeroExtent && (corner.p <= 0 || corner.n <= 0))) {
      return resolved(
          corner, frame, [CornerSegment.line(frame.vertex, frame.vertex)],
          parameters: corner);
    }
    return null;
  }

  @protected
  List<CornerSegment> directArc(
          CornerCurve curve, double sweep, double stretch, double tolerance) =>
      _directArc(curve, sweep, stretch, tolerance);

  @protected
  List<CornerSegment> fitCurve(CornerCurve curve, double tolerance,
          {double from = 0, double to = 1}) =>
      _fit(curve, tolerance, from: from, to: to);
}

/// Prepared local interpolation selected by a geometry provider. Implementations
/// must preserve endpoint geometry and return valid curves in the current frame.
abstract class CornerTransition {
  const CornerTransition();
  ResolvedCorner resolve(CornerFrame frame, double t);
}

class _ParameterCornerTransition extends CornerTransition {
  final Corner from, to;
  const _ParameterCornerTransition(this.from, this.to);
  @override
  ResolvedCorner resolve(CornerFrame frame, double t) {
    final corner = Corner._lerpResolved(from, to, t);
    return corner.geometry.resolve(corner, frame);
  }
}

/// Immutable corner settings. Geometry is available through [geometry] and
/// [ResolvedCorner], never by interpreting these settings as path extents.
abstract class Corner {
  /// Previous-ray radius for rounded/scoop corners; ray cut length for bevels.
  final double p;

  /// Next-ray radius for rounded/scoop corners; ray cut length for bevels.
  final double n;
  const Corner({this.p = 0, this.n = 0});

  /// Required geometry implementation; custom corners select their provider here.
  CornerGeometry get geometry;

  Corner copyWith({double? p, double? n});
  Corner operator *(double factor) => copyWith(p: p * factor, n: n * factor);
  Corner lerpTo(Corner other, double t);

  static Corner lerp(Corner a, Corner b, double t) {
    if (a == b || t <= 0) return a;
    if (t >= 1) return b;
    return _LerpCorner(t: t, from: a, to: b);
  }

  static Corner _lerpResolved(Corner a, Corner b, double t) {
    if (a == b || t <= 0) return a;
    if (t >= 1) return b;
    if (a.runtimeType == b.runtimeType) return a.lerpTo(b, t);
    return t < 0.5 ? a * (1 - 2 * t) : b * (2 * t - 1);
  }
}

class _LerpCorner extends Corner {
  @override
  CornerGeometry get geometry =>
      throw StateError('Resolve interpolation before geometry.');
  final double t;
  final Corner from;
  final Corner to;
  const _LerpCorner({required this.t, required this.from, required this.to});
  @override
  Corner copyWith({double? p, double? n}) =>
      throw StateError('Resolve interpolation before geometry.');
  @override
  Corner lerpTo(Corner other, double t) =>
      throw StateError('Resolve interpolation before geometry.');
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is _LerpCorner &&
          t == other.t &&
          from == other.from &&
          to == other.to);
  @override
  int get hashCode => Object.hash(t, from, to);
}
