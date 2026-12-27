import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:any_borders/extras.dart';
import 'package:flutter/painting.dart' hide Border, BoxBorder, Decoration;
import 'package:flutter_test/flutter_test.dart';

const _size = Size(112, 66);
const _background = Background(color: Color(0xffd9f3ef));
const _top = Side(width: 7, align: 0, color: Color(0xff005d62));
const _right = Side(width: 9, align: 0, color: Color(0xff2051a4));
const _bottom = Side(width: 6, align: 0, color: Color(0xffbb4624));
const _left = Side(width: 5, align: 0, color: Color(0xff84499c));

TabDecoration _tab(double left, double right, {bool outward = true}) =>
    TabDecoration(
      enableCache: false,
      offsetOutward: outward,
      background: _background,
      border: BoxBorder(
        top: _top,
        right: _right,
        bottom: _bottom,
        left: _left,
        corners: const RoundedCorner(radius: 12),
        bottomLeft: RoundedCorner(radius: left),
        bottomRight: RoundedCorner(radius: right),
      ),
    );

class _ExtraVertices extends Decoration {
  final bool curved;
  const _ExtraVertices(this.curved)
      : super(background: _background, enableCache: false);

  @override
  bool operator ==(Object other) =>
      other is _ExtraVertices && other.curved == curved;
  @override
  int get hashCode => Object.hash(runtimeType, curved);

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? direction, Border border,
      List<double> sideOffsets) {
    Point extra(Offset position) => point(position,
        border: border,
        shape: const BevelCorner(radius: 23),
        side: const Side(width: 20, color: Color(0xffff00ff)));
    return [
      point(bounds.topLeft,
          border: border,
          side: _top,
          segment: curved ? const Arc(bulge: .22) : const Line(),
          shape: const RoundedCorner(radius: 11)),
      extra(bounds.topRight),
      extra(bounds.topRight),
      point(bounds.topRight,
          border: border,
          shape: const RoundedCorner(radius: 16),
          side: _right.copyWith(
              dash: const Dash(pattern: [12, 13], cap: DashCap.round))),
      point(bounds.bottomRight,
          border: border, side: _bottom, shape: const BevelCorner(radius: 10)),
      point(bounds.bottomLeft,
          border: border, side: _left, shape: const RoundedCorner(radius: 8)),
      extra(bounds.topLeft),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // This reference image was captured before removing the explicit skip flags.
  test(
      'collapsed tab helpers, duplicate runs and closing vertex match the original rendering',
      () async {
    final cases = [
      _tab(0, 0),
      _tab(0, 16),
      _tab(16, 0, outward: false),
      DecorationTween(begin: _tab(0, 6), end: _tab(0, 18)).lerp(.5),
      const _ExtraVertices(false),
      const _ExtraVertices(true),
    ];
    const config = ImageConfiguration(
        size: _size, devicePixelRatio: 2, textDirection: TextDirection.ltr);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    for (final (i, decoration) in cases.indexed) {
      final points = decoration.points(Offset.zero & _size, TextDirection.ltr);
      final contour = decoration.buildContour(_size, TextDirection.ltr);
      expect(points.length - contour.count, [2, 1, 1, 1, 3, 3][i]);
      final painter = decoration.createBoxPainter();
      try {
        painter.paint(
            canvas, Offset(24.0 + i % 3 * 160, 25.0 + i ~/ 3 * 112), config);
      } finally {
        painter.dispose();
      }
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(960, 448);
    picture.dispose();
    try {
      await expectLater(
          image, matchesGoldenFile('goldens/coincident_points.png'));
    } finally {
      image.dispose();
    }
  });
}
