part of 'core.dart';

/// A provider can implement this in addition to [AnyCornerGeometry] to
/// support true curved contacts. Return null if the requested size cannot
/// fit on this local branch. The allocator retries at a smaller size.
abstract interface class AnyCurvedCornerGeometry {
  AnyCornerFit? fitCurved(AnyCornerFitContext context);
}

/// Distances run back from the end of the previous side and forward from
/// the start of the next side. They are independent of projected ray extents.
class AnyCornerFit {
  final AnyResolvedCorner corner;
  final double previousConsumed, nextConsumed;
  const AnyCornerFit(this.corner, this.previousConsumed, this.nextConsumed);
}

/// The two incident sides in traversal order, before the corner is cut.
/// A non-null reference denotes an automatic boundary of a fitted corner.
class AnyCornerFitContext {
  final AnyCorner settings;
  final AnyCornerFrame frame;
  final AnySegmentChain previous, next;
  final AnyResolvedCorner? reference;
  final double previousDistance, nextDistance;
  const AnyCornerFitContext._(this.settings, this.frame, this.previous,
      this.next, this.reference, this.previousDistance, this.nextDistance);

  Offset previousPoint(double s) => previous._point(previous.length - s);
  Offset nextPoint(double s) => next._point(s);
  Offset previousTangent(double s) => previous._tangent(previous.length - s);
  Offset nextTangent(double s) => next._tangent(s);
}
