import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../packages/any_layout_engine/tool/screenshots.dart';
import 'capture.dart';

Map<String, Widget> screenshots(BuildContext context, Gallery gallery) => {
  for (final sheet in terminalScreenshots().entries)
    sheet.key: gallery(1, [
      for (final (caption, rows) in sheet.value)
        (
          caption,
          SizedBox.expand(
            child: FittedBox(child: _terminal(rows, thumbnail: sheet.key == 'screenshot')),
          ),
        ),
    ]),
};

const _blue = Color(0xFF355CDE);
const _ink = Color(0xFF343943);
const _mono = TextStyle(fontFamily: 'Roboto Mono', fontFamilyFallback: ['Inter'], fontSize: 20, color: _ink, height: 1);

Widget _terminal(List<String> rows, {required bool thumbnail}) {
  final columns = rows.map((row) => row.length).reduce(math.max);
  return rows.first.startsWith('┌')
      ? CustomPaint(size: Size(columns * _cell.width, rows.length * _cell.height), painter: _Grid(rows, thumbnail))
      : Column(
          spacing: 22,
          children: [for (final row in rows) row.isEmpty ? const SizedBox(height: 8) : _buttons(row)],
        );
}

Widget _buttons(String row) {
  final buttons = RegExp(r'\[[^\]]+\]').allMatches(row);
  if (buttons.isEmpty) throw FormatException('Expected terminal actions', row);
  var offset = 0;
  final children = <Widget>[];
  for (final (i, match) in buttons.indexed) {
    final label = match.group(0)!;
    final foreground = i == 0 ? Colors.white : _ink;
    children.add(SizedBox(width: (match.start - offset) * 12.0));
    children.add(
      DecoratedBox(
        decoration: BoxDecoration(
          color: i == 0
              ? _blue
              : i == 1
              ? const Color(0xFFDBE9E2)
              : const Color(0xFFF3F5FD),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(label, style: _mono.copyWith(color: foreground)),
        ),
      ),
    );
    offset = match.end;
  }
  return Row(mainAxisSize: MainAxisSize.min, children: children);
}

const _cell = Size(12, 28);

// Roboto Mono lacks box glyphs. Paint one path to avoid seams between cells.
class _Grid extends CustomPainter {
  const _Grid(this.rows, this.numbered);
  final List<String> rows;
  final bool numbered;

  @override
  void paint(Canvas canvas, Size size) {
    final lines = Path();
    final style = numbered ? _mono.copyWith(color: _blue, fontSize: 26) : _mono;
    final dx = _cell.width / 2, dy = _cell.height / 2;
    final arms = [Offset(-dx, 0), Offset(0, -dy), Offset(dx, 0), Offset(0, dy)];
    for (final (y, row) in rows.indexed) {
      for (var x = 0; x < row.length; x++) {
        final character = row[x];
        if (character == ' ') continue;
        final center = Offset(x * _cell.width + dx, y * _cell.height + dy);
        final mask = strokes.indexOf(character);
        if (mask >= 0) {
          for (final (i, arm) in arms.indexed) {
            if ((mask & (1 << i)) != 0) lines.addRect(Rect.fromPoints(center, center + arm).inflate(1));
          }
        } else {
          final painter = TextPainter(
            text: TextSpan(text: character, style: style),
            textDirection: TextDirection.ltr,
          )..layout();
          painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
          painter.dispose();
        }
      }
    }
    canvas.drawPath(lines, Paint()..color = numbered ? _ink : _blue);
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => oldDelegate.rows != rows || oldDelegate.numbered != numbered;
}
