import 'dart:math' as math;
import 'package:any_borders/any_borders.dart';
import 'package:any_borders/src/geometry_diagnostics.dart';
import 'package:flutter/painting.dart' hide BoxBorder, BoxDecoration;
import 'package:flutter_test/flutter_test.dart';

// ignore: avoid_relative_lib_imports
import '../example/lib/custom_corner.dart';
import 'support/curved_regressions.dart';

const side = Side(width: 4, align: 0, color: Color(0xff224466));
const line = Line();
const sBend = Biarc(startTangent: Offset(40, 90), endTangent: Offset(40, 90));
const arc = Arc.sweep(math.pi / 6);

Contour shape(List<Point> points) => Contour(
    background: null,
    backgroundBase: ShapeBase.shapeBorder,
    clipBase: ShapeBase.shapeBorder,
    shadowBase: ShapeBase.outerBorder,
    points: points);
Point p(Offset at,
        {Corner corner = const RoundedCorner(),
        Side paint = side,
        Segment segment = line,
        Corner? outer,
        Corner? inner}) =>
    Point(
        point: at,
        shape: corner,
        side: paint,
        segment: segment,
        outer: outer,
        inner: inner);

Contour fixture(Corner corner,
    {bool incoming = true,
    bool outgoing = true,
    Corner? inner,
    Corner? outer,
    Side first = side,
    Side second = side}) {
  final v = 100 - 50 * math.sqrt(3);
  return shape([
    p(Offset(-50, incoming ? v : 0),
        segment: incoming ? arc : line, paint: first),
    p(Offset.zero,
        corner: corner,
        segment: outgoing ? arc : line,
        paint: second,
        inner: inner,
        outer: outer),
    p(Offset(outgoing ? -v : 0, 50)),
    p(const Offset(-60, 60))
  ]);
}

class _StraightOnly extends BevelCorner {
  const _StraightOnly({super.p = 9, super.n = 9}) : super.elliptical();
  @override
  CornerGeometry get geometry => const _StraightGeometry();
  @override
  _StraightOnly copyWith({double? p, double? n, CornerConverter? converter}) =>
      _StraightOnly(p: p ?? this.p, n: n ?? this.n);
}

class _StraightGeometry extends CornerGeometry {
  const _StraightGeometry();
  @override
  ResolvedCorner resolve(Corner corner, CornerFrame frame) =>
      const BevelCornerGeometry().resolve(corner, frame);
  @override
  ResolvedCorner buildBoundary(ResolvedCorner source, Corner parameters,
          CornerFrame shifted, double previousDistance, double nextDistance) =>
      resolve(parameters, shifted);
}

