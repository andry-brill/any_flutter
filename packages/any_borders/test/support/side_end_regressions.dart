import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart' hide Border, Decoration;

import 'custom_effects.dart';

const _red = Color(0xffcc2244);
const _blue = Color(0xff2255bb);
const _green = Color(0xff119944);

class _Split extends Decoration {
  final SideEnd before, after;
  final bool dashed;
  const _Split(this.before, this.after, this.dashed) : super(enableCache: false);

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? direction, Border border, List<double> sideOffsets) {
    final dash = dashed ? const Dash(pattern: [72, 12], resizing: {}, cap: DashCap.round) : null;
    final side = Side(width: 12, align: 0, dash: dash, color: _red);
    return [
      point(
        bounds.topLeft,
        border: border,
        side: side.copyWith(end: before),
      ),
      point(
        bounds.topCenter,
        border: border,
        side: side.copyWith(start: after, color: _blue),
        marker: const CircleMarker(3, fill: Side(color: _green)),
      ),
      point(bounds.topRight, border: border, side: side),
      point(bounds.bottomRight, border: border, side: side),
      point(bounds.bottomLeft, border: border, side: side),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is _Split && before == other.before && after == other.after && dashed == other.dashed;
  @override
  int get hashCode => Object.hash(before, after, dashed);
}

/// On the top edge the two cuts land at 68 and 100. The dot stays at
/// the authored midpoint (80), four pixels left of the center of the gap.
Future<int> checkSideEnds() async {
  int checks = 0;
  for (final cap in ['straight', 'slanted', 'round', 'zigzag', 'wave']) {
    SideEnd end(double trim) => switch (cap) {
      'straight' => StraightSideEnd(trim: trim),
      'slanted' => SlantedSideEnd(trim: trim, depth: 4),
      'round' => RoundedSideEnd(trim: trim),
      'zigzag' => ZigZagSideEnd(trim: trim, depth: 5),
      _ => ZigZagSideEnd.wave(trim: trim, depth: 5),
    };
    for (final dashed in [false, true]) {
      final decoration = _Split(end(12), end(20), dashed);
      for (final dpr in [1, 2, 3]) {
        final recorder = ui.PictureRecorder(), canvas = Canvas(recorder)..scale(dpr.toDouble());
        final renderer = decoration.resolveRenderer(
          ImageConfiguration(
            size: const Size(160, 80),
            devicePixelRatio: dpr.toDouble(),
            textDirection: TextDirection.ltr,
          ),
        );
        try {
          renderer.paint(canvas, const Offset(0, 10));
        } finally {
          renderer.dispose();
        }
        final picture = recorder.endRecording();
        final image = await picture.toImage(160 * dpr, 20 * dpr);
        picture.dispose();
        try {
          final bytes = (await image.toByteData())!;
          void check(int x, int y, Color? expected) {
            // Sample near the center of the logical pixel at every DPR.
            // A device pixel touching a cut can have partial coverage.
            final dx = x * dpr + dpr ~/ 2;
            final dy = (10 + y) * dpr + dpr ~/ 2;
            final i = (dy * image.width + dx) * 4;
            final actual = Color.fromARGB(
              bytes.getUint8(i + 3),
              bytes.getUint8(i),
              bytes.getUint8(i + 1),
              bytes.getUint8(i + 2),
            );
            if (actual != (expected ?? const Color(0))) {
              throw StateError(
                'end=$cap dashed=$dashed dpr=$dpr ($x,$y) '
                'expected $expected got $actual',
              );
            }
            checks++;
          }

          check(60, 0, _red);
          check(76, 0, null);
          check(78, 0, _green);
          check(81, 0, _green);
          check(84, 0, null);
          check(92, 0, null);
          check(108, 0, _blue);
          switch (cap) {
            case 'straight':
              check(67, 0, _red);
              check(69, 0, null);
              check(99, 0, null);
              check(100, 0, _blue);
            case 'round':
              check(72, 0, _red);
              check(95, 0, _blue);
              check(73, 5, null);
              check(94, 5, null);
            case 'slanted':
              check(68, -4, null);
              check(68, 4, _red);
              check(100, -4, _blue);
              check(100, 4, null);
            default:
              check(69, -2, _red);
              check(67, 2, null);
              check(101, -2, null);
              check(99, 2, _blue);
          }
        } finally {
          image.dispose();
        }
      }
    }
  }
  return checks;
}
