import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import '../fixtures/taffy/fixtures.g.dart';

void checkFields(XmlElement e, Set<String> fields) {
  for (final a in e.attributes) {
    if (!fields.contains(a.name.local)) throw FormatException('Unknown ${e.name.local} attribute ${a.name.local}');
  }
}

void compare(String node, String axis, double actual, double expected) {
  if (!actual.isFinite || (actual - expected).abs() > 1e-5) {
    throw StateError('$node $axis expected $expected, actual $actual');
  }
}

List<Track> tracks(String? text) {
  if (text == null) return [];
  return RegExp(r'repeat\([^()]*\)|\S+').allMatches(text).map((match) {
    final s = match[0]!;
    if (s.startsWith('repeat(')) {
      final parts = s.substring(7, s.length - 1).split(',');
      final pattern = tracks(parts[1].trim());
      return switch (parts[0]) {
        'auto-fill' => Track.autoFill(pattern),
        'auto-fit' => Track.autoFit(pattern),
        _ => Track.repeat(int.parse(parts[0]), pattern),
      };
    }
    if (s == 'auto') return const Track.auto();
    return s.endsWith('fr')
        ? Track.fr(double.parse(s.substring(0, s.length - 2)))
        : Track.px(double.parse(s.replaceAll('px', '')));
  }).toList();
}