void main() {
  test('biarc tween stays on the forward branch in both directions', () {
    expect(checkBiarcTween(), 202);
  });

  test('a crossing biarc sample falls back only during interpolation', () {
    const size = Size(100, 60);
    BoxDecoration box(Offset start) => BoxDecoration(
        border: BoxBorder(
            sides: side,
            profiles: BoxBorderProfiles(
                top: SegmentProfile(Biarc(
                    startTangent: start, endTangent: const Offset(0, -1))))));
    final a = box(const Offset(1, 0)), b = box(const Offset(0, 1));
    for (final (begin, end) in [(a, b), (b, a)]) {
      final tween = DecorationTween(begin: begin, end: end);
      final sample = tween.lerp(.5);
      // The same authored outline remains an error outside a tween.
      expect(() => shape(sample.points(Offset.zero & size, null)),
          throwsArgumentError);
      final c = sample.buildContour(size, null);
      expect(c.sideLength, end.buildContour(size, null).sideLength);
      expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
    }
  });

  test(
      'providers can intersect finite pieces and choose the closest contact from either end',
      () {
    final side = line.resolve(Offset.zero, const Offset(100, 0));
    final cross = line.resolve(const Offset(25, -10), const Offset(25, 10));
    final a = side.pieceAt(0), b = cross.pieceAt(0);
    final p = a.supportIntersections(b).single;
    expect(p, const Offset(25, 0));
    expect(a.fractionAt(p), .25);
    expect(b.fractionAt(p), .5);
    expect(a.fractionAt(const Offset(-20, 0)), isNull);
    expect(side.lineContact(p, const Offset(0, 1), fromEnd: true), 75);
    expect(side.circleContact(p, 5), closeTo(20, .0001));
    expect(side.circleContact(p, 5, fromEnd: true), closeTo(70, .0001));
    expect(() => side.lineContact(p, Offset.zero), throwsArgumentError);
    expect(() => side.circleContact(p, -1), throwsArgumentError);
    final chain = const Arc.sweep(math.pi * 1.5)
        .resolve(Offset.zero, const Offset(20, 0));
    expect(chain.pieceCount, 2);
    final first = chain.pieceAt(0);
    expect(chain.pieceStart(1), first.length);
    expect(chain.pieceStart(2), chain.length);
    expect(first.offset(1 / first.curvature), isNull);
    expect(() => first.offset(double.nan), throwsArgumentError);
    final parallel = first.offset(2)!;
    expect(
        (first.pointAt(.3) - parallel.pointAt(.3)).distance, closeTo(2, .0001));
    expect(parallel.supportError(parallel.pointAt(.4)), closeTo(0, .0001));
  });

  test('fixed positions and segments are reused while side values change', () {
    final a = p(Offset(200, 120), segment: sBend);
    final b =
        p(Offset(200, 120), segment: sBend, paint: side.copyWith(width: 12));
    final at = Point.lerp([a], [b], .008335)!.single;
    expect(at.point, same(a.point));
    expect(at.segment, same(sBend));
    expect(at.side.width, closeTo(4 + 8 * .008335, 1e-10));

    final moving =
        Point.lerp([a], [p(const Offset(400, 120), segment: sBend)], .008335)!
            .single;
    expect(moving.point.dx, closeTo(200 + 200 * .008335, 1e-10));
    expect(moving.point.dy, 120);
    expect(moving.segment, same(sBend));
  });

  test('changing biarc tangents still follow the next active point', () {
    const turn = Biarc(startTangent: Offset(0, 1), endTangent: Offset(0, 1));
    final a = [p(Offset.zero), p(const Offset(80, 0)), p(const Offset(80, 0))];
    final b = [
      p(Offset.zero, segment: turn),
      p(const Offset(0, 80)),
      p(const Offset(0, 80))
    ];
    final middle = Point.lerp(a, b, .5)!;
    final segment = middle.first.segment as Biarc;
    expect(middle[1].point, middle.last.point);
    expect(middle.last.point, const Offset(40, 40));
    expect(segment.startTangent.direction, closeTo(math.pi / 4, 1e-10));
    expect(segment.endTangent.direction, closeTo(math.pi / 4, 1e-10));
  });

  test('native biarc geometry, trimming, winding and offsets', () {
    final s = sBend.resolve(Offset.zero, const Offset(160, 0));
    expect(s.pieceCount, 2);
    expect(s.length, closeTo(201.80475923, 1e-8));
    final joint = s.length / 2;
    expect((s.pointAtDistance(joint) - const Offset(80, 0)).distance,
        lessThan(1e-9));
    expect(
        (s.tangentAtDistance(joint - 1e-8) - s.tangentAtDistance(joint + 1e-8))
            .distance,
        lessThan(1e-8));
    expect(s.range(10, 20).pieceCount, 1);
    expect(s.range(50, 128).pieceCount, 2);
    expect(s.range(50, 128).length, closeTo(78, 1e-9));
    expect(s.bounds.top, closeTo(-25.99492356, 1e-7));
    expect(s.bounds.bottom, closeTo(25.99492356, 1e-7));
    for (final d in [-18.0, 0.0, 18.0]) {
      final offset = s.range(0, 87).offset(d)!;
      expect(
          (offset.end - s.pointAtDistance(87) - s.normalAtDistance(87) * d)
              .distance,
          lessThan(1e-8));
      expect(
          (s.reversed().pointAtDistance(s.length - 87) - s.pointAtDistance(87))
              .distance,
          lessThan(1e-8));
    }
    expect(s.offset(45), isNull);
    expect(s.offset(-45), isNull);
  });

  test('degenerate and semicircle cases', () {
    const a = Offset.zero, b = Offset(100, 0);
    expect(
        const Biarc(startTangent: Offset(1, 0), endTangent: Offset(2, 0))
            .resolve(a, b)
            .isLine,
        isTrue);
    expect(
        const Biarc(startTangent: Offset(1, -1), endTangent: Offset(1, 1))
            .resolve(a, b)
            .pieceCount,
        1);
    expect(
        const Biarc(startTangent: Offset(0, 1), endTangent: Offset(0, 1))
            .resolve(a, b)
            .length,
        closeTo(50 * math.pi, 1e-9));
    expect(const Arc(bulge: 0).resolve(a, b).isLine, isTrue);
    expect(const Arc.sweep(1.5 * math.pi).resolve(a, b).pieceCount, 2);
    expect(
        () => const Arc.sweep(2 * math.pi).resolve(a, b), throwsArgumentError);
    expect(
        () => const Biarc(startTangent: Offset.zero, endTangent: Offset(1, 1))
            .resolve(a, b),
        throwsArgumentError);
    expect(() => line.resolve(a, a), throwsArgumentError);
  });

  for (final sign in [-1.0, 1.0]) {
    test('two semicircles enclose a disk in winding $sign', () {
      final curve = Arc(bulge: sign);
      final c = shape([
        p(const Offset(-50, 0), segment: curve),
        p(const Offset(50, 0), segment: curve)
      ]);
      expect(c.count, 2);
      expect(c.frames.first.winding, sign);
      expect(c.sideLength.first, closeTo(math.pi * 50, 1e-9));
      for (final (base, r) in [
        (ShapeBase.shapeBorder, 50),
        (ShapeBase.innerBorder, 48),
        (ShapeBase.outerBorder, 52),
        (ShapeBase.zeroBorder, 50)
      ]) {
        final path = c.pathFor(base);
        expect(path.contains(Offset.zero), isTrue);
        expect(path.getBounds().width, closeTo(2 * r, .01));
      }
      final ring = c.regions(backgroundMerge: false).regions.single.$2;
      expect(ring.contains(Offset.zero), isFalse);
      expect(ring.contains(const Offset(0, -50)), isTrue);
    });
  }

  test('radius 12 between radius 100 sides consumes actual arc length', () {
    final c = fixture(const RoundedCorner(radius: 12));
    final f = c.shapeCorners[1];
    expect(f.center!.dx, closeTo(-12.959481645, 1e-7));
    expect(f.center!.dy, closeTo(12.959481645, 1e-7));
    expect(c.trimsAt(0).end, closeTo(14.7804408727, 1e-7));
    expect(c.trimsAt(1).start, closeTo(14.7804408727, 1e-7));
    expect(c.innerCorners[1].circleRadius, closeTo(10, 1e-7));
    expect(c.outerCorners[1].circleRadius, closeTo(14, 1e-7));
    expect((c.innerCorners[1].center! - f.center!).distance, lessThan(1e-7));
    expect((c.outerCorners[1].center! - f.center!).distance, lessThan(1e-7));
  });

  for (final (left, right) in [(false, true), (true, false), (true, true)]) {
    for (final corner in const <Corner>[
      RoundedCorner(radius: 9),
      RoundedCorner.elliptical(p: 10, n: 6),
      BevelCorner(radius: 11),
      BevelCorner.elliptical(p: 0, n: 8),
      InverseRoundedCorner(radius: 8),
      InverseRoundedCorner.elliptical(p: 10, n: 7),
      RoundedCorner.infinity()
    ]) {
      test(
          '$left/$right ${corner.runtimeType} ${corner.p}/${corner.n} contacts and bands',
          () {
        final c = fixture(corner,
            incoming: left, outgoing: right, first: side.copyWith(width: 6));
        final f = c.shapeCorners[1];
        final a = c.segmentAt(0), b = c.segmentAt(1);
        final u = a.length - c.trimsAt(0).end, v = c.trimsAt(1).start;
        expect((a.pointAtDistance(u) - f.start).distance, lessThan(.0001));
        expect((b.pointAtDistance(v) - f.end).distance, lessThan(.0001));
        if (corner is RoundedCorner) {
          expect((a.tangentAtDistance(u) - f.tangentAt(0)).distance,
              lessThan(.0001));
          expect((b.tangentAtDistance(v) - f.tangentAt(1)).distance,
              lessThan(.0001));
        }
        if (corner is BevelCorner) {
          expect(c.trimsAt(0).end, closeTo(corner.p, 1e-7));
          expect(c.trimsAt(1).start, closeTo(corner.n, 1e-7));
        }
        if (corner is InverseRoundedCorner) {
          expect(f.center, Offset.zero);
          expect(f.end.distance, greaterThan(5));
        }
        for (final base in ShapeBase.values) {
          expect(c.pathFor(base).getBounds().isFinite, isTrue);
        }
        expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
      });
    }
  }

  test('box segments keep one side and interpolate from a line', () {
    const a = BoxDecoration(
        border: BoxBorder(sides: side, corners: RoundedCorner(radius: 6)));
    const b = BoxDecoration(
        border: BoxBorder(
            sides: side,
            corners: RoundedCorner(radius: 6),
            profiles: BoxBorderProfiles(top: SegmentProfile(sBend))));
    final tween = DecorationTween(begin: a, end: b);
    double length = 159;
    for (final t in [0.0, .1, .3, .5, .75, .9, 1.0]) {
      final c =
          tween.lerp(t).buildContour(const Size(160, 100), TextDirection.ltr);
      expect(c.count, 4);
      expect(c.sideLength.first, greaterThan(length));
      length = c.sideLength.first;
      expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
    }
    expect(length, closeTo(201.80475923, 1e-8));
  });

  test('collapsed and overrun concentric inner arcs leave a filled disk', () {
    for (final width in [50.0, 65.0]) {
      final ink = side.copyWith(width: width, align: Side.alignInside);
      final c = shape([
        for (final x in [-50.0, 50.0])
          p(Offset(x, 0), paint: ink, segment: const Arc(bulge: 1))
      ]);
      final inner = c.pathFor(ShapeBase.innerBorder);
      expect(inner.contains(Offset.zero), isFalse);
      expect(inner.getBounds().isEmpty, isTrue);
      final border = c.regions(backgroundMerge: false).regions.single.$2;
      expect(border.contains(Offset.zero), isTrue);
      expect(border.contains(const Offset(51, 0)), isFalse);
    }
  });

  test('arclength budgets handle competing infinite and large corners', () {
    for (final radius in [100.0, double.infinity]) {
      final f = RoundedCorner(radius: radius);
      final c = shape([
        p(Offset.zero, corner: f, segment: const Arc(bulge: .15)),
        p(const Offset(90, 0), corner: f),
        p(const Offset(90, 120)),
        p(const Offset(0, 120)),
      ]);
      final trims = c.trimsAt(0);
      expect(trims.start, greaterThan(10));
      expect(trims.start + trims.end,
          lessThanOrEqualTo(c.sideLength.first + 1e-6));
      expect(trims.start, closeTo(trims.end, 1e-5));
      expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
    }
  });

  test('custom provider fits actual points and respects explicit boundaries',
      () {
    final c = fixture(const NotchCorner(p: 17, n: 12),
        outer: const RoundedCorner.elliptical(p: 13, n: 10),
        inner: const BevelCorner(radius: 9));
    expect(c.trimsAt(0).end, closeTo(17, 1e-6));
    expect(c.trimsAt(1).start, closeTo(12, 1e-6));
    expect(c.shapeCorners[1].segments, hasLength(2));
    expect(c.outerCorners[1].source, isA<RoundedCorner>());
    expect(c.innerCorners[1].source, isA<BevelCorner>());
    expect(c.trimsAt(1, base: ShapeBase.innerBorder).start, closeTo(9, 1e-6));
    expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
    final auto = fixture(const NotchCorner(p: 9, n: 5));
    expect(
        auto.trimsAt(1, base: ShapeBase.outerBorder).start, closeTo(5, 1e-6));
  });

  test(
      'converter policies retain shape and adjust automatic rounded boundaries',
      () {
    for (final converter in CornerConverter.values) {
      final corner =
          RoundedCorner.elliptical(p: 10, n: 6, converter: converter);
      final c = fixture(corner, first: side.copyWith(width: 6));
      final outer = c.outerCorners[1].parameters!;
      expect(c.shapeCorners[1].source, corner);
      final expected = switch (converter) {
        CornerConverter.equal => (10, 6),
        CornerConverter.preserveRatio => (15, 9),
        CornerConverter.dynamicRatio => (12, 9),
      };
      expect(outer.p, closeTo(expected.$1, .0001));
      expect(outer.n, closeTo(expected.$2, .0001));
    }
  });

  test('smooth width change and a reversal use endpoint tangents', () {
    final smooth = shape([
      p(const Offset(-50, 0), segment: const Arc(bulge: 1)),
      p(const Offset(50, 0),
          segment: const Arc(bulge: 1), paint: side.copyWith(width: 10)),
    ]);
    expect(smooth.frames.first.parallel, isTrue);
    expect(smooth.outerCorners.first.start.dx, closeTo(-53.5, .001));
    expect(smooth.regions(backgroundMerge: false).regions, isNotEmpty);
    final reversal = shape([
      p(Offset.zero, segment: const Arc(bulge: 1)),
      p(const Offset(80, 0), corner: const RoundedCorner(radius: 5)),
      p(const Offset(80, -20)),
      p(const Offset(90, -20)),
      p(const Offset(90, 80)),
      p(const Offset(0, 80)),
    ]);
    expect(reversal.frames[1].backtracking, isTrue);
    expect(reversal.regions(backgroundMerge: false).regions, isNotEmpty);
  });

  test('prepared width tween reuses fitted source and honours nested animation',
      () {
    BoxDecoration box(double width) => BoxDecoration(
        enableCache: false,
        border: BoxBorder(
            sides: side.copyWith(width: width),
            corners: const RoundedCorner(radius: 8),
            profiles: const BoxBorderProfiles(top: SegmentProfile(arc))));
    final d = GeometryDiagnostics();
    final tween = DecorationTween(begin: box(4), end: box(12));
    const size = Size(180, 120);
    final frames = d.run(() => [
          for (final t in [.2, .4, .6, .8])
            tween.lerp(t).buildContour(size, TextDirection.ltr)
        ]);
    expect(d[GeometryWork.curves], 1);
    expect(frames[0].shapeCorners, same(frames[1].shapeCorners));
    expect(frames.last.outerCorners.first.circleRadius,
        greaterThan(frames.first.outerCorners.first.circleRadius!));
    final nested = DecorationTween(begin: tween.lerp(.5), end: box(16));
    final c = nested.lerp(.5).buildContour(size, TextDirection.ltr);
    expect(c.sides.first.width, closeTo(12, 1e-7));
    expect(c.sideLength.first, closeTo(frames.first.sideLength.first, 1e-7));
  });

  test('legacy providers require opt-in only at a curved incident join', () {
    expect(() => fixture(const _StraightOnly()), throwsUnsupportedError);
    final c = shape([
      p(Offset.zero, segment: arc),
      p(const Offset(150, 0)),
      p(const Offset(150, 100), corner: const _StraightOnly()),
      p(const Offset(0, 100)),
    ]);
    expect(c.shapeCorners[2].source, isA<_StraightOnly>());
    expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
  });

  test('a rounded override tween stays tangent to the shifted arc', () {
    BoxDecoration box(Corner? outer) => BoxDecoration(
        border: BoxBorder(
            sides: side,
            corners: const RoundedCorner(radius: 8),
            outerTopLeft: outer,
            profiles:
                const BoxBorderProfiles(top: SegmentProfile(Arc(bulge: .25)))));
    final tween = DecorationTween(
        begin: box(null), end: box(const RoundedCorner(radius: 20)));
    const center = Offset(80, 150);
    for (final t in [.01, .2, .5, .8, .99]) {
      final c =
          tween.lerp(t).buildContour(const Size(160, 100), TextDirection.ltr);
      final f = c.outerCorners.first;
      expect(f.circleRadius, closeTo(10 + 10 * t, .0001));
      final delta = f.end - center;
      expect(delta.distance, closeTo(172, .0001));
      final tangent = f.tangentAt(1);
      expect(delta.dx * tangent.dx + delta.dy * tangent.dy, closeTo(0, .0001));
    }
  });

  test('near-straight arcs approach a fillet on two lines', () {
    for (final angle in [-1e-8, -1e-6, 1e-6, 1e-8]) {
      final c = shape([
        p(Offset.zero, segment: Arc.sweep(angle)),
        p(const Offset(100, 0), corner: const RoundedCorner(radius: 12)),
        p(const Offset(100, 100)),
        p(const Offset(0, 100))
      ]);
      expect(c.shapeCorners[1].circleRadius, closeTo(12, .0001),
          reason: 'sweep $angle');
      expect(c.trimsAt(0).end, closeTo(12, .0001));
      expect(c.innerCorners[1].circleRadius, closeTo(10, .0001));
    }
  });

  test('direct and swept curved regions agree away from the boundary', () {
    for (final corner in const <Corner>[
      RoundedCorner(radius: 8),
      BevelCorner(radius: 8),
      RoundedCorner.elliptical(p: 10, n: 7),
      InverseRoundedCorner(radius: 9)
    ]) {
      Path ring(bool general) =>
          GeometryDiagnostics(forceGeneralRegions: general).run(() =>
              fixture(corner)
                  .regions(backgroundMerge: false)
                  .regions
                  .single
                  .$2);
      final direct = ring(false), swept = ring(true);
      for (double y = -3.3; y < 64; y += 2.5) {
        for (double x = -65.3; x < 5; x += 2.5) {
          final at = Offset(x, y);
          final value = direct.contains(at);
          if ([const Offset(.1, 0), const Offset(0, .1)].any((d) =>
              direct.contains(at + d) != value ||
              direct.contains(at - d) != value)) {
            continue;
          }
          expect(swept.contains(at), value, reason: '$corner at $at');
        }
      }
    }
  });

  test('default contours do no segment or interval work', () {
    final d = GeometryDiagnostics();
    d.run(() {
      const box = BoxDecoration(
          enableCache: false,
          border: BoxBorder(sides: side, corners: RoundedCorner(radius: 9)));
      box
          .buildContour(const Size(140, 90), TextDirection.ltr)
          .regions(backgroundMerge: true);
    });
    for (final w in [
      GeometryWork.curves,
      GeometryWork.curveFit,
      GeometryWork.distanceMap,
      GeometryWork.intervals,
      GeometryWork.marker
    ]) {
      expect(d[w], 0);
    }
  });
}
