import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets('custom ellipsis retains the expected styled runs in the painted output', (tester) async {
    const label = TextSpan(
      children: [
        TextSpan(
          text: 'ABCDE',
          style: TextStyle(color: Color(0xffff0000)),
        ),
        TextSpan(
          children: [
            TextSpan(
              text: 'FGHIJ',
              style: TextStyle(color: Color(0xff0000ff)),
            ),
          ],
        ),
      ],
    );
    for (final placement in [text.TextEllipsis.start, text.TextEllipsis.middle]) {
      await pumpText(
        tester,
        RepaintBoundary(child: text.Text(text.TextContent.rich(label), ellipsis: placement)),
        width: 98,
      );
      final colors = await _paintedColors(tester);
      expect(colors.$1, placement == text.TextEllipsis.middle ? greaterThan(0) : equals(0));
      expect(colors.$2, greaterThan(0));
    }
  });

  testWidgets('the pair controls truncation even when reused endpoints have different overflow settings', (
    tester,
  ) async {
    const first = text.TextContent.plain(
      'ABCDE',
      style: TextStyle(color: Color(0xffff0000)),
      ellipsis: text.TextEllipsis.start,
      overflow: TextOverflow.visible,
    );
    const last = text.TextContent.rich(
      TextSpan(
        text: 'FGHIJ',
        style: TextStyle(color: Color(0xff0000ff)),
      ),
      style: TextStyle(color: const Color(0xFF4CAF50)),
      ellipsis: text.TextEllipsis.end,
      overflow: TextOverflow.fade,
    );
    for (final (widget, pair, red, blue) in [
      (null, null, true, true),
      (text.TextEllipsis.start, null, false, true),
      (text.TextEllipsis.start, text.TextEllipsis.end, true, false),
      (text.TextEllipsis.end, text.TextEllipsis.middle, true, true),
    ]) {
      final sample = text.Text(text.TextContent.stretched(first, last, ellipsis: pair), ellipsis: widget);
      await pumpText(tester, RepaintBoundary(child: sample), width: 98);
      final colors = await _paintedColors(tester);
      expect(colors.$1 > 0, red);
      expect(colors.$2 > 0, blue);
      expect(find.semantics.byLabel('ABCDE  FGHIJ'), findsOne);
    }
  });
}

Future<(int, int)> _paintedColors(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: find.byType(text.Text), matching: find.byType(RepaintBoundary)).first,
  );
  final colors = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      var red = 0, blue = 0;
      for (var i = 0; i < pixels.length; i += 4) {
        if (pixels[i + 3] < 128) continue;
        if (pixels[i] > 200 && pixels[i + 2] < 60) red++;
        if (pixels[i + 2] > 200 && pixels[i] < 60) blue++;
      }
      return (red, blue);
    } finally {
      image.dispose();
    }
  });
  return colors!;
}
