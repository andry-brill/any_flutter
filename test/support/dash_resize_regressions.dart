import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart';

Iterable<Set<DashResize>> get resizeSets sync* {
  for (int bits = 0; bits < 1 << DashResize.values.length; bits++) {
    yield {
      for (final target in DashResize.values)
        if (bits & (1 << target.index) != 0) target,
    };
  }
}

// Each fixture has a known positive integer remainder. Measure the top edge
// in device pixels, independently of the engine's interval and track data.
Future<void> checkDashResize(
    AnyDashFlow flow, Set<DashResize> resizing, AnyDashCap cap) async {
  final solid = flow == AnyDashFlow.solidCorners;
  final size = Size(solid ? 190 : 170, 120);
  final side = AnySide(
    width: 4,
    align: AnySide.alignCenter,
    color: const Color(0xff137d71),
    dash: AnyDash(
        pattern: const [18, 14], flow: flow, resizing: resizing, cap: cap),
  );
  final decoration = AnyBoxDecoration(
    enableCache: false,
    border: AnyBoxBorder(
        sides: side, corners: RoundedCorner(radius: solid ? 20 : 0)),
  );
  if (!flow.usesPhase && resizing.isEmpty) {
    try {
      decoration.buildContour(size, TextDirection.ltr);
    } on ArgumentError catch (e) {
      if (e.toString().contains('resize')) return;
      rethrow;
    }
    throw StateError('$flow accepted an empty resizing set');
  }

  // The continuous perimeter is 580 = 18 * 32 + 4. An independent
  // 170 px edge is 5 * 32 + 10. Reserving the two corners leaves four
  // interior dashes and five gaps. The solid turn has 150 px of straight
  // line with 8 px to distribute, plus two eighth-circles of radius 20.
  final (ink, gaps, ends, remaining) = switch (flow) {
    AnyDashFlow.continuous => (324.0, 252.0, 0.0, 4.0),
    AnyDashFlow.restartPerSide => (90.0, 70.0, 0.0, 10.0),
    AnyDashFlow.fitCorners => (72.0, 70.0, 18.0, 10.0),
    AnyDashFlow.solidCorners => (72.0, 70.0, 10 * math.pi, 8.0),
  };
  final d = resizing.contains(DashResize.dashes);
  final g = resizing.contains(DashResize.gaps);
  final c = resizing.contains(DashResize.corners);
  final total = (d ? ink : 0) + (g ? gaps : 0) + (c ? ends : 0);
  final share = total == 0 ? 0.0 : remaining / total;
  final dash = 18 * (d ? 1 + share : 1.0);
  final gap = 14 * (g ? 1 + share : 1.0);
  final firstGap =
      flow.usesPhase ? dash : (solid ? 20.0 : 9.0) + (c ? ends * share / 2 : 0);
  final radius = cap == AnyDashCap.round ? 2.0 : 0.0;

  const dpr = 4;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(dpr.toDouble())
    ..translate(0, 3);
  final renderer = decoration.resolveRenderer(ImageConfiguration(
      size: size,
      textDirection: TextDirection.ltr,
      devicePixelRatio: dpr.toDouble()));
  try {
    renderer.paint(canvas, Offset.zero);
  } finally {
    renderer.dispose();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt() * dpr, 6 * dpr);
  try {
    final pixels = (await image.toByteData())!;
    for (int x = (solid ? 21 : 1) * dpr; x < 169 * dpr; x++) {
      final distance = (x + .5) / dpr - firstGap;
      final offset = distance % (dash + gap);
      // A restart on the next edge prevents its cap from extending back
      // into the final gap of this edge.
      final lastGap = flow == AnyDashFlow.restartPerSide &&
          (d || g) &&
          distance >= 4 * (dash + gap);
      final gapEnd = lastGap ? gap : gap - radius;
      // Ignore antialiasing within half a logical pixel of a cap.
      if ((offset - radius).abs() < .5 ||
          (offset - gapEnd).abs() < .5 ||
          dash + gap - offset < .5) {
        continue;
      }
      final painted = distance < 0 || offset < radius || offset > gapEnd;
      final alpha = pixels.getUint8(4 * (3 * dpr * image.width + x) + 3);
      if (painted ? alpha < 245 : alpha > 10) {
        throw StateError('$flow $resizing $cap at x=${(x + .5) / dpr} '
            'expected painted=$painted, got alpha=$alpha');
      }
    }
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Future<int> checkDashResizeRegressions() async {
  int count = 0;
  for (final flow in AnyDashFlow.values) {
    for (final targets in resizeSets) {
      for (final cap in AnyDashCap.values) {
        await checkDashResize(flow, targets, cap);
        count++;
      }
    }
  }
  return count;
}
