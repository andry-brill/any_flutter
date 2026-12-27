// Run this same file on both revisions with flutter test --no-pub.
// Keep time-based checks out of the ordinary correctness suite.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart' hide BoxBorder, BoxDecoration;
import 'package:flutter_test/flutter_test.dart';

// ignore: avoid_relative_lib_imports
import '../../example/lib/main.dart' as gallery;
import '../support/direct_geometry_fixtures.dart';

void main() {
  test('straight border CPU workloads', () {
    final results = <String, double>{};
    void measure(String label, int samples, void Function(int) work) {
      for (int i = 0; i < samples; i++) {
        work(i);
      }
      final runs = <double>[];
      for (int pass = 0; pass < 7; pass++) {
        final watch = Stopwatch()..start();
        for (int i = 0; i < samples; i++) {
          work(i);
        }
        watch.stop();
        runs.add(watch.elapsedMicroseconds / samples);
      }
      runs.sort();
      results[label] = runs[3];
    }

    const size = Size(200, 120);
    const side = Side(width: 6, color: Color(0xff224466));
    const box = BoxDecoration(border: BoxBorder(sides: side));
    const round = BoxDecoration(
        border: BoxBorder(sides: side, corners: RoundedCorner(radius: 28)));
    for (final f in directGeometryFixtures().where((f) => f.ordinary)) {
      measure(f.name, 700, (_) => f.build().regions(backgroundMerge: false));
    }
    final tween = DecorationTween(begin: box, end: round);
    measure(
        'persistent tween',
        1500,
        (i) => tween
            .lerp((i % 60 + .5) / 60)
            .buildContour(size, TextDirection.ltr)
            .regions(backgroundMerge: true));
    measure(
        'cached geometry',
        10000,
        (_) => round
            .buildContour(size, TextDirection.ltr)
            .regions(backgroundMerge: true));
    final painter = round.createBoxPainter();
    const config =
        ImageConfiguration(size: size, textDirection: TextDirection.ltr);
    measure('cached paint', 2000, (i) {
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), Offset.zero, config);
      recorder.endRecording().dispose();
    });
    painter.dispose();

    // Match browser_animation.dart. Resolve endpoints outside the timed loop.
    final examples = gallery.examples().whereType<gallery.E>().toList();
    const bounds = Rect.fromLTWH(0, 0, 200, 120);
    final endpoints = [
      for (final i in [0, 1, 2, 3, 6, 11])
        (
          examples[i].begin.points(bounds, TextDirection.ltr),
          examples[i].end.points(bounds, TextDirection.ltr)
        ),
    ];
    var sum = 0.0;
    measure('point interpolation (24 vertices)', 4800, (i) {
      final t = (i % 120 + .5) / 120;
      for (final (a, b) in endpoints) {
        final points = Point.lerp(a, b, t)!;
        sum += points[i % points.length].side.width;
      }
    });
    expect(sum, isPositive);
    print('STRAIGHT_US ${jsonEncode(results)}');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
