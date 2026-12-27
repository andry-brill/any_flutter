import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart' hide BoxBorder, BoxDecoration;
import 'package:flutter_test/flutter_test.dart';

import 'support/custom_effects.dart';
import 'support/curved_regressions.dart';
import 'support/round_dash_regressions.dart';

class _Image extends DecorationImage {
  final _Capture capture = _Capture();
  _Image() : super(image: const AssetImage('unused'));
  @override
  DecorationImagePainter createPainter(ui.VoidCallback onChanged) => capture;
}

class _Capture implements DecorationImagePainter {
  Rect? paintRect;
  Path? clip;
  @override
  void paint(Canvas canvas, Rect rect, Path? clipPath,
      ImageConfiguration configuration,
      {double blend = 1, BlendMode blendMode = BlendMode.srcOver}) {
    paintRect = rect;
    clip = clipPath;
  }

  @override
  void dispose() {}
}

const ink = Color(0xff224466);
const paint = Side(width: 8, color: ink, align: 0);
const size = Size(160, 100);

Contour box(Side side,
        {List<BoxBreak> breaks = const [],
        Corner corner = const RoundedCorner(),
        BoxBorderProfiles profiles = const BoxBorderProfiles()}) =>
    BoxDecoration(
            border: BoxBorder(
                sides: side,
                corners: corner,
                breaks: breaks,
                profiles: profiles),
            background: const Background(color: ink))
        .buildContour(size, TextDirection.ltr);

