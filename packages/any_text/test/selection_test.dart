import 'package:any_text/any_text.dart' as text;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _highlight = Color(0xff19c573);
const _style = TextStyle(fontFamily: 'FlutterTest', fontSize: 14, color: Color(0xff151515));
const _pair = text.TextContent.stretched(
  text.TextContent.plain('Left'),
  text.TextContent.rich(
    TextSpan(
      text: 'Right',
      semanticsLabel: 'spoken',
      style: TextStyle(fontWeight: FontWeight.bold),
    ),
  ),
);

class _Selection {
  _Selection(this.tester);

  final WidgetTester tester;
  String? selected;

  Future<void> pump(Widget child, {double width = 210, TextDirection direction = TextDirection.ltr}) async {
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xffffffff),
        pageRouteBuilder: <T>(settings, builder) =>
            PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
        home: Center(
          child: SizedBox(
            width: width,
            child: DefaultTextStyle(
              style: _style,
              child: DefaultSelectionStyle(
                selectionColor: _highlight,
                child: SelectableRegion(
                  selectionControls: emptyTextSelectionControls,
                  onSelectionChanged: (content) => selected = content?.plainText,
                  child: Directionality(textDirection: direction, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  SelectableRegionState get region => tester.state(find.byType(SelectableRegion));

  Future<String?> selectAll() async {
    region.selectAll();
    await tester.pump();
    return selected;
  }

  Future<String?> drag(Offset from, Offset to) async {
    final gesture = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await gesture.moveTo(to);
    await gesture.up();
    await tester.pumpAndSettle();
    return selected;
  }
}

void main() {
  for (final (mode, full, partial) in [
    (text.TextEllipsis.start, '...GHIJ', '..GHI'),
    (text.TextEllipsis.middle, 'AB...IJ', 'B...I'),
  ]) {
    testWidgets('$mode selects visible runs, copies literal periods and keeps the full semantics', (tester) async {
      final selection = _Selection(tester);
      await selection.pump(
        text.Text(
          const text.TextContent.rich(
            TextSpan(
              text: 'abcde',
              children: [TextSpan(text: 'fghij', semanticsLabel: 'suffix')],
            ),
          ),
          modifiers: const [text.UppercaseModifier()],
          ellipsis: mode,
        ),
        width: 98,
      );
      expect(find.semantics.byLabel('ABCDEsuffix'), findsOne);
      final start = tester.getTopLeft(find.byType(text.Text)) + const Offset(0, 7);
      expect(await selection.drag(start + const Offset(14, 0), start + const Offset(84, 0)), partial);
      final paragraph = find.descendant(of: find.byType(text.Text), matching: find.byType(RichText));
      expect(paragraph, paints..rect(color: _highlight));
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'] as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copied, partial);
      expect(await selection.selectAll(), full);
      selection.region.clearSelection();
      await tester.pump();
      expect(paragraph, isNot(paints..rect(color: _highlight)));
    });
  }

  testWidgets('stretched endpoints and the two spaces in the gap support partial and reversed drags', (tester) async {
    final selection = _Selection(tester);
    await selection.pump(const SizedBox(height: 84, child: text.Text(_pair)));
    final gap = find.descendant(of: find.byType(text.Text), matching: find.byType(FittedBox));
    expect(tester.getSize(gap), const Size(84, 14));
    final start = tester.getTopLeft(find.byType(text.Text)) + const Offset(0, 7);
    Offset at(double x) => start + Offset(x, 0);
    expect(await selection.drag(at(14), at(182)), 'eft  Rig');
    expect(await selection.drag(at(182), at(14)), 'eft  Rig');
    expect(await selection.drag(at(154), at(196)), 'igh');
    expect(await selection.selectAll(), 'Left  Right');
    expect(find.semantics.byLabel('Left  spoken'), findsOne);
    final box = tester.renderObject<RenderBox>(find.byType(text.Text));
    expect(box.getDryLayout(const BoxConstraints(maxWidth: 98)).width, 98);
    expect(box.getDryLayout(box.constraints), box.size);
    expect(await selection.selectAll(), 'Left  Right');
  });

  testWidgets('selection extends between neighboring native labels and across a truncated pair', (tester) async {
    final selection = _Selection(tester);
    await selection.pump(
      const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Before'),
          text.Text(_pair, semanticsLabel: 'description'),
          SelectionContainer.disabled(child: text.Text(_pair)),
          Text('After'),
        ],
      ),
      width: 98,
    );
    final from = tester.getTopLeft(find.text('Before')) + const Offset(28, 7);
    final to = tester.getTopLeft(find.text('After')) + const Offset(42, 7);
    expect(await selection.drag(from, to), 'foreLe...htAft');
    expect(await selection.selectAll(), 'BeforeLe...htAfter');
    expect(find.semantics.byLabel('description'), findsOne);
  });

  testWidgets('only the active compact participates after resizing and replacement', (tester) async {
    final selection = _Selection(tester);
    const sample = text.Text(
      text.TextContent.plain('Full   presentation'),
      compacts: [
        _pair,
        text.TextContent.plain('Item', ellipsis: text.TextEllipsis.start),
        text.TextContent.plain('X', modifiers: [text.PadModifier(minCharacters: 2, character: '_')]),
      ],
      modifiers: [text.UppercaseModifier()],
    );
    for (final (width, expected) in [
      (300.0, 'FULL PRESENTATION'),
      (190.0, 'LEFT  RIGHT'),
      (60.0, 'ITEM'),
      (45.0, '_X_'),
      (190.0, 'LEFT  RIGHT'),
      (300.0, 'FULL PRESENTATION'),
    ]) {
      await selection.pump(sample, width: width);
      expect(await selection.selectAll(), expected);
    }
    await selection.pump(const text.Text(text.TextContent.plain('New'), ellipsis: text.TextEllipsis.middle));
    expect(await selection.selectAll(), 'New');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('select all keeps the full clipped compact when soft wrapping is disabled', (tester) async {
    final selection = _Selection(tester);
    await selection.pump(
      const text.Text(
        text.TextContent.plain('London to Edinburgh'),
        compacts: [text.TextContent.plain('Train  407')],
        softWrap: false,
        overflow: TextOverflow.clip,
      ),
      width: 84,
    );
    expect(await selection.selectAll(), 'Train 407');
  });

  testWidgets('ellipsis alone, an empty result and restored text follow the available width', (tester) async {
    final selection = _Selection(tester);
    const sample = text.Text(
      text.TextContent.plain('long name'),
      ellipsis: text.TextEllipsis.start,
      textScaler: TextScaler.linear(2),
    );
    for (final (width, expected) in [(84.0, '...'), (83.0, null), (280.0, 'long name')]) {
      await selection.pump(sample, width: width, direction: TextDirection.rtl);
      expect(await selection.selectAll(), expected);
    }
  });

  testWidgets('hidden native spans cannot contribute nested selections', (tester) async {
    final selection = _Selection(tester);
    const sample = text.Text(
      text.TextContent.rich(
        TextSpan(
          children: [
            TextSpan(text: 'Before'),
            WidgetSpan(child: Text('inside')),
            TextSpan(text: 'after'),
          ],
        ),
      ),
      compacts: [text.TextContent.plain('Mini', ellipsis: text.TextEllipsis.middle)],
    );
    for (final width in [70.0, 350.0, 70.0]) {
      await selection.pump(sample, width: width);
      expect(await selection.selectAll(), width == 70 ? 'Mini' : 'Beforeinsideafter');
    }
  });

  testWidgets('hidden native text containing an object replacement character can be skipped', (tester) async {
    final selection = _Selection(tester);
    await selection.pump(
      const text.Text(text.TextContent.plain('Before\uFFFCafter'), compacts: [text.TextContent.plain('Mini')]),
      width: 70,
    );
    expect(await selection.selectAll(), 'Mini');
  });

  testWidgets('a scaled RTL pair keeps endpoint order and replaces the gap when abbreviated', (tester) async {
    final selection = _Selection(tester);
    const sample = text.Text(_pair, textScaler: TextScaler.linear(1.5));
    for (final width in [280.0, 147.0, 280.0]) {
      await selection.pump(sample, width: width, direction: TextDirection.rtl);
      expect(await selection.selectAll(), width == 147 ? 'Le...ht' : 'Left  Right');
    }
  });

  testWidgets('scaled RTL selection follows right-aligned glyphs and keyboard select all', (tester) async {
    final selection = _Selection(tester);
    await selection.pump(
      const text.Text(
        text.TextContent.plain('Label'),
        textScaler: TextScaler.linear(2),
        ellipsis: text.TextEllipsis.middle,
      ),
      direction: TextDirection.rtl,
    );
    final right = tester.getTopRight(find.byType(text.Text)) + const Offset(0, 14);
    expect(await selection.drag(right - const Offset(112, 0), right - const Offset(28, 0)), 'abe');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(selection.selected, 'Label');
  });
}
