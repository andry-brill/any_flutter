import 'dart:math' as math;
import 'dart:ui';

import 'package:any_borders/any_borders.dart';
import 'package:any_borders/any_extras.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = Size(100, 100);
const _side = AnySide(width: 4, align: 0, color: Color(0xff145a55));
const _a = Offset.zero,
    _b = Offset(100, 0),
    _c = Offset(100, 100),
    _d = Offset(0, 100);

AnyPoint _point(Offset point,
        {AnySide side = _side,
        AnySegment segment = const AnyLine(),
        AnyCorner shape = const RoundedCorner(),
        AnyCorner? outer,
        AnyCorner? inner}) =>
    AnyPoint(
        point: point,
        side: side,
        segment: segment,
        shape: shape,
        outer: outer,
        inner: inner);

AnyContour _contour(List<AnyPoint> points) => AnyContour(
    points: points,
    background: null,
    backgroundBase: AnyShapeBase.shapeBorder,
    clipBase: AnyShapeBase.shapeBorder,
    shadowBase: AnyShapeBase.outerBorder);

class _Outline extends AnyDecoration {
  final List<AnyPoint> vertices;
  _Outline(this.vertices) : super(enableCache: false);

  @override
  List<AnyPoint> buildPoints(Rect bounds, TextDirection? direction,
          AnyBorder border, List<double> sideOffsets) =>
      vertices;

  @override
  bool operator ==(Object other) => identical(this, other);
  @override
  int get hashCode => identityHashCode(this);
}

