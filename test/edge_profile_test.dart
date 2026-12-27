import 'dart:io';
import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart' hide BoxBorder, BoxDecoration, BoxShape;
import 'package:flutter_test/flutter_test.dart';

// Exercise the example package from the root package test suite.
// ignore: avoid_relative_lib_imports
import '../example/lib/main.dart' as gallery;

// An external implementation exercises the public contract without depending
// on the built-in repeated-profile implementation.
class _CustomProfile extends EdgeProfile {
  const _CustomProfile();

  @override
  List<Point> buildPoints(double length, Side side) => [
        Point(
          point: Offset(length / 2, 7),
          side: side,
          shape: const BevelCorner(radius: 2),
        ),
      ];

  @override
  bool operator ==(Object other) => other is _CustomProfile;

  @override
  int get hashCode => runtimeType.hashCode;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(DecorationCache.clear);

  test('specific, axis, all and straight profile fallbacks', () {
    const all = StepsProfile(count: 2, depth: 8);
    const horizontal = ZigZagProfile(count: 3, depth: 6);
    const vertical = StepsProfile(count: 4, depth: 5);
    const straight = StraightProfile();
    expect(const BoxBorderProfiles().resolvedProfiles,
        [straight, straight, straight, straight]);
    expect(const BoxBorderProfiles(all: all).resolvedProfiles,
        [all, all, all, all]);
    const profiles = BoxBorderProfiles(
        all: all, horizontal: horizontal, vertical: vertical, right: straight);
    expect(profiles.resolvedProfiles,
        [horizontal, straight, horizontal, vertical]);
    expect(() => profiles.resolvedProfiles.add(all), throwsUnsupportedError);
  });

  test('steps map onto all clockwise edges with their original side ownership',
      () {
    const sides = [
      Side(width: 1),
      Side(width: 2),
      Side(width: 3),
      Side(width: 4),
    ];
    final points = BoxDecoration(
      border: BoxBorder(
        top: sides[0],
        right: sides[1],
        bottom: sides[2],
        left: sides[3],
        profiles:
            const BoxBorderProfiles(all: StepsProfile(count: 1, depth: 10)),
      ),
    ).points(const Rect.fromLTWH(10, 20, 80, 40), null);
    const expected = [
      Offset(10, 20),
      Offset(30, 20),
      Offset(30, 30),
      Offset(70, 30),
      Offset(70, 20),
      Offset(90, 20),
      Offset(90, 30),
      Offset(80, 30),
      Offset(80, 50),
      Offset(90, 50),
      Offset(90, 60),
      Offset(70, 60),
      Offset(70, 50),
      Offset(30, 50),
      Offset(30, 60),
      Offset(10, 60),
      Offset(10, 50),
      Offset(20, 50),
      Offset(20, 30),
      Offset(10, 30),
    ];
    expect(points.map((p) => p.point), expected);
    for (var i = 0; i < points.length; i++) {
      expect(points[i].side, same(sides[i ~/ 5]));
    }
  });

  test('zigzags and clearances preserve endpoints and reflect for outset', () {
    const inset =
        ZigZagProfile(count: 2, depth: 9, startClearance: 10, endClearance: 30);
    const outset = ZigZagProfile(
        count: 2,
        depth: 9,
        startClearance: 10,
        endClearance: 30,
        placement: EdgePlacement.outset);
    final a = inset.buildPoints(120, const Side());
    final b = outset.buildPoints(120, const Side());
    expect(a.map((p) => p.point), const [
      Offset(10, 0),
      Offset(30, 9),
      Offset(50, 0),
      Offset(70, 9),
      Offset(90, 0),
    ]);
    expect(
        b.map((p) => p.point), a.map((p) => Offset(p.point.dx, -p.point.dy)));
    expect(
        const ZigZagProfile(count: 1, depth: 9)
            .buildPoints(120, const Side())
            .map((p) => p.point),
        [const Offset(60, 9)]);
    expect(
        const StepsProfile(count: 1, depth: 9, placement: EdgePlacement.outset)
            .buildPoints(40, const Side())[1]
            .point,
        const Offset(10, -9));
  });

