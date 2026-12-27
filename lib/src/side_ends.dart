import 'dart:math' as math;
import 'dart:ui';

import 'geometry/core.dart';

/// A flat cut across the fitted side.
class StraightSideEnd extends AnySideEnd {
  const StraightSideEnd({required super.trim});

  @override
  StraightSideEnd copyWith({double? trim}) =>
      StraightSideEnd(trim: trim ?? this.trim);

  @override
  bool get requiresClipping => false;

  @override
  List<AnyCornerSegment> buildSegments(AnySideFrame frame) =>
      [AnyCornerSegment.line(frame.outer, frame.inner)];

  @override
  bool operator ==(Object other) =>
      other is StraightSideEnd &&
      other.runtimeType == runtimeType &&
      trim == other.trim;
  @override
  int get hashCode => Object.hash(runtimeType, trim);
}

/// The two contacts move in opposite directions along the side rails.
class SlantedSideEnd extends StraightSideEnd {
  final double depth;
  const SlantedSideEnd({required super.trim, this.depth = 3});

  @override
  void validate() {
    super.validate();
    if (!depth.isFinite) {
      throw ArgumentError.value(depth, 'depth', 'Must be finite.');
    }
  }

  @override
  SlantedSideEnd copyWith({double? trim, double? depth}) =>
      SlantedSideEnd(trim: trim ?? this.trim, depth: depth ?? this.depth);

  @override
  SlantedSideEnd lerpTo(covariant SlantedSideEnd other, double t) =>
      SlantedSideEnd(
          trim: lerpDouble(trim, other.trim, t)!,
          depth: lerpDouble(depth, other.depth, t)!);

  @override
  ({double outer, double inner}) boundaryOffsets(
          {required bool isStart, required double limit}) =>
      (outer: -depth, inner: depth);

  @override
  bool operator ==(Object other) =>
      other is SlantedSideEnd && super == other && depth == other.depth;
  @override
  int get hashCode => Object.hash(super.hashCode, depth);
}

/// A semicircle extending into the gap, compressed for short trims.
class RoundedSideEnd extends AnySideEnd {
  const RoundedSideEnd({required super.trim});

  @override
  RoundedSideEnd copyWith({double? trim}) =>
      RoundedSideEnd(trim: trim ?? this.trim);

  @override
  List<AnyCornerSegment> buildSegments(AnySideFrame frame) {
    final depth = math.min(frame.width / 2, math.min(trim, frame.gap));
    final along = frame.tangent * (frame.isStart ? -depth : depth);
    final across = frame.inner - frame.center;
    final tip = frame.center + along;
    const k = .5522847498307936;
    return [
      AnyCornerSegment(
          frame.outer, frame.outer + along * k, tip - across * k, tip),
      AnyCornerSegment(
          tip, tip + across * k, frame.inner + along * k, frame.inner),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is RoundedSideEnd &&
      other.runtimeType == runtimeType &&
      trim == other.trim;
  @override
  int get hashCode => Object.hash(runtimeType, trim);
}

/// A two-bend cut. [rounding] ranges from 0 (sharp) to 1 (smooth).
class ZigZagSideEnd extends AnySideEnd {
  final double depth, rounding;
  const ZigZagSideEnd({required super.trim, this.depth = 3, this.rounding = 0});
  const ZigZagSideEnd.wave({required super.trim, this.depth = 3})
      : rounding = 1;

  @override
  void validate() {
    super.validate();
    if (!depth.isFinite || !rounding.isFinite || rounding < 0 || rounding > 1) {
      throw ArgumentError(
          'Zigzag depth must be finite and rounding must be in [0, 1].');
    }
  }

  @override
  ZigZagSideEnd copyWith({double? trim, double? depth, double? rounding}) =>
      ZigZagSideEnd(
          trim: trim ?? this.trim,
          depth: depth ?? this.depth,
          rounding: rounding ?? this.rounding);

  @override
  ZigZagSideEnd lerpTo(covariant ZigZagSideEnd other, double t) =>
      ZigZagSideEnd(
          trim: lerpDouble(trim, other.trim, t)!,
          depth: lerpDouble(depth, other.depth, t)!,
          rounding: lerpDouble(rounding, other.rounding, t)!);

  @override
  bool get requiresClipping => false;

  @override
  List<AnyCornerSegment> buildSegments(AnySideFrame frame) {
    final d = depth.clamp(-frame.gap * .45, frame.gap * .45);
    final a = frame.outer, b = frame.inner;
    final p = frame.at(d, -frame.width * .16),
        q = frame.at(-d, frame.width * .16);
    final r = rounding / 2;
    if (r == 0) {
      return [
        AnyCornerSegment.line(a, p),
        AnyCornerSegment.line(p, q),
        AnyCornerSegment.line(q, b)
      ];
    }
    // Express each quadratic bend exactly in the shared cubic format.
    AnyCornerSegment bend(Offset prev, Offset point, Offset next) {
      final u = Offset.lerp(point, prev, r)!, v = Offset.lerp(point, next, r)!;
      return AnyCornerSegment(
          u, Offset.lerp(u, point, 2 / 3)!, Offset.lerp(v, point, 2 / 3)!, v);
    }

    final first = bend(a, p, q), last = bend(p, q, b);
    return [
      AnyCornerSegment.line(a, first.start),
      first,
      if (first.end != last.start) AnyCornerSegment.line(first.end, last.start),
      last,
      AnyCornerSegment.line(last.end, b)
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is ZigZagSideEnd &&
      other.runtimeType == runtimeType &&
      trim == other.trim &&
      depth == other.depth &&
      rounding == other.rounding;
  @override
  int get hashCode => Object.hash(runtimeType, trim, depth, rounding);
}
