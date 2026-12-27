part of 'core.dart';

/// A provider can implement this in addition to [CornerGeometry] to
/// support true curved contacts. Return null if the requested size cannot
/// fit on this local branch. The allocator retries at a smaller size.
abstract interface class CurvedCornerGeometry {
  CornerFit? fitCurved(CornerFitContext context);
}

/// Distances run back from the end of the previous side and forward from
/// the start of the next side. They are independent of projected ray extents.
class CornerFit {
  final ResolvedCorner corner;
  final double previousConsumed, nextConsumed;
  const CornerFit(this.corner, this.previousConsumed, this.nextConsumed);
}

/// The two incident sides in traversal order, before the corner is cut.
/// A non-null reference denotes an automatic boundary of a fitted corner.
class CornerFitContext {
  final Corner settings;
  final CornerFrame frame;
  final SegmentChain previous, next;
  final ResolvedCorner? reference;
  final double previousDistance, nextDistance;
  const CornerFitContext._(
    this.settings,
    this.frame,
    this.previous,
    this.next,
    this.reference,
    this.previousDistance,
    this.nextDistance,
  );

  Offset previousPoint(double s) => previous._point(previous.length - s);
  Offset nextPoint(double s) => next._point(s);
  Offset previousTangent(double s) => previous._tangent(previous.length - s);
  Offset nextTangent(double s) => next._tangent(s);
}