  test('generated corners do not inherit box corner or boundary overrides', () {
    const profile = StepsProfile(
        count: 1,
        depth: 10,
        corners: RoundedCorner.infinity(),
        innerCorners: BevelCorner(radius: 2));
    const d = BoxDecoration(
        border: BoxBorder(
      corners: BevelCorner(radius: 8),
      outerCorners: BevelCorner(radius: 6),
      innerCorners: RoundedCorner(radius: 3),
      topRight: RoundedCorner(radius: 4),
      profiles: BoxBorderProfiles(right: profile),
    ));
    final points = d.points(const Rect.fromLTWH(0, 0, 100, 80), null);
    expect(points[0].shape, const BevelCorner(radius: 8));
    expect(points[1].shape, const RoundedCorner(radius: 4));
    expect(points[1].outer, const BevelCorner(radius: 6));
    for (final p in points.skip(2).take(4)) {
      expect(p.shape, profile.corners);
      expect(p.outer, isNull);
      expect(p.inner, profile.innerCorners);
    }
  });

  test('profiles use fitted bounds and carry current interpolated side offsets',
      () {
    BoxDecoration decoration(double offset, double depth) => BoxDecoration(
          border: BoxBorder(
            right: Side(offset: offset, width: 3),
            profiles:
                BoxBorderProfiles(right: StepsProfile(count: 2, depth: depth)),
          ),
        );
    final tween =
        DecorationTween(begin: decoration(2, 10), end: decoration(6, 30));
    final points =
        tween.lerp(.5).points(const Rect.fromLTWH(0, 0, 100, 80), null);
    expect(points[1].point, const Offset(104, 0));
    expect(points[3].point, const Offset(84, 10));
    for (final p in points.skip(1).take(9)) {
      expect(p.side.offset, 4);
      expect(p.side.width, 3);
    }
    const square = BoxDecoration(
        border: BoxBorder(
      shape: BoxShape.square,
      right: Side(offset: 20),
      profiles: BoxBorderProfiles(right: StepsProfile(count: 1, depth: 5)),
    ));
    final fitted = square.points(const Rect.fromLTWH(0, 0, 100, 60), null);
    expect(fitted[1].point, const Offset(90, 0));
    expect(fitted[3].point, const Offset(85, 15));
  });

  test('custom profiles preserve local corners and map to physical edges', () {
    const d = BoxDecoration(
        border: BoxBorder(
      bottom: Side(offset: 3, width: 5),
      profiles: BoxBorderProfiles(bottom: _CustomProfile()),
    ));
    final points = d.points(const Rect.fromLTWH(0, 0, 100, 60), null);
    expect(points[3].point, const Offset(50, 56));
    expect(points[3].shape, const BevelCorner(radius: 2));
    expect(points[3].side.offset, 3);
    expect(points[3].side.width, 5);
  });

  test('straight and collapsed profiles keep the ordinary four-point box', () {
    for (final profile in [
      const StraightProfile(),
      const StepsProfile(count: 2, depth: 0),
      const ZigZagProfile(count: 2, depth: 0),
      const StepsProfile(
          count: 2, depth: 5, startClearance: 60, endClearance: 40),
      const ZigZagProfile(count: 2, depth: 5, startClearance: 110),
    ]) {
      final d = BoxDecoration(
          border: BoxBorder(profiles: BoxBorderProfiles(all: profile)));
      final points = d.points(const Rect.fromLTWH(0, 0, 100, 60), null);
      expect(points.map((p) => p.point), const [
        Offset.zero,
        Offset(100, 0),
        Offset(100, 60),
        Offset(0, 60),
      ]);
      expect(d.buildContour(Size.zero, null).clipPath.getBounds(), Rect.zero);
    }
  });

  test('invalid built-in settings fail at construction in release as well', () {
    for (final profile in [
      const StepsProfile(count: 0, depth: 5),
      const ZigZagProfile(count: -1, depth: 5),
      const StepsProfile(count: 1, depth: -1),
      const ZigZagProfile(count: 1, depth: double.nan),
      const StepsProfile(count: 1, depth: double.infinity),
      const StepsProfile(count: 1, depth: 5, startClearance: -1),
      const ZigZagProfile(count: 1, depth: 5, endClearance: double.infinity),
    ]) {
      expect(() => profile.buildPoints(100, const Side()), throwsArgumentError);
    }
  });