void runCase(XmlElement test) {
  checkFields(test, {'name', 'use-rounding'});
  final viewport = test.getElement('viewport')!;
  if (viewport.getAttribute('width') != 'max-content' || viewport.getAttribute('height') != 'max-content') {
    throw UnsupportedError('Viewport');
  }
  final tree = LayoutTree();
  Object read(XmlElement e, bool root) {
    checkFields(e, {
      'box-sizing',
      'direction',
      'display',
      'position',
      'width',
      'height',
      'min-width',
      'max-width',
      'min-height',
      'max-height',
      'flex-direction',
      'flex-basis',
      'flex-grow',
      'flex-shrink',
      'grid-template-columns',
      'grid-template-rows',
      'align-items',
      'align-content',
      'justify-content',
      'row-gap',
      'column-gap',
      'flex-wrap',
      for (final edge in ['left', 'right', 'bottom', 'top']) ...['padding-$edge', 'border-$edge', 'margin-$edge'],
    });
    String? a(String k) => e.getAttribute(k);
    Dimension dim(String k) {
      final v = a(k);
      if (v == null) return k.startsWith('margin-') ? zero : auto;
      if (v == 'auto') return auto;
      if (v.endsWith('%')) return Dimension.percent(double.parse(v.substring(0, v.length - 1)) / 100);
      return Dimension.px(double.parse(v.replaceAll('px', '')));
    }

    AlignmentMode align(String k, AlignmentMode fallback) => switch (a(k)) {
      null => fallback,
      'flex-start' || 'start' => AlignmentMode.start,
      'flex-end' || 'end' => AlignmentMode.end,
      'center' => AlignmentMode.center,
      'stretch' => AlignmentMode.stretch,
      'space-around' => AlignmentMode.spaceAround,
      'space-evenly' => AlignmentMode.spaceEvenly,
      'space-between' => AlignmentMode.spaceBetween,
      _ => throw UnsupportedError('$k=${a(k)}'),
    };
    final column = a('flex-direction')?.startsWith('column') ?? false;
    final rowGap = dim('row-gap').resolve(null) ?? 0.0, colGap = dim('column-gap').resolve(null) ?? 0.0;
    final dir = a('direction') == 'rtl' ? FlowDirection.rtl : FlowDirection.ltr;
    Edges edges(String key) => Edges(
      start: dim('$key-${dir == FlowDirection.ltr ? 'left' : 'right'}'),
      end: dim('$key-${dir == FlowDirection.ltr ? 'right' : 'left'}'),
      top: dim('$key-top'),
      bottom: dim('$key-bottom'),
    );
    final style = NodeStyle(
      flex: FlexChild(
        basis: dim('flex-basis'),
        grow: double.parse(a('flex-grow') ?? '0'),
        shrink: double.parse(a('flex-shrink') ?? '1'),
      ),
      width: dim('width'),
      height: dim('height'),
      minWidth: dim('min-width'),
      maxWidth: dim('max-width'),
      minHeight: dim('min-height'),
      maxHeight: dim('max-height'),
      padding: edges('padding'),
      margin: edges('margin'),
      border: edges('border'),
      sizing: a('box-sizing') == 'content-box' ? BoxSizing.contentBox : BoxSizing.borderBox,
    );
    if (a('position') != (root ? 'absolute' : 'relative')) throw UnsupportedError('Out-of-flow child');
    final children = [for (final child in e.childElements) read(child, false)];
    if (e.name.local == 'text') {
      final len = e.innerText.trim().length * 10.0;
      return tree.leaf(style: style, measure: (input) => Measurement(len, 10, baseline: 8));
    }
    if (e.name.local != 'div') throw UnsupportedError(e.name.local);
    if (a('display') == 'grid') {
      return tree.grid(
        style: style,
        layout: GridStyle(
          direction: dir,
          columns: tracks(a('grid-template-columns')),
          rows: tracks(a('grid-template-rows')),
          justify: align('justify-content', AlignmentMode.stretch),
          align: align('align-content', AlignmentMode.stretch),
          rowGap: rowGap,
          columnGap: colGap,
        ),
        children: children,
      );
    }
    if (a('display') != null && a('display') != 'flex') throw UnsupportedError('Display ${a('display')}');
    if (children.isEmpty) return tree.leaf(style: style);
    return tree.flex(
      style: style,
      layout: FlexStyle(
        direction: dir,
        axis: column ? LayoutAxis.vertical : LayoutAxis.horizontal,
        reverse: a('flex-direction')?.endsWith('reverse') ?? false,
        wrap: switch (a('flex-wrap')) {
          null => Wrapping.none,
          'wrap' => Wrapping.wrap,
          'wrap-reverse' => Wrapping.reverse,
          _ => throw UnsupportedError('flex-wrap'),
        },
        justify: align('justify-content', AlignmentMode.start),
        align: align('align-items', AlignmentMode.stretch),
        alignContent: align('align-content', AlignmentMode.stretch),
        gap: column ? rowGap : colGap,
        lineGap: column ? colGap : rowGap,
      ),
      children: children,
    );
  }

  final root = read(test.getElement('input')!.childElements.single, true);
  final result = computeLayout(tree, root, const LayoutInput(), round: test.getAttribute('use-rounding') == 'true');
  void match(Object node, XmlElement e, String path) {
    final f = result[node], r = f.rect;
    checkFields(e, {'x', 'y', 'width', 'height', 'resolved-columns', 'resolved-rows'});
    for (final entry in {'x': r.x, 'y': r.y, 'width': r.width, 'height': r.height}.entries) {
      compare(path, entry.key, entry.value, double.parse(e.getAttribute(entry.key)!));
    }
    for (final entry in {'resolved-columns': f.columns, 'resolved-rows': f.rows}.entries) {
      final sizes = e.getAttribute(entry.key);
      if (sizes == null) continue;
      final expected = sizes.split(' ');
      expect(entry.value.length, expected.length, reason: '$path ${entry.key}');
      for (var j = 0; j < expected.length; j++) {
        compare(path, '${entry.key}[$j]', entry.value[j], double.parse(expected[j].replaceAll('px', '')));
      }
    }
    final children = tree.children(node);
    expect(children.length, e.childElements.length);
    for (var j = 0; j < children.length; j++) {
      match(children[j], e.childElements.elementAt(j), '$path/$j');
    }
  }

  match(root, test.getElement('expectations')!.childElements.single, 'root');
}

void main() {
  test('mismatch identifies node, axis and both numbers', () {
    expect(
      () => compare('root/2', 'x', 1.25, 2.5),
      throwsA(predicate((e) => e.toString().contains('root/2 x expected 2.5, actual 1.25'))),
    );
  });
  for (final source in fixtures) {
    final xml = XmlDocument.parse(source).rootElement;
    test(xml.getAttribute('name')!, () => runCase(xml));
  }
}