void main() {
  test(
      'the final point in a cyclic run owns the whole outgoing edge and corner',
      () {
    const outgoing = AnySide(
        width: 8,
        align: 0,
        color: Color(0xff135bb2),
        dash: AnyDash(pattern: [12, 14]),
        end: StraightSideEnd(trim: 15));
    const hidden = AnySide(width: 12, color: Color(0xffff00ff));
    const arc = AnyArc(bulge: .2);
    final extra = _point(_a,
        side: hidden,
        shape: const BevelCorner(radius: 27),
        segment: const AnyArc(bulge: 1));
    final owner = _point(_a,
        side: outgoing,
        segment: arc,
        shape: const RoundedCorner(radius: 12),
        outer: const RoundedCorner(radius: 17),
        inner: const RoundedCorner(radius: 7));
    final points = [
      extra,
      owner,
      _point(_b),
      _point(_c),
      _point(_d),
      extra,
      extra
    ];
    final expected = _contour(points.sublist(1, 5));
    for (int start = 0; start < points.length; start++) {
      final rotated = [...points.skip(start), ...points.take(start)];
      final c = _contour(rotated);
      expect(rotated, hasLength(7));
      expect(c.count, 4);
      final i = c.sides.indexOf(outgoing);
      expect(i, isNonNegative);
      expect(c.sides[i], same(outgoing));
      expect(c.sides[(i + 3) % 4], same(_side));
      expect(c.sides, isNot(contains(hidden)));
      expect(c.segmentAt(i).length, closeTo(arc.resolve(_a, _b).length, 1e-9));
      expect(c.shapeCorners[i].circleRadius, closeTo(12, 1e-7));
      expect(c.outerCorners[i].circleRadius, closeTo(17, 1e-7));
      expect(c.innerCorners[i].circleRadius, closeTo(7, 1e-7));
      for (final base in AnyShapeBase.values) {
        expect(c.pathFor(base).getBounds(), expected.pathFor(base).getBounds());
      }
      expect(c.regions(backgroundMerge: false).regions.map((r) => r.$1.color),
          unorderedEquals([_side.color, outgoing.color]));
    }
  });

  test('only adjacent zero-length chords are removed', () {
    final points = [
      _point(_a),
      _point(const Offset(5e-13, 0)),
      _point(const Offset(2e-9, 0)),
      _point(_b),
      _point(_c),
      _point(_d)
    ];
    final c = _contour(points);
    expect(c.count, 5);
    expect(c.frames.first.vertex, points[1].point);
    expect(c.sideLength.first, closeTo(2e-9 - 5e-13, 1e-20));
    points.clear();
    expect(c.segmentAt(0).end, const Offset(2e-9, 0));
    final backtrack = _contour([
      _point(_a),
      _point(const Offset(-10, 0)),
      _point(_a),
      _point(_b),
      _point(_c),
      _point(_d)
    ]);
    expect(backtrack.count, 6);
    expect(backtrack.frames[1].backtracking, isTrue);
  });

  test(
      'resolution retains the two-arc circle and validates the resulting outline',
      () {
    const arc = AnyArc(bulge: 1);
    final circle = _contour([
      _point(_a, segment: arc),
      _point(_b),
      _point(_b, segment: arc),
      _point(_a)
    ]);
    expect(circle.count, 2);
    expect(circle.clipPath.contains(const Offset(50, 0)), isTrue);
    expect(_contour([]).count, 0);
    for (final points in [
      [_point(_a), _point(_a), _point(_a)],
      [_point(_a), _point(_b), _point(_b)],
      [_point(_a), _point(const Offset(50, 0)), _point(_b), _point(_b)],
      [_point(_a), _point(const Offset(double.nan, 0)), _point(_b), _point(_c)],
    ]) {
      expect(() => _contour(points), throwsArgumentError);
    }
  });

  test('square and play icon keep four interpolation slots in both directions',
      () {
    final square = _Outline([_point(_a), _point(_b), _point(_c), _point(_d)]);
    const tip = Offset(100, 50);
    final play = _Outline([_point(_a), _point(tip), _point(tip), _point(_d)]);
    for (final reverse in [true, false]) {
      final tween = AnyDecorationTween(
          begin: reverse ? play : square, end: reverse ? square : play);
      for (final t in [0.0, .001, .2, .49, .5, .51, .99, 1.0]) {
        final u = reverse ? 1 - t : t;
        final sample = tween.lerp(t);
        final points = sample.points(Offset.zero & _size, null);
        expect(points, hasLength(4));
        expect(points[1].point.dy, closeTo(50 * u, 1e-9));
        expect(points[2].point.dy, closeTo(100 - 50 * u, 1e-9));
        final contour = sample.buildContour(_size, null);
        expect(contour.count, u == 1 ? 3 : 4);
        if (u < 1) expect(contour.sideLength[1], closeTo(100 * (1 - u), 1e-9));
        expect(contour.clipPath.contains(_size.center(Offset.zero)), isTrue);
        expect(contour.regions(backgroundMerge: false).regions, isNotEmpty);
      }
    }
    final middle = AnyDecorationTween(begin: square, end: play).lerp(.5);
    final back = AnyDecorationTween(begin: middle, end: square).lerp(.5);
    expect(back.buildContour(_size, null).sideLength[1], 75);
  });

  test('collapsed tab feet expand without changing endpoint samples at halfway',
      () {
    AnyTabDecoration tab(double r) => AnyTabDecoration(
        border: AnyBoxBorder(
            sides: _side,
            bottomLeft: RoundedCorner(radius: r),
            bottomRight: RoundedCorner(radius: r)));
    for (final reverse in [false, true]) {
      final tween = AnyDecorationTween(
          begin: tab(reverse ? 20 : 0), end: tab(reverse ? 0 : 20));
      for (final t in [0.0, .01, .49, .5, .51, .99, 1.0]) {
        final length = (reverse ? 1 - t : t) * 20;
        final sample = tween.lerp(t);
        final points = sample.points(Offset.zero & _size, null);
        expect(points, hasLength(6));
        expect(points.first.point.dx, closeTo(-length, 1e-9));
        expect(points.last.point.dx, closeTo(100 + length, 1e-9));
        final c = sample.buildContour(_size, null);
        expect(c.count, length == 0 ? 4 : 6);
        if (length > 0) expect(c.sideLength.first, closeTo(length, 1e-9));
        expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
      }
    }
  });

  test('a growing biarc uses the direction of its nonzero chord', () {
    const bend = AnyBiarc(startTangent: Offset(1, 1), endTangent: Offset(1, 1));
    const tip = Offset(100, 50);
    final collapsed = _Outline(
        [_point(_a), _point(tip, segment: bend), _point(tip), _point(_d)]);
    final open = _Outline([_point(_a), _point(_b), _point(_c), _point(_d)]);
    for (final reverse in [true, false]) {
      final tween = AnyDecorationTween(
          begin: reverse ? open : collapsed, end: reverse ? collapsed : open);
      final middle = tween.lerp(.5).buildContour(_size, null);
      final side = middle.segmentAt(1);
      expect(side.isLine, isFalse);
      // Halfway from a 45 degree tangent to a downward vertical tangent.
      for (final s in [0.0, side.length]) {
        expect(side.tangentAtDistance(s).direction,
            closeTo(3 * math.pi / 8, 1e-9));
      }
      expect(middle.regions(backgroundMerge: false).regions, isNotEmpty);
    }
  });

  test('prepared corners stay with their authored points as indices change',
      () {
    _Outline outline(Offset first, Offset second, bool explicit) => _Outline([
          _point(_a),
          _point(first),
          _point(second),
          _point(_b),
          _point(_c,
              shape: const RoundedCorner(radius: 8),
              outer: explicit ? const RoundedCorner(radius: 18) : null,
              inner: explicit ? const RoundedCorner(radius: 14) : null),
          _point(_d, shape: const RoundedCorner(radius: 3)),
        ]);
    const x = Offset(40, -20), y = Offset(60, 20), z = Offset(50, 0);
    for (final (first, second, collapse) in [
      (x, y, .5),
      (z, z, 0.0),
      (y, x, 1.0),
    ]) {
      final start = outline(first, second, true);
      final end = collapse == 1 ? outline(z, z, false) : outline(y, x, false);
      final tween = AnyDecorationTween(begin: start, end: end);
      void check(AnyDecoration sample, double t) {
        final c = sample.buildContour(_size, null);
        expect(c.count, t == collapse ? 5 : 6);
        final i = c.count - 2;
        expect(c.frames[i].vertex, _c);
        expect(c.outerCorners[i].circleRadius, closeTo(18 - 8 * t, 1e-7));
        expect(c.innerCorners[i].circleRadius, closeTo(14 - 8 * t, 1e-7));
        expect(c.outerCorners.last.circleRadius, closeTo(5, 1e-7));
        expect(c.zeroCorners, hasLength(c.count));
      }

      // Start with the shortest layout, then reuse the same prepared tracks.
      for (final t in [collapse, .2, .5, .8, 0.0, 1.0, .5]) {
        check(tween.lerp(t), t);
      }
      check(AnyDecorationTween(begin: tween.lerp(.5), end: end).lerp(.5), .75);
    }
  });

  test('fixed duplicate runs normalize the surviving corners on every frame',
      () {
    _Outline outline(double radius) => _Outline([
          _point(_a, shape: const BevelCorner(radius: 34)),
          _point(_a, shape: RoundedCorner(radius: radius)),
          _point(_b),
          _point(_c),
          _point(_d),
          _point(_a),
        ]);
    final tween = AnyDecorationTween(begin: outline(8), end: outline(24));
    final first = tween.lerp(.25).buildContour(_size, null);
    final second = tween.lerp(.75).buildContour(_size, null);
    expect(first.frames, same(second.frames));
    expect(first.shapeCorners.first.circleRadius, closeTo(12, 1e-7));
    expect(second.shapeCorners.first.circleRadius, closeTo(20, 1e-7));
  });
}
