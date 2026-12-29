import 'dart:ui' as ui;

import 'package:any_text/any_text.dart' as text;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _style = TextStyle(fontFamily: 'FlutterTest', fontSize: 14, color: Color(0xff000000));
const _rich = text.TextContent.rich(
  TextSpan(
    text: 'Ab',
    children: [
      TextSpan(
        text: ' \n  cdef',
        style: TextStyle(color: Color(0xff26754f)),
      ),
      TextSpan(
        text: 'GH',
        semanticsLabel: 'letters',
        style: TextStyle(fontSize: 16, color: Color(0xff355cde)),
      ),
    ],
  ),
);
const _pair = text.TextContent.stretched(
  text.TextContent.plain('Tasks', style: TextStyle(fontSize: 18)),
  text.TextContent.rich(
    TextSpan(
      text: '12',
      style: TextStyle(color: Color(0xff26754f)),
    ),
  ),
);

class _Count extends text.TextModifier {
  const _Count(this.onApply);
  final VoidCallback onApply;

  @override
  void apply(text.ModifierText text) => onApply();
}

class _Registrar implements SelectionRegistrar {
  final children = <Selectable>{};

  @override
  void add(Selectable selectable) => children.add(selectable);

  @override
  void remove(Selectable selectable) => children.remove(selectable);
}

