import 'package:any_text/any_text.dart' as text;
import 'package:flutter/widgets.dart';

Future<void> checkLibrary() => checkEllipsis((widget) async {
  runApp(widget);
  await WidgetsBinding.instance.endOfFrame;
});

/// Compute the exact fit boundary in the active font, including scaling.
/// A label made of wide glyphs can fit only the dots at this width.
Future<void> checkEllipsis(Future<void> Function(Widget) pump) async {
  const style = TextStyle(fontSize: 18, color: Color(0xff123456));
  for (final direction in TextDirection.values) {
    for (final scale in [1.0, 2.0]) {
      final scaler = TextScaler.linear(scale);
      final dots = TextPainter(
        text: const TextSpan(text: '...', style: style),
        textScaler: scaler,
        textDirection: direction,
        maxLines: 1,
      )..layout();
      final size = dots.size;
      dots.dispose();
      if (size.isEmpty) throw StateError('Ellipsis had no measurable glyphs');
      for (final placement in [text.TextEllipsis.start, text.TextEllipsis.middle]) {
        for (final width in [size.width, size.width - 1]) {
          final key = GlobalKey();
          final constraints = BoxConstraints(maxWidth: width);
          await pump(
            Directionality(
              textDirection: direction,
              child: DefaultTextStyle(
                style: style,
                child: Center(
                  child: ConstrainedBox(
                    constraints: constraints,
                    child: text.Text(
                      const text.TextContent.plain('WWWWWWWWWWW'),
                      key: key,
                      ellipsis: placement,
                      textScaler: scaler,
                    ),
                  ),
                ),
              ),
            ),
          );
          final render = key.currentContext!.findRenderObject() as RenderBox;
          final expected = width == size.width ? size.width : 0.0;
          final layout = text.TextLayout(
            const text.TextContent.plain('WWWWWWWWWWW'),
            style: style,
            ellipsis: placement,
            textDirection: direction,
            textScaler: scaler,
          );
          try {
            if (layout.layout(constraints) != render.size || layout.plainText != (expected == 0 ? '' : '...')) {
              throw StateError('TextLayout disagrees with $placement at $width');
            }
          } finally {
            layout.dispose();
          }
          if (render.size.width != expected ||
              render.getDryLayout(constraints) != render.size ||
              (expected != 0 && render.size.height != size.height)) {
            throw StateError(
              '$placement $direction scale $scale at $width: expected width $expected, got ${render.size}',
            );
          }
        }
      }
    }
  }
}
