import 'dart:math' as math;
import 'dart:ui';

import 'geometry/core.dart';

abstract class _StrokeMarker extends Marker {
  final double width;
  const _StrokeMarker({this.width = 2, super.fill, super.overhang});

  @override
  bool get requiresOverhangClip => false;

  @override
  void validate() {
    super.validate();
    if (!width.isFinite || width < 0) {
      throw ArgumentError.value(
          width, 'width', 'Must be finite and nonnegative.');
    }
  }

  double _span(SideFrame f) =>
      f.gap > 0 ? f.gap : math.max(f.width + 2 * overhang, 6 * width);

  @override
  bool operator ==(Object other) =>
      other is _StrokeMarker &&
      runtimeType == other.runtimeType &&
      width == other.width &&
      overhang == other.overhang &&
      fill == other.fill;
  @override
  int get hashCode => Object.hash(runtimeType, width, overhang, fill);
}

/// One or more parallel slashes centered on the resolved join.
class SlashMarker extends _StrokeMarker {
  final int count;

  /// Mirrors the slant relative to the side. On a clockwise box the default
  /// is `\` on the top and bottom and `/` on the left and right.
  final bool flip;

  const SlashMarker({
    this.count = 1,
    this.flip = false,
    super.width,
    super.overhang,
    super.fill,
  });
  const SlashMarker.doubleSlash({
    this.flip = false,
    super.width,
    super.overhang,
    super.fill,
  }) : count = 2;

  @override
  void validate() {
    super.validate();
    if (count < 1) {
      throw ArgumentError.value(count, 'count', 'Must be positive.');
    }
  }

  @override
  SlashMarker lerpTo(covariant SlashMarker other, double t) => SlashMarker(
      count: t < .5 ? count : other.count,
      flip: t < .5 ? flip : other.flip,
      width: lerpDouble(width, other.width, t)!,
      overhang: lerpDouble(overhang, other.overhang, t)!,
      fill: lerpFill(other, t));

  @override
  Path buildPath(SideFrame frame) {
    final path = Path();
    final h = frame.width / 2 + overhang, w = width / 2;
    final span = _span(frame);
    final shift = math.min(h * .45, span * .2) * (flip ? -1 : 1);
    // Keep the group centered and within the gap as the count increases.
    final step = span * .96 / (count + 1);
    for (int i = 0; i < count; i++) {
      final x = (i - (count - 1) / 2) * step;
      path.addPolygon([
        frame.at(x - shift - w, -h),
        frame.at(x - shift + w, -h),
        frame.at(x + shift + w, h),
        frame.at(x + shift - w, h)
      ], true);
    }
    return path;
  }

  @override
  bool operator ==(Object other) =>
      other is SlashMarker &&
      super == other &&
      count == other.count &&
      flip == other.flip;
  @override
  int get hashCode => Object.hash(super.hashCode, count, flip);
}

/// A single filled zigzag centered on the resolved join.
class ZigZagMarker extends _StrokeMarker {
  const ZigZagMarker({super.width, super.overhang, super.fill});

  @override
  ZigZagMarker lerpTo(covariant ZigZagMarker other, double t) => ZigZagMarker(
      width: lerpDouble(width, other.width, t)!,
      overhang: lerpDouble(overhang, other.overhang, t)!,
      fill: lerpFill(other, t));

  @override
  Path buildPath(SideFrame frame) {
    final h = frame.width / 2 + overhang, w = width / 2;
    final shift = math.min(h * .45, _span(frame) * .2);
    final line = [(0.0, -h), (shift, -h / 3), (-shift, h / 3), (0.0, h)];
    return Path()
      ..addPolygon([
        for (final (x, y) in line) frame.at(x - w, y),
        for (final (x, y) in line.reversed) frame.at(x + w, y),
      ], true);
  }
}