  test('profile values distinguish cache keys and multi-border geometry', () {
    BoxBorder border(double depth) => BoxBorder(
        profiles:
            BoxBorderProfiles(right: StepsProfile(count: 2, depth: depth)));
    final a = BoxDecoration(border: border(10));
    final sameValue = BoxDecoration(border: border(10));
    final b = BoxDecoration(border: border(20));
    expect(a, sameValue);
    expect(a.hashCode, sameValue.hashCode);
    expect(a, isNot(b));
    final first = a.buildContours(const Size(100, 80), null);
    expect(sameValue.buildContours(const Size(100, 80), null).single,
        same(first.single));
    final second = b.buildContour(const Size(100, 80), null);
    expect(first.single.clipPath.contains(const Offset(85, 20)), isTrue);
    expect(second.clipPath.contains(const Offset(85, 20)), isFalse);
    final layers = BoxDecoration.multi(
        borders: [border(10), border(20)], primaryBorderIndex: 1);
    expect(layers.buildContours(const Size(100, 80), null), hasLength(2));
    expect(
        layers
            .buildContour(const Size(100, 80), null)
            .clipPath
            .contains(const Offset(85, 20)),
        isFalse);
    expect(const StepsProfile(count: 2, depth: 10),
        isNot(const ZigZagProfile(count: 2, depth: 10)));
    expect(
        const StepsProfile(count: 2, depth: 10),
        isNot(const StepsProfile(
            count: 2, depth: 10, corners: RoundedCorner.infinity())));
  });

  test(
      'sharp notches and rounded turns share the normal contour/effects pipeline',
      () {
    for (final corner in [
      const RoundedCorner(),
      const RoundedCorner.infinity()
    ]) {
      final d = BoxDecoration(
        border: BoxBorder(
          sides: const Side(width: 3, color: Color(0xff102030)),
          profiles: BoxBorderProfiles(
              right: StepsProfile(count: 2, depth: 20, corners: corner)),
        ),
        background: const Background(color: Color(0xffffaacc)),
        clipBase: ShapeBase.shapeBorder,
        shadowBase: ShapeBase.shapeBorder,
      );
      final contour = d.buildContour(const Size(100, 80), null);
      for (final path in [
        contour.clipPath,
        contour.shadowPath,
        contour.backgroundPath!
      ]) {
        expect(path.contains(const Offset(90, 20)), isFalse);
        expect(path.contains(const Offset(70, 20)), isTrue);
        expect(path.contains(const Offset(90, 40)), isTrue);
      }
      // Resolve both offset boundaries and the filled border bands too.
      expect(
          contour.pathFor(ShapeBase.outerBorder).getBounds().isEmpty, isFalse);
      expect(
          contour.pathFor(ShapeBase.innerBorder).getBounds().isEmpty, isFalse);
      expect(contour.regions(backgroundMerge: false).regions, isNotEmpty);
    }
  });

  test('count changes retain the existing complete-sample midpoint fallback',
      () {
    BoxDecoration d(int count) => BoxDecoration(
            border: BoxBorder(
          profiles:
              BoxBorderProfiles(right: StepsProfile(count: count, depth: 10)),
        ));
    final tween = DecorationTween(begin: d(2), end: d(3));
    const rect = Rect.fromLTWH(0, 0, 100, 80);
    expect(tween.lerp(.49).points(rect, null), hasLength(12));
    expect(tween.lerp(.51).points(rect, null), hasLength(16));
  });

  test('centered profiles use equal inward and outward half-depths', () {
    const side = Side(width: 3);
    for (final profile in [
      const ZigZagProfile(count: 2, depth: 20, placement: EdgePlacement.center),
      const StepsProfile(count: 2, depth: 20, placement: EdgePlacement.center),
    ]) {
      final points = profile.buildPoints(80, side);
      expect(points.map((p) => p.point.dy).toSet(), containsAll([-10.0, 10.0]));
      for (var i = 0; i < points.length; i++) {
        final opposite = points[points.length - 1 - i].point;
        expect(points[i].point, Offset(80 - opposite.dx, -opposite.dy));
        expect(points[i].side, same(side));
      }
      final shape = BoxDecoration(
          border: BoxBorder(
        profiles: BoxBorderProfiles(top: profile),
      )).buildContour(const Size(80, 60), null).clipPath;
      expect(shape.getBounds(), const Rect.fromLTRB(0, -10, 80, 60));
      expect(shape.contains(const Offset(40, 30)), isTrue);
    }
    expect(
        const ZigZagProfile(
                count: 2, depth: 20, placement: EdgePlacement.center)
            .buildPoints(80, side)
            .map((p) => p.point),
        const [
          Offset(20, 0),
          Offset(30, 10),
          Offset(50, -10),
          Offset(60, 0),
        ]);
  });

