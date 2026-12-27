import 'dart:ui' as ui;

import 'package:any_sparklines/any_sparklines.dart';
import 'package:any_sparklines/chart/sparklines_painter.dart';
import 'package:flutter/painting.dart';

Future<void> checkLibrary() async {
  const start = BarData(
    bars: [DataPoint(x: .25, y: -.25, dy: 1)],
    thickness: ThicknessData(
      size: Px(20),
      gradient: LinearGradient(colors: [Color(0xffff0000), Color(0xff0000ff)]),
    ),
  );
  final end = start.copyWith(bars: const [DataPoint(x: .75, y: -.25, dy: 1)]);
  final middle = start.lerpTo(end, .5);
  // A 20 pixel bar moves to the center at half time. Its bottom extends
  // past the viewport, so only the cropped variant should be clear there.
  for (final width in [80, 160]) {
    for (final crop in [true, false]) {
      final painter = SparklinesPainter(
        charts: [middle],
        defaultLayout: const RelativeLayout.normalized(),
        defaultCrop: crop,
        width: width.toDouble(),
        height: 80,
      );
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), Size(width.toDouble(), 80));
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, 100);
      picture.dispose();
      try {
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        int channel(int dx, int y, int c) => bytes.getUint8(4 * (width * y + width ~/ 2 + dx) + c);
        if (channel(-11, 40, 3) != 0 ||
            channel(10, 40, 3) != 0 ||
            channel(-10, 40, 3) != 255 ||
            channel(9, 40, 3) != 255 ||
            channel(0, 19, 3) != 0 ||
            channel(0, 20, 3) != 255 ||
            channel(-5, 40, 0) <= channel(-5, 40, 2) ||
            channel(5, 40, 2) <= channel(5, 40, 0) ||
            channel(0, 85, 3) != (crop ? 0 : 255)) {
          throw StateError('Incorrect interpolated bar, gradient or clip at width $width, crop $crop');
        }
      } finally {
        image.dispose();
      }
    }
  }
}
