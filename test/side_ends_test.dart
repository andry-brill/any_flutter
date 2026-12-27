import 'dart:math' as math;
import 'dart:ui';

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart' show Axis;
import 'package:flutter_test/flutter_test.dart';

import 'support/custom_effects.dart';
import 'support/side_end_regressions.dart';

const _side = AnySide(width: 10, align: 0, color: Color(0xff135e69));
const _bounds = Rect.fromLTWH(0, 0, 160, 100);
const _corner = RoundedCorner();

AnyPoint _point(Offset at,
        {AnySide side = _side,
        AnyMarker? marker,
        AnyCorner shape = _corner,
        AnySegment segment = const AnyLine()}) =>
    AnyPoint(
        point: at, side: side, marker: marker, shape: shape, segment: segment);

AnyContour _shape(List<AnyPoint> points) => AnyContour(
    background: null,
    backgroundBase: AnyShapeBase.shapeBorder,
    clipBase: AnyShapeBase.shapeBorder,
    shadowBase: AnyShapeBase.outerBorder,
    points: points);

AnyContour _split(
        {AnySideEnd? before,
        AnySideEnd? after,
        AnyMarker? marker,
        AnyPoint? extra,
        AnySide outgoing = _side}) =>
    _shape([
      _point(_bounds.topLeft, side: _side.copyWith(end: before)),
      if (extra != null) extra,
      _point(_bounds.topCenter,
          side: outgoing.copyWith(start: after), marker: marker),
      _point(_bounds.topRight),
      _point(_bounds.bottomRight),
      _point(_bounds.bottomLeft),
    ]);

AnyRegions _paint(AnyContour c) => c.regions(backgroundMerge: false);