  test(
      'centered zigzags support odd counts, either first direction and auto ends',
      () {
    for (final count in [1, 3, 4, 7]) {
      for (final firstInside in [true, false]) {
        final profile = ZigZagProfile(
            count: count,
            depth: 20,
            placement: EdgePlacement.center,
            firstInside: firstInside);
        final points = profile.buildPoints(180, const Side());
        final pitch = 180 / (count + 2);
        expect(points, hasLength(count + 2));
        expect(points.first.point, Offset(pitch, 0));
        expect(points.last.point, Offset(180 - pitch, 0));
        for (var i = 0; i < count; i++) {
          expect(points[i + 1].point.dx, closeTo(pitch * (i + 1.5), 1e-10));
          expect(
              points[i + 1].point.dy, (i.isEven == firstInside ? 1 : -1) * 10);
        }
      }
    }
    const a =
        ZigZagProfile(count: 7, depth: 20, placement: EdgePlacement.center);
    const b = ZigZagProfile(
        count: 7,
        depth: 20,
        placement: EdgePlacement.center,
        firstInside: false);
    expect(a, isNot(b));
    expect({a, b}, hasLength(2));
    final explicit = const ZigZagProfile(
            count: 3,
            depth: 20,
            placement: EdgePlacement.center,
            startClearance: 12,
            endClearance: 18)
        .buildPoints(180, const Side());
    expect(explicit.first.point, const Offset(12, 0));
    expect(explicit.last.point, const Offset(162, 0));
    final mixed = const ZigZagProfile(
            count: 3,
            depth: 20,
            placement: EdgePlacement.center,
            startClearance: 20)
        .buildPoints(180, const Side());
    expect(mixed.first.point, const Offset(20, 0));
    expect(mixed.last.point, const Offset(140, 0)); // Automatic half-wave = 40.
    final zero = const ZigZagProfile(
            count: 3,
            depth: 20,
            placement: EdgePlacement.center,
            startClearance: 0,
            endClearance: 0)
        .buildPoints(180, const Side());
    expect(zero, hasLength(3));
  });

  test('infinite zigzag radii remain uniform through retargeting and reversal',
      () {
    BoxDecoration decoration(double depth, {bool firstInside = true}) =>
        BoxDecoration(
            border: BoxBorder(
          corners: const RoundedCorner(radius: 5),
          profiles: BoxBorderProfiles(
              top: ZigZagProfile(
            count: 7,
            depth: depth,
            firstInside: firstInside,
            placement: EdgePlacement.center,
            corners: const RoundedCorner.infinity(),
          )),
        ));
    final a = decoration(8), b = decoration(32);
    final saved = DecorationTween(begin: a, end: b).lerp(.35);
    final retargeted = DecorationTween(begin: saved, end: decoration(18));
    final reversed =
        DecorationTween(begin: a, end: decoration(8, firstInside: false));
    for (final width in [160.0, 240.0]) {
      for (final t in [.1, .3, .5, .7, .9]) {
        for (final tween in [retargeted, reversed]) {
          final contour = tween.lerp(t).buildContour(Size(width, 80), null);
          final peaks = contour.shapeCorners.skip(2).take(7).toList();
          final amplitudes = peaks
              .map((peak) =>
                  List.generate(21, (i) => peak.pointAt(i / 20).dy.abs())
                      .reduce((a, b) => a > b ? a : b))
              .toList();
          for (final amplitude in amplitudes) {
            expect(amplitude, closeTo(amplitudes.first, .001),
                reason: 'width=$width t=$t');
          }
          expect(contour.clipPath.contains(Offset(width / 2, 40)), isTrue);
        }
      }
    }
  });

