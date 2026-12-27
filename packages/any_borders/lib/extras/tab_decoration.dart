import 'dart:math' as math;
import 'dart:ui';

import 'package:any_borders/box_decoration.dart';
import 'package:any_borders/contour.dart';

import '../src/utils.dart';

/// Tab-shaped [Decoration] configured through a [BoxBorder].
///
/// The lower tab offsets are derived from [BoxBorder.bottomLeft] and
/// [BoxBorder.bottomRight]. The left offset uses the bottom-left corner's
/// previous-side extent, and the right offset uses the bottom-right corner's
/// next-side extent. Each reversing tip inherits that bottom corner's shape
/// and its inner and outer corner overrides.
///
/// By default the feet extend beyond the box. Set [offsetOutward] to false
/// to fit them inside, sharing at most half the box width between both feet.
///
/// The tab defines its own outline. [BoxBorder.profiles] and
/// [BoxBorder.breaks] apply only to BoxDecoration.
class TabDecoration extends Decoration {
  final bool offsetOutward;
  const TabDecoration({
    this.offsetOutward = true,
    BoxBorder border = const BoxBorder(),
    super.shadows,
    super.clipBase,
    super.shadowBase,
    super.background,
    super.enableCache,
    super.offset,
  }) : super(border: border);

  const TabDecoration.multi({
    this.offsetOutward = true,
    required List<BoxBorder> borders,
    super.primaryBorderIndex,
    super.shadows,
    super.clipBase,
    super.shadowBase,
    super.background,
    super.enableCache,
    super.offset,
  }) : super.multi(borders: borders);

  @override
  List<BoxBorder> get borders => super.borders.cast<BoxBorder>();

  @override
  BoxBorder get border => super.border as BoxBorder;

  @override
  Rect adjustBounds(
          Rect layoutBounds,
          TextDirection? textDirection,
          covariant BoxBorder border,
          double offset,
          List<double> sideOffsets) =>
      Utils.displaceBox(layoutBounds, offset,
          top: sideOffsets[0],
          right: sideOffsets[1],
          bottom: sideOffsets[2],
          left: sideOffsets[3]);

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? textDirection,
      covariant BoxBorder border, List<double> sideOffsets) {
    final resolved = border.resolvedSides;
    final sides = [
      for (var i = 0; i < resolved.length; i++)
        resolved[i].offset == sideOffsets[i]
            ? resolved[i]
            : resolved[i].copyWith(offset: sideOffsets[i]),
    ];
    // Rebuild helpers from fitted bounds and unchanged corner extents.
    if (bounds.isEmpty) return const [];
    final bottomLeftCorner = border.bottomLeft ?? border.corners;
    final bottomRightCorner = border.bottomRight ?? border.corners;

    final (leftOffset, rightOffset) = _offsets(
      bounds.width,
      bottomLeftCorner,
      bottomRightCorner,
    );

    final double firstX;
    final double leftX;
    final double rightX;
    final double lastX;

    if (offsetOutward) {
      firstX = bounds.left - leftOffset;
      leftX = bounds.left;
      rightX = bounds.right;
      lastX = bounds.right + rightOffset;
    } else {
      firstX = bounds.left;
      leftX = bounds.left + leftOffset;
      rightX = bounds.right - rightOffset;
      lastX = bounds.right;
    }

    final firstPoint = Offset(firstX, bounds.bottom);
    final leftBottomPoint = Offset(leftX, bounds.bottom);
    final leftTopPoint = Offset(leftX, bounds.top);
    final rightTopPoint = Offset(rightX, bounds.top);
    final rightBottomPoint = Offset(rightX, bounds.bottom);
    final lastPoint = Offset(lastX, bounds.bottom);

    return [
      point(
        firstPoint,
        border: border,
        shape: bottomLeftCorner,
        outer: border.outerBottomLeft,
        inner: border.innerBottomLeft,
        side: sides[2],
      ),
      point(
        leftBottomPoint,
        border: border,
        shape: border.bottomLeft,
        outer: border.outerBottomLeft,
        inner: border.innerBottomLeft,
        side: sides[3],
      ),
      point(
        leftTopPoint,
        border: border,
        shape: border.topLeft,
        outer: border.outerTopLeft,
        inner: border.innerTopLeft,
        side: sides[0],
      ),
      point(
        rightTopPoint,
        border: border,
        shape: border.topRight,
        outer: border.outerTopRight,
        inner: border.innerTopRight,
        side: sides[1],
      ),
      point(
        rightBottomPoint,
        border: border,
        shape: border.bottomRight,
        outer: border.outerBottomRight,
        inner: border.innerBottomRight,
        side: sides[2],
      ),
      point(
        lastPoint,
        border: border,
        shape: bottomRightCorner,
        outer: border.outerBottomRight,
        inner: border.innerBottomRight,
        side: sides[2],
      ),
    ];
  }

  (double, double) _offsets(
    double width,
    Corner bottomLeft,
    Corner bottomRight,
  ) {
    // Inset feet and the body share one width. Reserve half for the body
    // so even two infinite corners leave a nonzero top edge.
    final budget = offsetOutward ? width : width / 2;
    final left = _safeExtent(bottomLeft.p);
    final right = _safeExtent(bottomRight.n);

    if (!left.isFinite && !right.isFinite) {
      final half = budget / 2;
      return (half, half);
    }

    if (left.isFinite && !right.isFinite) {
      final fixed = math.min(left, budget);
      return (fixed, budget - fixed);
    }

    if (!left.isFinite && right.isFinite) {
      final fixed = math.min(right, budget);
      return (budget - fixed, fixed);
    }

    final total = left + right;
    if (total > budget) {
      final factor = budget / total;
      return (left * factor, right * factor);
    }

    return (left, right);
  }

  double _safeExtent(double extent) {
    if (!extent.isFinite) return double.infinity;
    return math.max(0.0, extent);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is TabDecoration &&
        other.offsetOutward == offsetOutward &&
        super == other;
  }

  @override
  int get hashCode => Object.hash(super.hashCode, TabDecoration, offsetOutward);
}
