import 'package:any_layout_engine/any_layout_engine.dart';

const minColumns = 21, maxColumns = 240;

/// Each character in these examples occupies one terminal cell.
String renderConsole({int? columns}) {
  if (columns != null) RangeError.checkValueInInterval(columns, minColumns, maxColumns, 'columns');
  const wide = 65;
  String heading(String feature) {
    final title = 'Shrinkable Flex with $feature';
    return title.length <= (columns ?? wide) ? title : 'Shrinkable Flex\nwith $feature';
  }

  return [
    heading('middle ellipsis'),
    for (final width in columns == null ? [wide, 49, 29] : [columns]) _toolbar(width, compacts: false),
    '',
    heading('compact labels'),
    for (final width in columns == null ? [wide, 26, minColumns] : [columns]) _toolbar(width, compacts: true),
    '',
    'Named grid areas',
    ...renderGrid(columns ?? wide),
  ].join('\n');
}

String _middle(String text, int width) {
  if (text.length <= width) return text;
  if (width < 3) return '…';
  final keep = width - 3;
  return '${text.substring(0, (keep + 1) ~/ 2)}...${text.substring(text.length - keep ~/ 2)}';
}

String _toolbar(int columns, {required bool compacts}) {
  final tree = LayoutTree();
  final buttons = <Object, String Function(int)>{};

  Object button(String label, [String? short, String? icon]) {
    String fit(int width) {
      if (short == null || label.length + 2 <= width) return '[$label]';
      if (compacts) return short.length + 2 <= width ? '[$short]' : '[$icon]';
      return '[${_middle(label, width - 2)}]';
    }

    final flexible = short != null;
    final node = tree.leaf(
      style: NodeStyle(
        minWidth: flexible ? const Dimension.px(3) : auto,
        // The full label and its brackets have a known width in cells.
        // Allocate from that width before selecting a compact presentation.
        flex: FlexChild(basis: Dimension.px(label.length + 2.0), shrink: flexible ? FlexShrink.auto : 0, gapBefore: 1),
      ),
      measure: (input) {
        final offer = input.x.constrain(label.length + 2);
        return Measurement(input.x.constrain(fit(offer.floor()).length.toDouble()), 1);
      },
    );
    buttons[node] = fit;
    return node;
  }

  final row = tree.flex(
    children: [
      button('Save all selected photos', 'Save', '↓'),
      tree.leaf(
        style: const NodeStyle(
          minWidth: zero,
          flex: FlexChild(basis: zero, grow: 1, isSpacer: true),
        ),
      ),
      button('Add to album', 'Add', '+'),
      button('Share'),
      button('...'),
    ],
  );
  final result = computeLayout(tree, row, LayoutInput.tight(width: columns.toDouble(), height: 1));
  final line = StringBuffer();
  for (final entry in buttons.entries) {
    final box = result[entry.key].rect;
    line.write(' ' * (box.x.round() - line.length));
    line.write(entry.value(box.right.round() - box.x.round()));
  }
  return line.toString();
}

List<String> renderGrid(int columns, {bool numbered = false}) {
  const areas = ['Housing Housing Travel', 'Groceries Transport Travel', 'Groceries Savings Savings'];
  final names = areas.expand((line) => line.split(' ')).toSet().toList();
  final tree = LayoutTree();
  final grid = tree.grid(
    layout: GridStyle(
      areas: areas,
      columns: const [Track.fr(1), Track.fr(2), Track.fr(1)],
      rows: const [Track.fr(1), Track.fr(1), Track.fr(1)],
    ),
    children: [
      for (final name in names)
        tree.leaf(
          style: NodeStyle(cell: Cell(area: name)),
        ),
    ],
  );

  // Shared edges occupy one cell. Round the edges, never the individual widths.
  const height = 6;
  final result = computeLayout(tree, grid, LayoutInput.tight(width: columns - 1, height: height.toDouble()));
  final lines = List.generate(height + 1, (_) => List.filled(columns, ' '));
  for (final cell in result[grid].placements) {
    final box = cell.bounds;
    final left = box.x.round(), right = box.right.round(), top = box.y.round(), bottom = box.bottom.round();
    for (final y in [top, bottom]) {
      lines[y].fillRange(left, right + 1, '─');
    }
    for (var y = top + 1; y < bottom; y++) {
      lines[y][left] = lines[y][right] = '│';
    }
    final text = numbered ? '${cell.index + 1}' : _middle(names[cell.index], right - left - 1);
    lines[(top + bottom) ~/ 2].setAll((left + right + 1 - text.length) ~/ 2, text.split(''));
  }

  // Connect neighboring border cells at each corner or junction.
  bool border(int x, int y) =>
      x >= 0 && x < columns && y >= 0 && y <= height && strokes.contains(lines[y][x]) && lines[y][x] != ' ';
  for (var y = 0; y <= height; y++) {
    for (var x = 0; x < columns; x++) {
      if (border(x, y)) {
        lines[y][x] =
            strokes[(border(x - 1, y) ? 1 : 0) |
                (border(x, y - 1) ? 2 : 0) |
                (border(x + 1, y) ? 4 : 0) |
                (border(x, y + 1) ? 8 : 0)];
      }
    }
  }
  return [for (final line in lines) line.join()];
}

// Each index is a bit mask for connections to the left, above, right and below.
const strokes = ' ╴╵┘╶─└┴╷┐│┤┌┬├┼';