void main() {
  test('side ends, asymmetric point markers and round dashes at DPR 1–3',
      () async {
    expect(await checkSideEnds(), 330);
  });

  test(
      'trimming each end preserves the original shape, clip, shadow and fill bounds',
      () {
    final full = _split();
    final split = _split(
        before: const StraightSideEnd(trim: 12),
        after: const StraightSideEnd(trim: 7));
    final r = _paint(split), mask = r.regions.single.$2;
    for (final x in [67.5, 68.5, 80.0, 86.5, 87.5]) {
      expect(mask.contains(Offset(x, 0)), x < 68 || x > 87);
    }
    expect(r.fillReferences!.single.getBounds(),
        _paint(full).regions.single.$2.getBounds());
    for (final base in AnyShapeBase.values) {
      expect(
          Path.combine(
                  PathOperation.xor, full.pathFor(base), split.pathFor(base))
              .computeMetrics()
              .isEmpty,
          isTrue);
    }
  });

  test('straight trims cut round dashes at the exact distance on both fills',
      () {
    const side = AnySide(
        width: 12,
        align: 0,
        color: Color(0xffcc2244),
        dash: AnyDash(pattern: [72, 12], resizing: {}, cap: AnyDashCap.round));
    final c = _shape([
      _point(_bounds.topLeft,
          side: side.copyWith(end: const StraightSideEnd(trim: 12))),
      _point(_bounds.topCenter,
          side: side.copyWith(
              start: const StraightSideEnd(trim: 20),
              color: const Color(0xff2255bb))),
      _point(_bounds.topRight, side: side),
      _point(_bounds.bottomRight, side: side),
      _point(_bounds.bottomLeft, side: side),
    ]);
    final paths = _paint(c).regions;
    expect(paths, hasLength(2));
    for (final y in [-3.0, 0.0, 3.0]) {
      expect(paths.first.$2.contains(Offset(67.99, y)), isTrue);
      expect(paths.first.$2.contains(Offset(68.01, y)), isFalse);
      expect(paths.last.$2.contains(Offset(99.99, y)), isFalse);
      expect(paths.last.$2.contains(Offset(100.01, y)), isTrue);
    }
  });

  test('point marker spans both uncut fills and survives without trims', () {
    const color = Color(0xff2266bb);
    for (final h in [0.0, 3.0]) {
      final frames = <AnySideFrame>[];
      final shape = _split(
          outgoing: _side.copyWith(color: color),
          extra: _point(_bounds.topCenter, marker: const SlashMarker()),
          marker: RecordingRect(frames, const Size(12, 40), overhang: h));
      final regions = _paint(shape);
      expect(regions.overlays.single.$1.color, color);
      final path = regions.overlays.single.$2;
      expect(path.getBounds(), Rect.fromLTRB(74, -5 - h, 86, 5 + h));
      expect(path.contains(const Offset(77, 0)), isTrue);
      expect(path.contains(const Offset(83, 0)), isTrue);
      expect(shape.regions(backgroundMerge: true), same(regions));
      expect(frames, hasLength(1));
      final frame = frames.single;
      expect(frame.center, _bounds.topCenter);
      expect(frame.tangent, const Offset(1, 0));
      expect(frame.gap, 0);
    }
  });

  test(
      'circle trims include the two owned corners and the marker follows the join',
      () {
    const cut = StraightSideEnd(trim: 12);
    final frames = <AnySideFrame>[];
    final circle = _shape([
      for (final at in [
        Offset.zero,
        const Offset(100, 0),
        const Offset(100, 100),
        const Offset(0, 100)
      ])
        _point(at,
            shape: const RoundedCorner.infinity(),
            side: at == Offset.zero
                ? _side.copyWith(start: cut, end: cut)
                : _side,
            marker: at == Offset.zero ? RecordingCircle(frames) : null),
    ]);
    final regions = _paint(circle), mask = regions.regions.single.$2;
    expect(frames.single.gap, 12);
    expect(frames.single.tangent.dx, closeTo(math.sqrt(.5), .001));
    Offset at(double distance) =>
        const Offset(50, 50) +
        Offset.fromDirection(-3 * math.pi / 4 + distance / 50, 50);
    expect((regions.overlays.single.$2.getBounds().center - at(0)).distance,
        lessThan(.01));
    for (final d in [-2.0, 1.0, 11.5, 12.5, 50.0, 67.5, 76.0, 82.0]) {
      expect(mask.contains(at(d)),
          d < 0 || d > 25 * math.pi || (d > 12 && d < 25 * math.pi - 12),
          reason: 'circle distance $d');
    }
    expect(circle.clipPath.contains(const Offset(50, 50)), isTrue);
  });

  test('end trims follow arc length on arcs and biarcs', () {
    for (final segment in const <AnySegment>[
      AnyArc(bulge: .25),
      AnyBiarc(startTangent: Offset(1, 1), endTangent: Offset(1, 1)),
    ]) {
      final c = _shape([
        _point(_bounds.topLeft,
            segment: segment,
            side: _side.copyWith(
                start: const StraightSideEnd(trim: 23),
                end: const StraightSideEnd(trim: 15))),
        _point(_bounds.topRight),
        _point(_bounds.bottomRight),
        _point(_bounds.bottomLeft)
      ]);
      final curve = c.segmentAt(0), mask = _paint(c).regions.single.$2;
      for (final d in [22.0, 24.0, curve.length - 16, curve.length - 14]) {
        expect(mask.contains(curve.pointAtDistance(d)),
            d > 23 && d < curve.length - 15);
      }
    }
  });

  test('trims consuming a side remove the paint and keep the point marker', () {
    for (final dash in [
      null,
      const AnyDash(pattern: [20, 14], cap: AnyDashCap.round)
    ]) {
      final side = _side.copyWith(dash: dash);
      final contour = _shape([
        _point(_bounds.topLeft,
            side: side.copyWith(
                start: const RoundedSideEnd(trim: 100),
                end: const SlantedSideEnd(trim: 60)),
            marker: const SlashMarker()),
        _point(_bounds.topRight, side: side),
        _point(_bounds.bottomRight, side: side),
        _point(_bounds.bottomLeft, side: side),
      ]);
      final r = _paint(contour);
      expect(r.overlays, hasLength(1));
      expect(r.regions.single.$2.contains(const Offset(80, 0)), isFalse);
      expect(r.regions.single.$2.contains(const Offset(152, 0)), isFalse);
      expect(contour.clipPath.getBounds(), _bounds);
    }
  });

  test(
      'profile trim runs once across generated segments, including during a tween',
      () {
    AnyBoxDecoration box(bool trim) => AnyBoxDecoration(
        border: AnyBoxBorder(
            sides: _side.copyWith(width: 2),
            top: trim
                ? _side.copyWith(
                    width: 2,
                    start: const StraightSideEnd(trim: 35),
                    end: const StraightSideEnd(trim: 20))
                : null,
            profiles: const AnyBoxBorderProfiles(
                top: AnyZigZagProfile(count: 4, depth: 8))));
    final tween = AnyDecorationTween(begin: box(false), end: box(true));
    for (final t in [.25, .5, .99, 1.0]) {
      final c = tween.lerp(t).buildContour(_bounds.size, null);
      final mask = _paint(c).regions.single.$2;
      final top = c.sideLength.take(c.count - 3).fold(0.0, (a, b) => a + b);
      double origin = 0;
      for (int i = 0; i < c.count - 3; i++) {
        final segment = c.segmentAt(i);
        for (double s = 2; s < segment.length - 1; s += 2) {
          final d = origin + s;
          if ((d - 35 * t).abs() < .5 || (d - top + 20 * t).abs() < .5) {
            continue;
          }
          expect(mask.contains(segment.pointAtDistance(s)),
              d > 35 * t && d < top - 20 * t,
              reason: 'progress $t segment $i distance $d');
        }
        origin += segment.length;
      }
    }
  });

  test(
      'custom ends receive independent frames and a malformed chain is rejected',
      () {
    final frames = <AnySideFrame>[];
    AnySideEnd end(double trim) => RecordingEnd(frames, trim: trim);
    final c = _split(before: end(7), after: end(11));
    _paint(c);
    expect(frames.map((f) => f.isStart), [false, true]);
    expect(frames.map((f) => f.center),
        [const Offset(73, 0), const Offset(91, 0)]);
    expect(frames.map((f) => f.width), [10, 10]);
    expect(() => _paint(_split(before: IncompleteEnd())), throwsArgumentError);
  });

  test('side and point descriptors copy, clear and tween independently', () {
    const cut = ZigZagSideEnd(trim: 10, depth: 2);
    const wave = ZigZagSideEnd.wave(trim: 14, depth: 4);
    final a = _side.copyWith(end: cut);
    final b = _side.copyWith(start: cut, end: wave);
    expect(b.copyWith(clearStart: true, clearEnd: true), _side);
    expect(a.copyWith(start: cut, end: wave), b);
    expect(a.hashCode, a.copyWith().hashCode);
    expect(a, isNot(b));
    final half = AnySide.lerp(a, b, .5);
    expect(half.start, const ZigZagSideEnd(trim: 5, depth: 2));
    expect(half.end, const ZigZagSideEnd(trim: 12, depth: 3, rounding: .5));
    final points = AnyPoint.lerp([
      _point(_bounds.topCenter,
          marker: const SlashMarker(width: 1, overhang: 2))
    ], [
      _point(_bounds.topCenter,
          marker: const SlashMarker(width: 3, overhang: 4))
    ], .5);
    expect(points!.single.marker, const SlashMarker(width: 2, overhang: 3));
    expect(
        const AnyBoxBreak(
            axis: Axis.horizontal, ends: StraightSideEnd(trim: 8)),
        const AnyBoxBreak.horizontal(ends: StraightSideEnd(trim: 8)));
  });

  test(
      'invalid trim, depth, rounding and marker settings fail during preparation',
      () {
    for (final end in const [
      StraightSideEnd(trim: -1),
      RoundedSideEnd(trim: double.nan),
      SlantedSideEnd(trim: 2, depth: double.infinity),
      ZigZagSideEnd(trim: 2, rounding: 1.2),
    ]) {
      expect(() => _split(after: end), throwsArgumentError);
    }
    expect(() => _split(marker: const SlashMarker(overhang: -2)),
        throwsArgumentError);
  });
}
