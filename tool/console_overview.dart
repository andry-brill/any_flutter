import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'palette.dart' as palette;

const engine = 'packages/any_layout_engine';

Future<void> main(List<String> args) async {
  if (args.length > 1 || (args.isNotEmpty && args.single != '--update')) {
    throw ArgumentError('Usage: dart run tool/console_overview.dart [--update]');
  }
  final example = await Process.run(
    Platform.resolvedExecutable,
    ['run', '--enable-asserts', 'example/main.dart'],
    workingDirectory: engine,
    stdoutEncoding: utf8,
  );
  stderr.write(example.stderr);
  if (example.exitCode != 0) throw StateError('Console example failed with exit code ${example.exitCode}.');
  final output = (example.stdout as String).replaceAll('\r\n', '\n').trimRight();
  print(output);
  final bytes = render(output);
  final file = File('$engine/screenshots/overview.png');
  if (args.contains('--update')) {
    file.writeAsBytesSync(bytes);
    return;
  }
  final expected = file.existsSync() ? file.readAsBytesSync() : null;
  if (expected == null || expected.length != bytes.length || bytes.indexed.any((e) => expected[e.$1] != e.$2)) {
    final preview = File('build/previews/any_layout_engine.png');
    preview.parent.createSync(recursive: true);
    preview.writeAsBytesSync(bytes);
    throw StateError('Review ${preview.path}, then regenerate the overview if the difference is expected.');
  }
}

img.Color _color(String hex) {
  final rgb = int.parse(hex, radix: 16);
  return img.ColorRgb8(rgb >> 16, (rgb >> 8) & 255, rgb & 255);
}

/// Apply the gallery palette to the actual console cells without laying out the actions or grid again.
Uint8List render(String output) {
  const glyphs = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz[].+↓─│┌┐└┘├┤┬┴';
  const cell = 16, lineHeight = 36;
  final font = img.decodePng(File('tool/fonts/RobotoMono-Medium.png').readAsBytesSync())!;
  final background = _color(palette.background), white = _color(palette.surface), ink = _color(palette.ink);
  final blue = _color(palette.primary), sky = _color(palette.sky), muted = _color(palette.secondary);
  final canvas = img.Image(width: 1200, height: 1200);
  img.fill(canvas, color: background);

  void box(int x, int y, int width, int height, int radius, img.Color color) {
    img.fillRect(canvas, x1: x, y1: y, x2: x + width - 1, y2: y + height - 1, radius: radius, color: color);
  }

  void text(String line, int left, int top, img.Color color) {
    for (var i = 0; i < line.length; i++) {
      final character = line[i];
      if (character == ' ') continue;
      final glyph = glyphs.indexOf(character);
      if (glyph < 0) throw FormatException('Missing console glyph $character');
      final pixels = font.getRange(glyph * cell, 0, cell, lineHeight);
      final tint = character.codeUnitAt(0) >= 0x2500 ? blue : color;
      while (pixels.moveNext()) {
        final pixel = pixels.current;
        img.drawPixel(canvas, left + i * cell + pixel.x % cell, top + pixel.y, tint, alpha: pixel.rNormalized);
      }
    }
  }

  final panels = output.split('\n\n');
  if (panels.length != 3) throw FormatException('Expected two toolbars and one grid.');
  for (final (index, panel) in panels.indexed) {
    final lines = panel.split('\n');
    if (lines.length != (index == 2 ? 8 : 4)) throw FormatException('Unexpected panel height: ${lines.first}');
    final top = 48 + 375 * index;
    box(48, top, 1104, 354, 30, _color(palette.divider));
    box(50, top + 2, 1100, 350, 28, white);
    text(lines.first, 600 - lines.first.length * cell ~/ 2, top + 296, muted);
    for (final (row, line) in lines.skip(1).indexed) {
      final width = line.length * cell, x = (1200 - width) ~/ 2;
      if (width > 1040) throw FormatException('Line too wide for the overview: $line');
      if (index == 2) {
        text(line, x, top + 24 + row * lineHeight, ink);
      } else {
        final y = top + 24 + row * 90;
        box(x - 10, y, width + 20, 74, 20, background);
        final actions = RegExp(r'\[[^\]]+\]').allMatches(line);
        if (actions.length != 4) throw FormatException('Expected four actions: $line');
        for (final (i, action) in actions.indexed) {
          final left = x + action.start * cell;
          final label = action.group(0)!;
          if (i < 3) box(left - 3, y + 7, label.length * cell + 6, 60, 12, [blue, sky, white][i]);
          text(label, left, y + 19, i == 0 ? white : ink);
        }
      }
    }
  }
  return img.encodePng(canvas, level: 9);
}
