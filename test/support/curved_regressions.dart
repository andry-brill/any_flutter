import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart';

/// Exercise the same paths in the native and CanvasKit renderers. Sample the
/// interior of strips and holes, away from antialiased edges.
Future<int> checkCurvedRegressions() async {
  const size = Size(200, 160);
  const curve = AnyArc(bulge: .25);
  const side = AnySide(width: 10, align: 0, color: Color(0xff246193));
  const decoration = AnyBoxDecoration(
    border: AnyBoxBorder(
      sides: side,
      top: AnySide(
          width: 10,
          align: 0,
          color: Color(0xff246193),
          dash: AnyDash(pattern: [16, 12], resizing: {})),
      profiles: AnyBoxBorderProfiles(top: AnySegmentProfile(curve)),
      breaks: [AnyBoxBreak.horizontal(ends: ZigZagSideEnd(trim: 12))],
    ),
  );
  const offset = Offset(20, 40);
  final top = curve.resolve(Offset.zero, const Offset(200, 0));
  int checks = 0;
  for (int dpr = 1; dpr <= 3; dpr++) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr.toDouble());
    final renderer = decoration.resolveRenderer(ImageConfiguration(
        size: size,
        devicePixelRatio: dpr.toDouble(),
        textDirection: TextDirection.ltr));
    renderer.paint(canvas, offset);
    final picture = recorder.endRecording();
    final image = await picture.toImage(240 * dpr, 240 * dpr);
    try {
      final pixels = (await image.toByteData())!;
      void verify(Offset p, bool painted) {
        final at = (p + offset) * dpr.toDouble();
        final index = at.dy.floor() * image.width + at.dx.floor();
        final alpha = pixels.getUint8(4 * index + 3);
        if (painted ? alpha < 245 : alpha > 10) {
          throw StateError(
              'Unexpected alpha $alpha at $p (DPR $dpr, painted $painted)');
        }
        checks++;
      }

      for (int i = 0; i < 7; i++) {
        for (final d in [8.0, 22.0]) {
          final s = 28 * i + d;
          for (final h in [-3.0, 3.0]) {
            verify(
                top.pointAtDistance(s) + top.normalAtDistance(s) * h, d == 8);
          }
        }
      }
      for (final x in [0.0, 200.0]) {
        verify(Offset(x, 60), true);
        verify(Offset(x, 80), false);
        verify(Offset(x, 100), true);
      }
      verify(const Offset(100, 80), false);
    } finally {
      image.dispose();
      picture.dispose();
      renderer.dispose();
    }
  }
  return checks;
}
