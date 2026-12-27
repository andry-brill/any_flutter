import 'dart:ui';

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart' show Axis;
import 'package:flutter_test/flutter_test.dart';

/// Deliberately independent of every built-in end class.
class _OffsetEnd extends SideEnd {
  final double outer, inner;
  final List<SideFrame> frames;
  const _OffsetEnd(this.frames,
      {required super.trim, this.outer = -3, this.inner = 3});

  @override
  _OffsetEnd copyWith({double? trim}) =>
      _OffsetEnd(frames, trim: trim ?? this.trim, outer: outer, inner: inner);

  @override
  ({double outer, double inner}) boundaryOffsets(
          {required bool isStart, required double limit}) =>
      (outer: outer, inner: inner);

  @override
  List<CornerSegment> buildSegments(SideFrame frame) {
    frames.add(frame);
    return [CornerSegment.line(frame.outer, frame.inner)];
  }
}

class _Diamond extends Marker {
  final double radius;
  const _Diamond(this.radius, {super.fill, super.overhang});

  @override
  void validate() {
    super.validate();
    if (radius <= 0) throw ArgumentError.value(radius, 'radius');
  }

  @override
  _Diamond lerpTo(covariant _Diamond other, double t) =>
      _Diamond(lerpDouble(radius, other.radius, t)!,
          fill: lerpFill(other, t),
          overhang: lerpDouble(overhang, other.overhang, t)!);

  @override
  Path buildPath(SideFrame f) => Path()
    ..addPolygon(
        [f.at(-radius, 0), f.at(0, radius), f.at(radius, 0), f.at(0, -radius)],
        true);
}

const _ink = Side(color: Color(0xff112233), width: 10, align: 0);
const _size = Size(160, 100);

Regions _regions(SideEnd end, {Marker? marker, Dash? dash}) => BoxDecoration(
        enableCache: false,
        border: BoxBorder(
            sides: _ink.copyWith(dash: dash),
            breaks: [BoxBreak.vertical(ends: end, marker: marker)]))
    .buildContour(_size, null)
    .regions(backgroundMerge: false);