  test('centered zigzags remain symmetric after rounding and animation',
      () async {
    BoxDecoration decoration(double depth) => BoxDecoration(
          border: BoxBorder(
            corners: const RoundedCorner(radius: 10),
            sides: const Side(color: Color(0xFF386A64), width: 4, align: 0),
            profiles: BoxBorderProfiles(
                horizontal: ZigZagProfile(
              count: 7,
              depth: depth,
              placement: EdgePlacement.center,
              corners: const RoundedCorner.infinity(),
            )),
          ),
        );
    final tween = DecorationTween(begin: decoration(12), end: decoration(24));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(const Color(0xfff4f9fb), BlendMode.src);
    for (var col = 0; col < 3; col++) {
      final d = tween.lerp(col / 2);
      final contour = d.buildContour(const Size(200, 100), TextDirection.ltr);
      final shape = contour.pathFor(ShapeBase.shapeBorder);
      expect(shape.getBounds().top, lessThan(0));
      expect(shape.getBounds().bottom, greaterThan(100));
      // Seven alternating lobes plus two clearance anchors along the top edge.
      // Check resolved curves, not just the unrounded control vertices.
      final top = contour.shapeCorners.skip(1).take(9).toList();
      expect(top.first.start.dy, closeTo(0, .001));
      expect(top.last.end.dy, closeTo(0, .001));
      expect(top.first.tangentAt(0).dy, closeTo(0, .001));
      expect(top.last.tangentAt(1).dy, closeTo(0, .001));
      expect(top.first.pointAt(.5).dy, greaterThan(0));
      final heights = <double>[];
      for (var i = 0; i < top.length; i++) {
        for (var j = 0; j <= 20; j++) {
          final p = top[i].pointAt(j / 20);
          final opposite = top[top.length - 1 - i].pointAt(1 - j / 20);
          expect((p - Offset(200 - opposite.dx, opposite.dy)).distance,
              lessThan(.001),
              reason: 'frame=$col corner=$i sample=$j');
          heights.add(p.dy);
        }
      }
      final minimum = heights.reduce((a, b) => a < b ? a : b);
      final maximum = heights.reduce((a, b) => a > b ? a : b);
      expect(maximum, greaterThan(1));
      expect(minimum, closeTo(-maximum, .001));
      for (final peak in top.skip(1).take(7)) {
        final amplitude =
            List.generate(21, (i) => peak.pointAt(i / 20).dy.abs())
                .reduce((a, b) => a > b ? a : b);
        expect(amplitude, closeTo(maximum, .001));
      }
      final origin = Offset(35 + col * 250.0, 65);
      final painter = d.createBoxPainter();
      painter.paint(
          canvas,
          origin,
          const ImageConfiguration(
              size: Size(200, 100), textDirection: TextDirection.ltr));
      painter.dispose();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(770, 230);
    const preview = String.fromEnvironment('CENTERED_PROFILE_PREVIEW');
    if (preview.isNotEmpty) {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(preview).writeAsBytes(png.buffer.asUint8List());
    }
    picture.dispose();
    image.dispose();
  });

  test('gradient breaks and dashes paint endpoints and intermediate frames',
      () async {
    final examples = gallery
        .examples()
        .whereType<gallery.E>()
        .where((e) => e.title.startsWith('Gradient'))
        .toList();
    expect(examples.map((e) => e.title), ['Gradient steps', 'Gradient dash']);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(const Color(0xfff4f4f4), BlendMode.src);
    for (var row = 0; row < examples.length; row++) {
      final e = examples[row];
      final tween = DecorationTween(begin: e.begin, end: e.end);
      for (var col = 0; col < 5; col++) {
        final t = col / 4;
        final d = tween.lerp(t);
        final origin = Offset(30 + col * 240.0, 30 + row * 160.0);
        final painter = d.createBoxPainter();
        painter.paint(
            canvas,
            origin,
            const ImageConfiguration(
                size: Size(200, 100), textDirection: TextDirection.ltr));
        painter.dispose();
        final contour = d.buildContour(const Size(200, 100), TextDirection.ltr);
        expect(contour.clipPath.contains(const Offset(100, 50)), isTrue);
        final regions = contour.regions(backgroundMerge: false);
        final (fill, path) = regions.regions.single;
        if (row == 0) {
          expect(regions.overlays, hasLength(2));
          for (final (markerFill, marker) in regions.overlays) {
            final center = marker.getBounds().center;
            expect(markerFill.color, gallery.greenD);
            expect(center.dx, closeTo(100, .01));
            expect(path.contains(center), isFalse);
            // Both double slashes lean forward on screen.
            expect(marker.contains(center + const Offset(5, -4)), isTrue);
            expect(marker.contains(center + const Offset(-5, -4)), isFalse);
          }
        } else {
          expect(fill.gradient, isA<SweepGradient>());
          expect(contour.count, 4);
          expect(contour.segmentAt(0).pieceCount, 2);
          expect(contour.segmentAt(2).pieceCount, 2);
          expect(contour.segmentAt(1).isLine, isTrue);
          expect(contour.segmentAt(3).isLine, isTrue);
          for (final side in contour.sides) {
            expect(side.dash?.cap, DashCap.round);
            expect(side.dash?.flow, DashFlow.solidCorners);
          }
        }
      }
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(1240, 340);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    for (var col = 0; col < 5; col++) {
      // The page shows through the center, with blue on both sides.
      final x = 130 + col * 240;
      int red(int dx) => bytes.getUint8((80 * image.width + x + dx) * 4);
      expect(red(0), closeTo(0xf4, 2));
      expect(red(-50), lessThan(200));
      expect(red(50), closeTo(red(-50), 2));
    }
    const preview = String.fromEnvironment('PROFILE_PREVIEW');
    if (preview.isNotEmpty) {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(preview).writeAsBytes(png.buffer.asUint8List());
    }
    picture.dispose();
    image.dispose();
  });
}