void main() {
  testWidgets('one preparation serves multiple widths and repeated paints without rerunning modifiers', (tester) async {
    var transformations = 0;
    final layout = text.TextLayout(
      const text.TextContent.plain('Your tasks this week'),
      compacts: const [
        _pair,
        text.TextContent.plain('To\n  do now', ellipsis: text.TextEllipsis.middle),
      ],
      style: _style,
      modifiers: [_Count(() => transformations++)],
      requiredModifiers: const [text.UppercaseModifier()],
    );
    addTearDown(layout.dispose);
    expect(transformations, 4);
    expect(layout.naturalWidth, 280);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (width, index, expected, truncated) in [
      (300.0, 0, 'YOUR TASKS THIS WEEK', false),
      (150.0, 1, 'TASKS  12', false),
      (135.0, 2, 'TO DO NOW', false),
      (98.0, 2, 'TO...OW', true),
      (42.0, 2, '...', true),
      (0.0, 2, '', true),
      (150.0, 1, 'TASKS  12', false),
      (300.0, 0, 'YOUR TASKS THIS WEEK', false),
    ]) {
      final constraints = BoxConstraints(maxWidth: width);
      final size = layout.layout(constraints);
      expect(layout.layout(constraints), same(size));
      expect(layout.selectedIndex, index);
      expect(layout.plainText, expected);
      expect(layout.didExceedMaxLines, truncated);
      expect(layout.naturalWidth, 280);
      expect(size.width, index == 1 ? width : expected.length * 14);
      expect(layout.baseline(), greaterThan(0));
      layout.paint(canvas, Offset.zero);
      layout.paint(canvas, const Offset(20, 42));
    }
    recorder.endRecording().dispose();
    expect(transformations, 4);
  });

  testWidgets('concrete, context-free layouts match intrinsic, dry and live geometry and baseline', (tester) async {
    for (final content in [_rich, _pair, const text.TextContent.plain('One   two\nthree')]) {
      for (final mode in text.TextEllipsis.values) {
        final layout = text.TextLayout(
          content,
          style: _style,
          ellipsis: mode,
          textDirection: TextDirection.rtl,
          textScaler: const TextScaler.linear(1.5),
          locale: const Locale('ar'),
          textAlign: TextAlign.end,
        );
        addTearDown(layout.dispose);
        for (final width in [300.0, 111.0, 55.0, 300.0]) {
          await pumpText(
            tester,
            text.Text(content, ellipsis: mode, locale: const Locale('ar'), textAlign: TextAlign.end),
            width: width,
            direction: TextDirection.rtl,
            scale: 1.5,
            loose: true,
          );
          final box = tester.renderObject<RenderBox>(find.byType(text.Text));
          expect(layout.layout(box.constraints), box.size);
          expect(layout.naturalWidth, box.getMaxIntrinsicWidth(double.infinity));
          expect(layout.size, box.getDryLayout(box.constraints));
          expect(layout.baseline(), box.getDryBaseline(box.constraints, TextBaseline.alphabetic));
        }
      }
    }
  });

  testWidgets('deferred endpoints inherit context once and multiline ignores unused alternatives', (tester) async {
    var resolutions = 0;
    final source = text.TextSource.builder((context) {
      resolutions++;
      return text.TextContent.plain(Directionality.of(context) == TextDirection.rtl ? 'R' : 'Left');
    });
    final pair = text.TextContent.stretched(source, source);
    expect(() => text.TextLayout(pair), throwsArgumentError);
    late text.TextLayout layout;
    await pumpText(
      tester,
      Builder(
        builder: (context) {
          layout = text.TextLayout(pair, compacts: [source], context: context);
          return const SizedBox.shrink();
        },
      ),
      scale: 2,
      direction: TextDirection.rtl,
    );
    addTearDown(layout.dispose);
    expect(resolutions, 3);
    await tester.pumpWidget(const SizedBox());
    expect(layout.layout().width, 112);
    expect(layout.plainText, 'R  R');
    expect(layout.layout(const BoxConstraints(maxWidth: 60)).width, 28);
    expect(layout.plainText, 'R');
    expect(resolutions, 3);
    final multiline = text.TextLayout(
      const text.TextContent.plain('A \n  B'),
      maxLines: null,
      compacts: [source],
      style: _style,
    );
    addTearDown(multiline.dispose);
    expect(multiline.layout().height, 28);
    expect(multiline.plainText, 'A \n  B');
    expect(resolutions, 3);
  });

  testWidgets('layout rejects interactive spans and invalid limits, and guards its lifetime', (tester) async {
    const label = text.TextContent.plain('abc');
    final recognizer = TapGestureRecognizer();
    addTearDown(recognizer.dispose);
    for (final span in [
      const TextSpan(children: [WidgetSpan(child: SizedBox())]),
      TextSpan(text: 'link', recognizer: recognizer),
    ]) {
      expect(() => text.TextLayout(label, compacts: [text.TextContent.rich(span)]), throwsUnsupportedError);
    }
    expect(() => text.TextLayout(label, maxLines: 0), throwsArgumentError);
    expect(() => text.TextLayout(_pair, maxLines: 2), throwsUnsupportedError);
    expect(() => text.TextLayout(text.TextContent.stretched(_pair, label)), throwsUnsupportedError);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final layout = text.TextLayout(_pair, compacts: const [label]);
    expect(() => layout.size, throwsStateError);
    expect(() => layout.paint(canvas, Offset.zero), throwsStateError);
    expect(() => layout.layout(const BoxConstraints(minWidth: 30, maxWidth: 20)), throwsArgumentError);
    layout.layout();
    layout.dispose();
    layout.dispose();
    expect(() => layout.layout(), throwsStateError);
    expect(() => layout.plainText, throwsStateError);
    expect(() => layout.naturalWidth, throwsStateError);
    expect(() => layout.paint(canvas, Offset.zero), throwsStateError);
    recorder.endRecording().dispose();
  });

  testWidgets('soft wrapping inherits or overrides the surrounding style and keeps explicit breaks', (tester) async {
    const label = text.TextContent.plain('AA BB\nCC');
    for (final (inherited, softWrap, height) in [
      (false, null, 28.0),
      (false, true, 42.0),
      (true, false, 28.0),
      (true, null, 42.0),
    ]) {
      await pumpText(
        tester,
        DefaultTextStyle.merge(
          softWrap: inherited,
          child: text.Text(label, softWrap: softWrap, maxLines: null),
        ),
        width: 42,
      );
      final target = find.byType(text.Text);
      final box = tester.renderObject<RenderBox>(target);
      final layout = text.TextLayout(label, context: tester.element(target), softWrap: softWrap, maxLines: null);
      addTearDown(layout.dispose);
      expect(box.size, Size(42, height));
      expect(layout.layout(box.constraints), box.size);
      expect(layout.size, box.getDryLayout(box.constraints));
      expect(layout.baseline(), box.getDryBaseline(box.constraints, TextBaseline.alphabetic));
      expect(layout.naturalWidth, 70);
      expect(layout.plainText, 'AA BB\nCC');
    }
  });

  testWidgets('an inherited one-line limit still truncates at an explicit break with soft wrapping off', (
    tester,
  ) async {
    const label = text.TextContent.plain('AA BB\nCC');
    await pumpText(
      tester,
      DefaultTextStyle.merge(maxLines: 1, child: const text.Text(label, maxLines: null, softWrap: false)),
      width: 42,
    );
    final target = find.byType(text.Text);
    final paragraph = tester.renderObject<RenderParagraph>(target);
    final layout = text.TextLayout(label, context: tester.element(target), maxLines: null, softWrap: false);
    addTearDown(layout.dispose);
    expect(layout.layout(paragraph.constraints), const Size(42, 14));
    expect(paragraph.size, layout.size);
    expect(layout.plainText, 'AA BB\nCC');
    expect(paragraph.text.toPlainText(), layout.plainText);
    expect(paragraph.didExceedMaxLines, isTrue);
    expect(layout.didExceedMaxLines, isTrue);
  });

  testWidgets('standalone wrapping respects line limits, native ellipsis and whitespace overrides', (tester) async {
    const label = text.TextContent.plain('AA BB\nCC');
    for (final (wrap, lines, overflow, whitespace, height, exceeded) in [
      (null, null, TextOverflow.clip, null, 42.0, false),
      (true, 1, TextOverflow.clip, null, 14.0, true),
      (false, 1, TextOverflow.clip, null, 14.0, false),
      (false, 1, TextOverflow.clip, text.WhitespaceModifier.preserve, 14.0, true),
      (false, 2, TextOverflow.clip, null, 28.0, false),
      (false, 2, null, null, 28.0, true),
      (false, null, TextOverflow.clip, text.WhitespaceModifier.collapse, 14.0, false),
    ]) {
      final layout = text.TextLayout(
        label,
        style: _style,
        softWrap: wrap,
        maxLines: lines,
        overflow: overflow,
        modifiers: [?whitespace],
      );
      addTearDown(layout.dispose);
      expect(layout.layout(const BoxConstraints(maxWidth: 42)).height, height);
      expect(layout.didExceedMaxLines, exceeded);
    }
  });

  testWidgets('a single line fades at the bottom when wrapping and at the trailing edge otherwise', (tester) async {
    const label = text.TextContent.plain('AB CD EF');
    for (final wrap in [true, false]) {
      await pumpText(
        tester,
        RepaintBoundary(
          key: const Key('capture'),
          child: text.Text(label, softWrap: wrap, maxLines: 1, overflow: TextOverflow.fade),
        ),
        width: 70,
      );
      final layout = text.TextLayout(label, style: _style, softWrap: wrap, maxLines: 1, overflow: TextOverflow.fade);
      addTearDown(layout.dispose);
      expect(layout.layout(const BoxConstraints.tightFor(width: 70)), const Size(70, 14));
      expect(layout.didExceedMaxLines, wrap);
      final pixels = await _comparePixels(tester, layout, 'single-line fade softWrap=$wrap', offset: Offset.zero);
      // The test font fills each 14 px glyph. Sample the bottom of A and the right edge of D.
      int alpha(int x, int y) => pixels[(y * 70 + x) * 4 + 3];
      final faded = inExclusiveRange(0, 255);
      expect(alpha(3, 11), wrap ? faded : 255);
      expect(alpha(66, 3), wrap ? 255 : faded);
    }
  });

  testWidgets('inherited typography and horizontal fades survive relayout in both directions', (tester) async {
    const label = text.TextContent.rich(
      TextSpan(
        text: 'Total ',
        children: [TextSpan(text: 'amount', style: TextStyle(fontSize: 20, letterSpacing: 3))],
      ),
      overflow: TextOverflow.fade,
    );
    for (final direction in TextDirection.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: const MediaQuery(
            data: MediaQueryData(
              boldText: true,
              letterSpacingOverride: 1,
              wordSpacingOverride: 2,
              lineHeightScaleFactorOverride: 1.5,
            ),
            child: DefaultTextStyle(
              style: _style,
              softWrap: false,
              child: Center(
                child: RepaintBoundary(
                  key: Key('capture'),
                  child: Padding(
                    padding: EdgeInsets.all(7),
                    child: SizedBox(width: 98, child: text.Text(label)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final target = find.byType(text.Text);
      final layout = text.TextLayout(label, context: tester.element(target));
      addTearDown(layout.dispose);
      final box = tester.renderObject<RenderBox>(target);
      expect(layout.naturalWidth, box.getMaxIntrinsicWidth(double.infinity));
      for (var i = 0; i < 2; i++) {
        expect(layout.layout().width, greaterThan(98));
        expect(layout.layout(box.constraints), box.size);
        expect(layout.plainText, 'Total amount');
        await _comparePixels(tester, layout, 'horizontal fade $direction');
      }
    }
  });

  testWidgets('pixels match native overflow, aligned custom lines and stretched endpoints with and without selection', (
    tester,
  ) async {
    const paragraphs = [
      text.Text(_rich, textAlign: TextAlign.center),
      text.Text(_rich, textAlign: TextAlign.end, ellipsis: text.TextEllipsis.start),
      text.Text(_rich, textAlign: TextAlign.center, ellipsis: text.TextEllipsis.middle),
      text.Text(_pair),
      text.Text(text.TextContent.plain('Long primary label'), compacts: [_rich], modifiers: [text.UppercaseModifier()]),
      text.Text(text.TextContent.plain('One\nTwo\nThree'), maxLines: 2, overflow: TextOverflow.fade),
      text.Text(text.TextContent.plain('Very long label'), overflow: TextOverflow.clip),
      text.Text(text.TextContent.plain('Very long label'), overflow: TextOverflow.visible),
      text.Text(_rich, softWrap: false, overflow: TextOverflow.clip),
      text.Text(_rich, softWrap: false, maxLines: null, overflow: TextOverflow.visible),
      text.Text(_rich, softWrap: false, maxLines: 2, overflow: TextOverflow.ellipsis),
      text.Text(_rich, softWrap: true, ellipsis: text.TextEllipsis.middle),
      text.Text(_pair, softWrap: true),
      text.Text(
        text.TextContent.plain('Long primary label'),
        compacts: [_rich],
        softWrap: false,
        overflow: TextOverflow.fade,
      ),
    ];
    final registrar = _Registrar();
    for (final sample in paragraphs) {
      for (final width in [125.0, 267.0]) {
        for (final direction in TextDirection.values) {
          for (final selectable in [false, true]) {
            await pumpText(
              tester,
              RepaintBoundary(
                key: const Key('capture'),
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: selectable ? SelectionRegistrarScope(registrar: registrar, child: sample) : sample,
                ),
              ),
              width: width + 14,
              scale: 1.25,
              direction: direction,
            );
            final layout = text.TextLayout(
              sample.content,
              context: tester.element(find.byType(text.Text)),
              compacts: sample.compacts,
              textAlign: sample.textAlign,
              softWrap: sample.softWrap,
              maxLines: sample.maxLines,
              ellipsis: sample.ellipsis,
              overflow: sample.overflow,
              modifiers: sample.modifiers,
            );
            try {
              expect(layout.layout(BoxConstraints.tightFor(width: width)), tester.getSize(find.byType(text.Text)));
              await _comparePixels(
                tester,
                layout,
                '${sample.content} ${sample.ellipsis} ${sample.overflow} softWrap=${sample.softWrap} '
                '$width $direction selectable=$selectable',
              );
            } finally {
              layout.dispose();
            }
          }
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    expect(registrar.children, isEmpty);
  });
}

Future<Uint8List> _comparePixels(
  WidgetTester tester,
  text.TextLayout layout,
  String description, {
  Offset offset = const Offset(7, 7),
}) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('capture')));
  final pixels = await tester.runAsync(() async {
    final expected = await boundary.toImage();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final before = canvas.getSaveCount();
    layout.paint(canvas, offset);
    expect(canvas.getSaveCount(), before);
    final picture = recorder.endRecording();
    final actual = await picture.toImage(expected.width, expected.height);
    try {
      final a = await actual.toByteData(format: ui.ImageByteFormat.rawRgba);
      final b = await expected.toByteData(format: ui.ImageByteFormat.rawRgba);
      return (a!.buffer.asUint8List(), b!.buffer.asUint8List());
    } finally {
      expected.dispose();
      actual.dispose();
      picture.dispose();
    }
  });
  expect(listEquals(pixels!.$1, pixels.$2), isTrue, reason: description);
  return pixels.$1;
}