void main() {
  test(
      'a third-party end can reproduce slanted cuts, including round dash subtraction',
      () {
    for (final dash in [
      null,
      const Dash(
          pattern: [130, 10],
          resizing: {},
          flow: DashFlow.restartPerSide,
          cap: DashCap.round)
    ]) {
      final frames = <SideFrame>[];
      final custom =
          _regions(_OffsetEnd(frames, trim: 12), dash: dash).regions.single.$2;
      final builtIn = _regions(const SlantedSideEnd(trim: 12), dash: dash)
          .regions
          .single
          .$2;
      expect(frames, hasLength(4));
      for (final frame in frames) {
        final s = frame.isStart ? 92.0 : 68.0;
        final right = frame.tangent.dx > 0;
        expect(frame.outer.dx, closeTo(right ? s - 3 : 160 - s + 3, .001));
        expect(frame.inner.dx, closeTo(right ? s + 3 : 160 - s - 3, .001));
      }
      for (final y in [-4.0, 0.0, 4.0, 96.0, 100.0, 104.0]) {
        for (var x = 60.25; x < 100; x += .5) {
          final p = Offset(x, y);
          expect(custom.contains(p), builtIn.contains(p), reason: 'at $p');
        }
      }
    }
  });

  test('rail offsets are independent, bounded, and finite', () {
    final frames = <SideFrame>[];
    _regions(_OffsetEnd(frames, trim: 10, outer: -1000, inner: 1));
    final end = frames.firstWhere((f) => !f.isStart && f.tangent.dx > 0);
    expect(end.outer.dx, closeTo(61, .001));
    expect(end.inner.dx, closeTo(71, .001));
    expect(() => _regions(_OffsetEnd([], trim: 10, outer: double.nan)),
        throwsArgumentError);
  });

  test('only the trim interpolates across different side end types', () {
    const a = SlantedSideEnd(trim: 4, depth: 8);
    const b = RoundedSideEnd(trim: 12);
    expect(SideEnd.lerp(a, b, .25), const SlantedSideEnd(trim: 6, depth: 8));
    expect(SideEnd.lerp(a, b, .5), const RoundedSideEnd(trim: 8));
    expect(SideEnd.lerp(a, null, .75), const SlantedSideEnd(trim: 1, depth: 8));
    expect(SideEnd.lerp(null, b, .5), const RoundedSideEnd(trim: 6));
    expect(SideEnd.lerp(a, a.copyWith(trim: 6, depth: -4), .5),
        const SlantedSideEnd(trim: 5, depth: 2));
    expect(const StraightSideEnd(trim: 4), isNot(a));
    expect(a, isNot(const StraightSideEnd(trim: 4)));
    expect(const ZigZagSideEnd.wave(trim: 5),
        const ZigZagSideEnd(trim: 5, rounding: 1));
  });

  test('slash count is a preset, distinct from a change of marker type', () {
    const cut = StraightSideEnd(trim: 16);
    const pair = SlashMarker.doubleSlash();
    expect(pair, const SlashMarker(count: 2));
    expect(pair.hashCode, const SlashMarker(count: 2).hashCode);
    expect(Marker.lerp(const SlashMarker(width: 1), pair, .5),
        const SlashMarker.doubleSlash(width: 1.5));
    expect(Marker.lerp(pair, const ZigZagMarker(), .5), const ZigZagMarker());
    for (final n in [1, 2, 3]) {
      final mask =
          _regions(cut, marker: SlashMarker(count: n)).overlays.first.$2;
      expect(mask.computeMetrics().length, n);
      expect(mask.getBounds().center.dx, closeTo(80, .001));
    }
    expect(() => _regions(cut, marker: const SlashMarker(count: 0)),
        throwsArgumentError);
    expect(() => _regions(cut, marker: const ZigZagMarker(width: -2)),
        throwsArgumentError);
  });

  test('flip mirrors the slant on both pairs of opposite edges', () {
    const cut = StraightSideEnd(trim: 16);
    const pair = SlashMarker.doubleSlash();
    const flipped = SlashMarker.doubleSlash(flip: true);
    expect(flipped, const SlashMarker(count: 2, flip: true));
    expect(flipped, isNot(pair));
    expect(Marker.lerp(pair, flipped, .49), pair);
    expect(Marker.lerp(pair, flipped, .5), flipped);

    for (final flip in [false, true]) {
      final marker = SlashMarker(flip: flip);
      final box = BoxDecoration(
        border: BoxBorder(sides: _ink, breaks: [
          BoxBreak.vertical(ends: cut, marker: marker),
          BoxBreak.horizontal(ends: cut, marker: marker),
        ]),
      );
      final overlays = box
          .buildContour(_size, null)
          .regions(backgroundMerge: false)
          .overlays;
      expect(overlays, hasLength(4));
      for (final (_, path) in overlays) {
        final center = path.getBounds().center;
        final horizontalEdge = (center.dx - _size.width / 2).abs() < .01;
        final dx = horizontalEdge ? 1.5 : 3.0;
        final dy = horizontalEdge ? 3.0 : 1.5;
        final forward = horizontalEdge ? flip : !flip;
        expect(path.contains(center + Offset(dx, -dy)), forward);
        expect(path.contains(center + Offset(-dx, -dy)), !forward);
      }
    }
  });

  test('marker subclasses own validation, path and interpolation', () {
    const a = _Diamond(4, fill: _ink);
    const b = _Diamond(16, overhang: 4, fill: Side(color: Color(0xff334455)));
    final m = Marker.lerp(a, b, .5) as _Diamond;
    expect(m.radius, 10);
    expect(m.overhang, 2);
    expect(m.fill!.color, const Color(0xff223344));
    const cut = StraightSideEnd(trim: 15);
    final path = _regions(cut, marker: m).overlays.first.$2;
    expect(path.getBounds(), const Rect.fromLTRB(70, -7, 90, 7));
    expect(
        () => _regions(cut, marker: const _Diamond(-1)), throwsArgumentError);
  });

  test('box axis presets carry one source of truth for the gap', () {
    const ends = ZigZagSideEnd.wave(trim: 10);
    const vertical = BoxBreak.vertical(ends: ends, position: .3);
    expect(vertical,
        const BoxBreak(axis: Axis.vertical, ends: ends, position: .3));
    expect(vertical.length, 20);
    expect(vertical.ends, same(ends));
    expect(
        vertical, isNot(const BoxBreak.horizontal(ends: ends, position: .3)));
  });
}
