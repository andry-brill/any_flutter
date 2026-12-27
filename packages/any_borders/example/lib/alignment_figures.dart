import 'dart:ui';

import 'package:any_borders/any_borders.dart';

/// The long edges of the ticket have an inset panel between two outside runs.
class TicketDecoration extends Decoration {
  const TicketDecoration({
    super.border = const Border(corners: RoundedCorner(radius: 18)),
    super.background = const Background(
        color: Color(0xffffedcf), shapeBase: ShapeBase.outerBorder),
  });

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? textDirection,
      Border border, List<double> sideOffsets) {
    final outside = Side(
        width: 12,
        align: Side.alignOutside,
        offset: sideOffsets.single,
        color: const Color(0xffc37746));
    final inside = Side(
        width: 16,
        align: Side.alignInside,
        offset: sideOffsets.single,
        color: const Color(0xff8d4935));
    Point at(double x, double y, Side side, {Corner? corner}) => point(
        Offset(bounds.left + x * bounds.width, bounds.top + y * bounds.height),
        border: border,
        side: side,
        shape: corner);
    final notch = border.corners.copyWith(p: 20, n: 20);
    final panel = border.corners.copyWith(p: 72, n: 72);
    return [
      at(0, 0, outside),
      at(.24, 0, inside, corner: panel),
      at(.76, 0, outside, corner: panel),
      at(1, 0, outside),
      at(1, .32, outside, corner: notch),
      at(.93, .5, outside, corner: notch),
      at(1, .68, outside, corner: notch),
      at(1, 1, outside),
      at(.76, 1, inside, corner: panel),
      at(.24, 1, outside, corner: panel),
      at(0, 1, outside),
      at(0, .68, outside, corner: notch),
      at(.07, .5, outside, corner: notch),
      at(0, .32, outside, corner: notch),
    ];
  }
}

/// A cut gem with alignment changes along both oblique facets.
class GemDecoration extends Decoration {
  final double rimWidth;
  final double facetWidth;

  const GemDecoration({
    this.rimWidth = 12,
    this.facetWidth = 9,
    super.border = const Border(corners: RoundedCorner(radius: 12)),
    super.background = const Background(
        color: Color(0xffece7fa), shapeBase: ShapeBase.outerBorder),
  });

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? textDirection,
      Border border, List<double> sideOffsets) {
    final rim = Side(
        width: rimWidth,
        align: Side.alignOutside,
        offset: sideOffsets.single,
        color: const Color(0xff8c80bd));
    final facet = Side(
        width: facetWidth,
        align: Side.alignInside,
        offset: sideOffsets.single,
        color: const Color(0xff554878));
    final table = Side(
        width: 10,
        align: Side.alignCenter,
        offset: sideOffsets.single,
        color: const Color(0xffb4a6d9));
    final left = bounds.topLeft + Offset(0, bounds.height * .28);
    final right = bounds.topRight + Offset(0, bounds.height * .28);
    final tip = bounds.bottomCenter;
    Point at(Offset p, Side side, {Corner? corner}) =>
        point(p, border: border, side: side, shape: corner);
    final facetJoin = border.corners.copyWith(p: 40, n: 40);
    return [
      at(bounds.topLeft + Offset(bounds.width * .19, 0), table),
      at(bounds.topRight - Offset(bounds.width * .19, 0), rim),
      at(right, rim),
      at(Offset.lerp(right, tip, .30)!, facet, corner: facetJoin),
      at(Offset.lerp(right, tip, .70)!, rim, corner: facetJoin),
      at(tip, rim),
      at(Offset.lerp(left, tip, .70)!, facet, corner: facetJoin),
      at(Offset.lerp(left, tip, .30)!, rim, corner: facetJoin),
      at(left, rim),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is GemDecoration &&
      other.rimWidth == rimWidth &&
      other.facetWidth == facetWidth &&
      super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, rimWidth, facetWidth);
}
