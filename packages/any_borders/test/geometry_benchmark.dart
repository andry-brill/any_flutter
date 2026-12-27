// From packages/any_borders, run fvm flutter test --no-pub test/geometry_benchmark.dart -r expanded.
// Compare medians on the same machine and SDK. Use --plain-name to isolate a workload.
// Add --dart-define=SETTLED_GEOMETRY_BENCHMARK=true for a longer warmup and 60 gallery frames per pass instead of 12.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:any_borders/src/geometry_diagnostics.dart';
import 'package:flutter/painting.dart' hide BoxBorder, BoxDecoration;
import 'package:flutter_test/flutter_test.dart';

// Use the real gallery without adding a dependency on the example app.
// ignore: avoid_relative_lib_imports
import '../example/lib/main.dart' as gallery;
import 'support/direct_geometry_fixtures.dart';

const _size = Size(200, 120);
const _side = Side(color: Color(0xff224466), width: 6, align: 0);
const _frames = 60;
const _settled = bool.fromEnvironment('SETTLED_GEOMETRY_BENCHMARK');

// Sample both sides of the midpoint, avoiding endpoint caches.
double _progress(int i, [int frames = _frames]) => (i % frames + .5) / frames;

void _measure(String name, int samples, void Function(int) work, {void Function()? setup}) {
  const warmups = _settled ? 5 : 1;
  final runs = <double>[];
  for (var pass = -warmups; pass < 5; pass++) {
    setup?.call();
    final timer = Stopwatch()..start();
    for (var i = 0; i < samples; i++) {
      work(i);
    }
    timer.stop();
    if (pass >= 0) runs.add(timer.elapsedMicroseconds / samples);
  }
  runs.sort();
  print('$name: ${runs[runs.length ~/ 2].toStringAsFixed(2)} µs/op');
}

Contour _disk(int count) {
  final angle = 2 * math.pi / count;
  return Contour(
    background: null,
    backgroundBase: ShapeBase.shapeBorder,
    clipBase: ShapeBase.innerBorder,
    shadowBase: ShapeBase.outerBorder,
    points: [
      for (var i = 0; i < count; i++)
        Point(
          point: Offset.fromDirection(angle * i, 100),
          side: _side,
          shape: const RoundedCorner(),
          segment: Arc.sweep(angle),
        ),
    ],
  );
}

void _curve(String name, Contour Function(int) build) {
  final diagnostics = GeometryDiagnostics();
  diagnostics.run(() => build(0).regions(backgroundMerge: false));
  print('$name work: ${diagnostics.counts}');
  _measure('$name prepare', _frames, build);
  // Each pass needs fresh contours so the region cache cannot hide the work.
  late List<Contour> contours;
  _measure(
    '$name regions',
    _frames,
    (i) => contours[i].regions(backgroundMerge: false),
    setup: () => contours = List.generate(_frames, build),
  );
}

void main() {
  test('isolated geometry and fallback fixtures', () {
    for (final fixture in directGeometryFixtures()) {
      _measure(fixture.name, fixture.ordinary ? 700 : 60, (_) => fixture.build().regions(backgroundMerge: false));
    }
  });

  test('straight borders and cached painting', () {
    const box = BoxDecoration(border: BoxBorder(sides: _side));
    const round = BoxDecoration(
      border: BoxBorder(sides: _side, corners: RoundedCorner(radius: 28)),
    );
    final tween = DecorationTween(begin: box, end: round);
    _measure('persistent tween', 1500, (i) {
      tween.lerp(_progress(i)).buildContour(_size, TextDirection.ltr).regions(backgroundMerge: true);
    });
    _measure(
      'cached geometry',
      10000,
      (_) => round.buildContour(_size, TextDirection.ltr).regions(backgroundMerge: true),
    );
    final painter = round.createBoxPainter();
    addTearDown(painter.dispose);
    const config = ImageConfiguration(size: _size, textDirection: TextDirection.ltr);
    _measure('cached paint', 2000, (_) {
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), Offset.zero, config);
      recorder.endRecording().dispose();
    });
  });

  test('curved border preparation and regions', () {
    const biarc = Biarc(startTangent: Offset(1, 1), endTangent: Offset(1, 1));
    BoxDecoration box({Segment segment = biarc, Side side = _side, List<BoxBreak> breaks = const []}) => BoxDecoration(
      enableCache: false,
      border: BoxBorder(
        sides: side,
        corners: const RoundedCorner(radius: 12),
        profiles: BoxBorderProfiles(top: SegmentProfile(segment)),
        breaks: breaks,
      ),
    );
    for (final n in [4, 16, 64]) {
      _curve('$n arcs', (_) => _disk(n));
    }
    const size = Size(240, 160);
    for (final (name, shape) in [
      ('arc', box(segment: const Arc(bulge: .2))),
      ('biarc', box()),
      (
        'dense dashes',
        box(
          side: _side.copyWith(dash: const Dash(pattern: [3, 2])),
        ),
      ),
      (
        'linked gaps',
        box(
          breaks: const [BoxBreak.horizontal(ends: ZigZagSideEnd(trim: 15), marker: SlashMarker.doubleSlash())],
        ),
      ),
    ]) {
      _curve(name, (_) => shape.buildContour(size, TextDirection.ltr));
    }
    final tween = DecorationTween(
      begin: box(),
      end: box(side: _side.copyWith(width: 20)),
    );
    _curve('width tween', (i) => tween.lerp(_progress(i)).buildContour(size, TextDirection.ltr));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('gallery point interpolation', () {
    const bounds = Rect.fromLTWH(0, 0, 200, 120);
    final examples = gallery.examples().whereType<gallery.E>().toList();
    final endpoints = [
      for (final i in [0, 1, 2, 3, 6, 11])
        (examples[i].begin.points(bounds, TextDirection.ltr), examples[i].end.points(bounds, TextDirection.ltr)),
    ];
    var sum = 0.0;
    _measure('point interpolation', 4800, (i) {
      final t = (i % 120 + .5) / 120;
      for (final (a, b) in endpoints) {
        final points = Point.lerp(a, b, t)!;
        sum += points[i % points.length].side.width;
      }
    });
    expect(sum, isPositive);
  });

  test('gallery animation with fresh and persistent tweens', () {
    const frames = _settled ? _frames : 12;
    final examples = gallery.examples().whereType<gallery.E>().toList();
    List<DecorationTween> tweens() => [for (final e in examples) DecorationTween(begin: e.begin, end: e.end)];
    final persistent = tweens();
    for (final reuse in [false, true]) {
      _measure('gallery frame (${reuse ? 'persistent' : 'fresh'})', frames, (i) {
        final t = _progress(i, frames);
        for (final tween in reuse ? persistent : tweens()) {
          final contours = tween.lerp(t).buildContours(const Size(200, 100), TextDirection.ltr);
          for (final contour in contours) {
            contour.regions(backgroundMerge: contours.length == 1);
          }
        }
      });
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