void main() {
  test('layer insertion and removal retain the profiled edge and its break',
      () {
    const base = BoxDecoration();
    const layered = BoxDecoration.multi(borders: [
      BoxBorder(),
      BoxBorder(
          sides: paint,
          profiles: BoxBorderProfiles(top: ZigZagProfile(count: 3, depth: 8)),
          breaks: [
            BoxBreak.vertical(
                ends: StraightSideEnd(trim: 10), marker: SlashMarker())
          ]),
    ]);
    for (final (begin, end) in [(base, layered), (layered, base)]) {
      final frame = DecorationTween(begin: begin, end: end).lerp(.5);
      final layer = frame.buildContours(size, null).last;
      expect(layer.count, greaterThan(4));
      expect(layer.sides.first.width, 4);
      final regions = layer.regions(backgroundMerge: false);
      expect(regions.overlays, hasLength(2));
      expect(
          regions.regions.single.$2.contains(const Offset(80, 100)), isFalse);
      expect(regions.regions.single.$2.contains(const Offset(60, 100)), isTrue);
    }
  });

  test('round caps cross corner splits on uniform, mixed and folded borders',
      () async {
    expect(await checkRoundDashRegressions(), 70);
  });

  test(
      'round caps can wrap onto the previous fill but respect breaks and restarts',
      () {
    for (final restart in [false, true]) {
      for (final cut in [false, true]) {
        final side = paint.copyWith(
            width: 10,
            dash: Dash(
                pattern: const [18, 14],
                resizing: const {},
                phase: 30,
                cap: DashCap.round,
                flow: restart ? DashFlow.restartPerSide : DashFlow.continuous));
        const blue = Color(0xff0000ff);
        final left = side.copyWith(
            color: blue, end: cut ? const StraightSideEnd(trim: 3) : null);
        final c = BoxDecoration(
                border: BoxBorder(
                    sides: side,
                    left: left,
                    corners: const RoundedCorner(radius: 18)))
            .buildContour(const Size(154, 132), TextDirection.ltr);
        final r = c.regions(backgroundMerge: false);
        final a = c.shapeCorners.first.pointAt(.44),
            b = c.shapeCorners.first.pointAt(.56);
        final top = r.regions.firstWhere((p) => p.$1.color == ink).$2;
        final other = r.regions.firstWhere((p) => p.$1.color == blue).$2;
        expect(top.contains(b), isTrue);
        expect(other.contains(b), isFalse);
        expect(top.contains(a), isFalse);
        expect(other.contains(a), !restart && !cut,
            reason: 'restart=$restart cut=$cut');
      }
    }
  });

  test('unequal round dashes stay inside their original paint areas', () {
    final horizontal = paint.copyWith(
        width: 10, dash: const Dash(pattern: [18, 14], cap: DashCap.round));
    final vertical = horizontal.copyWith(
        width: 26, align: Side.alignInside, color: const Color(0xff0000ff));
    final c = BoxDecoration(
            border:
                BoxBorder(sides: horizontal, right: vertical, left: vertical))
        .buildContour(const Size(120, 78), TextDirection.ltr);
    final r = c.regions(backgroundMerge: false);
    expect(r.regions, hasLength(2));
    for (final (index, region) in r.regions.indexed) {
      final mask = region.$2, owner = r.fillReferences![index];
      // Avoid sampling exactly on the shared line from (0,-5) to (26,5).
      for (double x = -6.23; x < 127; x += 1) {
        for (double y = -6.41; y < 85; y += 1) {
          final p = Offset(x, y);
          if (!mask.contains(p)) continue;
          expect(owner.contains(p), isTrue, reason: 'side $index at $p');
          expect(r.regions[1 - index].$2.contains(p), isFalse,
              reason: 'two fills at $p');
        }
      }
    }
  });

  test('trims grow from zero while discrete effects switch at the midpoint',
      () {
    const dash = Dash(pattern: [12, 6]);
    const end = StraightSideEnd(trim: 8);
    final decorated = paint.copyWith(dash: dash, end: end);
    const plain = BoxDecoration(border: BoxBorder(sides: paint));
    final marked = BoxDecoration(
        border: BoxBorder(sides: decorated, breaks: const [
      BoxBreak.horizontal(
          ends: StraightSideEnd(trim: 8), marker: SlashMarker.doubleSlash())
    ]));
    for (final reverse in [false, true]) {
      final tween = DecorationTween(
          begin: reverse ? marked : plain, end: reverse ? plain : marked);
      for (final t in [.49, .5, .51]) {
        final c = tween.lerp(t).buildContour(size, TextDirection.ltr);
        final enabled = reverse ? t < .5 : t >= .5;
        expect(c.sides.first.dash, enabled ? dash : null);
        expect(
            c.sides.first.end!.trim, closeTo(8 * (reverse ? 1 - t : t), 1e-9));
        expect(c.regions(backgroundMerge: false).overlays,
            hasLength(enabled ? 2 : 0));
      }
    }
  });

  test('render curved dashes and paired gaps at DPR 1–3', () async {
    expect(await checkCurvedRegressions(), 105);
  });

  test('dashes bypass the solid ring shortcut and keep paths intact', () {
    final full = box(paint);
    final c = box(paint.copyWith(dash: const Dash(pattern: [16, 8])));
    final r = c.regions(backgroundMerge: true);
    expect(r.background, isNotNull);
    final path = r.regions.single.$2;
    expect(path.contains(const Offset(10, 0)), isTrue);
    expect(path.contains(const Offset(20, 0)), isFalse);
    expect(path.contains(const Offset(25, 0)), isTrue);
    for (final base in ShapeBase.values) {
      expect(c.pathFor(base).getBounds(), full.pathFor(base).getBounds());
    }
    expect(c.shadowPath.getBounds(), full.shadowPath.getBounds());
    expect(c.clipPath.getBounds(), full.clipPath.getBounds());
    expect(r.fillReferences!.single.getBounds(),
        full.regions(backgroundMerge: false).regions.single.$2.getBounds());
  });

  test('phase continues across a paint change and can restart', () {
    for (final flow in const [
      DashFlow.continuous,
      DashFlow.restartPerSide,
    ]) {
      final p = paint.copyWith(dash: Dash(pattern: const [12, 12], flow: flow));
      final r = const Color(0xffcc1122);
      final c = BoxDecoration(
              border: BoxBorder(sides: p, right: p.copyWith(color: r)))
          .buildContour(size, TextDirection.ltr);
      final right = c
          .regions(backgroundMerge: false)
          .regions
          .firstWhere((e) => e.$1.color == r)
          .$2;
      expect(right.contains(const Offset(160, 3)),
          flow == DashFlow.restartPerSide);
      expect(right.contains(const Offset(160, 10)), isTrue);
    }
  });

  test('round ends extend by half width and odd patterns alternate', () {
    final flat = box(paint.copyWith(dash: const Dash(pattern: [12])));
    final rounded = box(
        paint.copyWith(dash: const Dash(pattern: [12], cap: DashCap.round)));
    expect(
        flat
            .regions(backgroundMerge: false)
            .regions
            .single
            .$2
            .contains(const Offset(14, 0)),
        isFalse);
    final p = rounded.regions(backgroundMerge: false).regions.single.$2;
    expect(p.contains(const Offset(14, 0)), isTrue);
    expect(p.contains(const Offset(18, 0)), isFalse);
    expect(p.contains(const Offset(25, 0)), isTrue);
  });

  test('biarc cuts share the same normal and never restart at a joint', () {
    const segment =
        Biarc(startTangent: Offset(40, 90), endTangent: Offset(40, 90));
    final c = box(
        paint.copyWith(
            width: 36, dash: const Dash(pattern: [87, 28], resizing: {})),
        profiles: const BoxBorderProfiles(top: SegmentProfile(segment)));
    final path = c.regions(backgroundMerge: false).regions.single.$2,
        s = c.segmentAt(0);
    for (final d in [-16.0, 0.0, 16.0]) {
      for (final x in [85.0, 89.0, 103.0, 118.0]) {
        final at = s.pointAtDistance(x) + s.normalAtDistance(x) * d;
        expect(path.contains(at), x < 87 || x > 115, reason: 's=$x d=$d');
      }
    }
  });

  test('a closed two-arc disk carries phase across the seam', () {
    const arc = Arc(bulge: 1);
    const corner = RoundedCorner();
    final side =
        paint.copyWith(dash: const Dash(pattern: [15, 10], resizing: {}));
    final c = Contour(
        background: null,
        backgroundBase: ShapeBase.shapeBorder,
        shadowBase: ShapeBase.outerBorder,
        clipBase: ShapeBase.innerBorder,
        points: [
          for (final x in [-50.0, 50.0])
            Point(point: Offset(x, 0), shape: corner, side: side, segment: arc)
        ]);
    final p = c.regions(backgroundMerge: false).regions.single.$2;
    for (int i = 0; i < 30; i++) {
      final s = i * 10 + 2.0;
      expect(
          p.contains(Offset.fromDirection(math.pi + s / 50, 50)), s % 25 < 15,
          reason: 's=$s');
    }
  });

  test('opposite breaks use the same fitted coordinates with different corners',
      () {
    final c = const BoxDecoration(
        border: BoxBorder(
            sides: paint,
            topRight: RoundedCorner(radius: 24),
            bottomLeft: BevelCorner(radius: 10),
            breaks: [
          BoxBreak.horizontal(position: .4, ends: StraightSideEnd(trim: 6))
        ])).buildContour(size, TextDirection.ltr);
    final p = c.regions(backgroundMerge: false).regions.single.$2;
    for (final x in [0.0, 160.0]) {
      expect(p.contains(Offset(x, 32)), isTrue);
      expect(p.contains(Offset(x, 40)), isFalse);
      expect(p.contains(Offset(x, 48)), isTrue);
    }
    expect(p.contains(const Offset(80, 0)), isTrue);
  });

  test('gap overrides a dash without moving the later pattern', () {
    final c =
        box(paint.copyWith(dash: const Dash(pattern: [16, 8])), breaks: const [
      BoxBreak.vertical(position: 32 / 160, ends: StraightSideEnd(trim: 5)),
      BoxBreak.vertical(position: 37 / 160, ends: StraightSideEnd(trim: 6))
    ]);
    final p = c.regions(backgroundMerge: false).regions.single.$2;
    expect(p.contains(const Offset(25, 0)), isTrue);
    expect(p.contains(const Offset(32, 0)), isFalse);
    expect(p.contains(const Offset(39, 0)), isFalse);
    expect(p.contains(const Offset(46, 0)), isFalse);
    expect(p.contains(const Offset(52, 0)), isTrue);
  });

  test('marker overhang, offset, independent fill and zero bounds', () {
    const custom = Side(color: Color(0xff00ff00));
    for (final h in [0.0, 5.0]) {
      final c = box(paint, breaks: [
        BoxBreak.horizontal(
            ends: const ZigZagSideEnd(trim: 9),
            marker: SlashMarker.doubleSlash(fill: custom, overhang: h))
      ]);
      final regions = c.regions(backgroundMerge: false);
      expect(regions.overlays, hasLength(2));
      final marker = regions.overlays.first;
      expect(marker.$1, custom);
      expect(marker.$2.getBounds().width, closeTo(8 + 2 * h, .01));
      expect(
          regions
              .withOffset(const Offset(3, 5))
              .overlays
              .first
              .$2
              .getBounds()
              .left,
          closeTo(marker.$2.getBounds().left + 3, .01));
      expect(c.clipPath.getBounds(), box(paint).clipPath.getBounds());
    }
  });

  test('custom end and marker paths receive local contacts', () {
    final cuts = <SideFrame>[], marks = <SideFrame>[];
    final c = box(paint, breaks: [
      BoxBreak.vertical(
          ends: RecordingEnd(cuts, trim: 12), marker: RecordingCircle(marks))
    ]);
    final r = c.regions(backgroundMerge: true);
    expect(r.overlays, hasLength(2));
    expect(cuts, hasLength(4));
    expect(marks, hasLength(2));
    expect(c.regions(backgroundMerge: true), same(r));
  });

  test('explicit breaks clip nearby round caps without moving later dashes',
      () {
    final c = box(
        paint.copyWith(dash: const Dash(pattern: [10, 10], cap: DashCap.round)),
        breaks: const [
          BoxBreak.vertical(position: 15 / 160, ends: StraightSideEnd(trim: 4))
        ]);
    final path = c.regions(backgroundMerge: false).regions.single.$2;
    expect(path.contains(const Offset(9, 0)), isTrue);
    expect(path.contains(const Offset(12, 0)), isFalse);
    expect(path.contains(const Offset(18, 0)), isFalse);
    expect(path.contains(const Offset(21, 0)), isTrue);
  });

  test('linked gaps clip at the ends of the two opposing edges', () {
    final c = box(paint, breaks: const [
      BoxBreak.horizontal(position: .05, ends: StraightSideEnd(trim: 14))
    ]);
    final p = c.regions(backgroundMerge: false).regions.single.$2;
    for (final x in [0.0, 160.0]) {
      expect(p.contains(Offset(x, 10)), isFalse);
      expect(p.contains(Offset(x, 23)), isTrue);
    }
  });

  test('multiple profiles restart dashes only at the owning box edge', () {
    const zigzag = ZigZagProfile(count: 4, depth: 8);
    final c = box(
        paint.copyWith(
            dash: const Dash(
                pattern: [18, 15],
                resizing: {},
                flow: DashFlow.restartPerSide)),
        profiles: const BoxBorderProfiles(top: zigzag));
    final path = c.regions(backgroundMerge: false).regions.single.$2;
    var distance = 0.0;
    expect(c.count, greaterThan(6));
    for (int i = 0; i < c.count - 3; i++) {
      final s = c.segmentAt(i);
      final at = s.length / 2;
      final pos = (distance + at) % 33;
      if ((pos - 18).abs() > 1 && pos > 1 && pos < 32) {
        expect(path.contains(s.pointAtDistance(at)), pos < 18,
            reason: 'piece $i');
      }
      distance += s.length;
    }
    expect(path.contains(const Offset(160, 8)), isTrue);
  });

  test('a partial dash paints a gradient in full side coordinates', () async {
    const gradient =
        LinearGradient(colors: [Color(0xff000000), Color(0xffffffff)]);
    const d = BoxDecoration(
        border: BoxBorder(
            top: Side(
                width: 8,
                gradient: gradient,
                dash: Dash(pattern: [48, 300], resizing: {}))));
    final recorder = ui.PictureRecorder();
    final painter = d.createBoxPainter();
    painter.paint(Canvas(recorder), const Offset(16, 12),
        const ImageConfiguration(size: size, textDirection: TextDirection.ltr));
    final picture = recorder.endRecording();
    final image = await picture.toImage(200, 120);
    try {
      final pixels = (await image.toByteData())!;
      expect(pixels.getUint8((16 * 200 + 40) * 4), closeTo(39, 2));
      expect(pixels.getUint8((16 * 200 + 116) * 4 + 3), 0);
    } finally {
      image.dispose();
      picture.dispose();
      painter.dispose();
    }
  });

  test('image receives full bounds and a clipped patterned path', () {
    final image = _Image();
    final d = BoxDecoration(
        border: BoxBorder(
            top: Side(
                width: 8,
                image: image,
                dash: const Dash(pattern: [48, 300], resizing: {}))));
    final painter = d.createBoxPainter(() {});
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Offset(10, 20),
        const ImageConfiguration(size: size, textDirection: TextDirection.ltr));
    recorder.endRecording().dispose();
    painter.dispose();
    expect(image.capture.paintRect, const Rect.fromLTWH(10, 20, 160, 8));
    expect(image.capture.clip!.contains(const Offset(20, 24)), isTrue);
    expect(image.capture.clip!.contains(const Offset(80, 24)), isFalse);
  });

  test('custom overhang is bounded and both merge modes reuse the mask', () {
    final builds = <SideFrame>[];
    final c = box(paint, breaks: [
      BoxBreak.horizontal(
          ends: StraightSideEnd(trim: 9),
          marker: RecordingRect(builds, const Size(100, 6), overhang: 4))
    ]);
    final r = c.regions(backgroundMerge: false);
    expect(c.regions(backgroundMerge: true), same(r));
    expect(builds, hasLength(2));
    expect(r.overlays.first.$2.getBounds().width, closeTo(16, .001));
  });

  test('invalid descriptors fail before interval generation', () {
    for (final pattern in [
      <double>[],
      [1.0, 0.0],
      [double.nan],
      [double.infinity],
      [-1.0]
    ]) {
      expect(() => box(paint.copyWith(dash: Dash(pattern: pattern))),
          throwsArgumentError);
    }
    expect(() => box(paint.copyWith(start: const StraightSideEnd(trim: -1))),
        throwsArgumentError);
  });

  test('compatible styles tween and markers paint with the cached renderer',
      () async {
    BoxDecoration decoration(double length) => BoxDecoration(
            border: BoxBorder(
                sides: paint.copyWith(dash: Dash(pattern: [length, 5])),
                breaks: [
              BoxBreak.horizontal(
                  ends: StraightSideEnd(trim: length / 2),
                  marker: const SlashMarker.doubleSlash())
            ]));
    final m =
        DecorationTween(begin: decoration(10), end: decoration(20)).lerp(.5);
    final c = m.buildContour(size, TextDirection.ltr);
    expect(c.sides.first.dash!.pattern, [15, 5]);
    expect(c.regions(backgroundMerge: false).overlays, hasLength(2));
    for (final dpr in [1, 2, 3]) {
      final recorder = ui.PictureRecorder(),
          canvas = Canvas(recorder)..scale(dpr.toDouble());
      final renderer = m.resolveRenderer(
          ImageConfiguration(size: size, devicePixelRatio: dpr.toDouble()));
      renderer.paint(canvas, Offset.zero);
      final picture = recorder.endRecording();
      final image = await picture.toImage(160 * dpr, 100 * dpr);
      final data = await image.toByteData();
      expect(data!.getUint8(7 * dpr * 4 + 3), greaterThan(100));
      expect(data.getUint8(17 * dpr * 4 + 3), 0);
      image.dispose();
      picture.dispose();
      renderer.dispose();
    }
  });
}
