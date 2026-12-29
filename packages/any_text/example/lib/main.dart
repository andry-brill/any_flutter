import 'dart:math' as math;

import 'package:any_text/any_text.dart' as text;
import 'package:material_ui/material_ui.dart';

import 'demo_palette.dart';

void main() => runApp(const TextExample());

const _ink = DemoColors.text;
const _accent = DemoColors.blue;
const _muted = DemoColors.gray;
final _paper = DemoColors.canvas;
const _highlight = TextStyle(fontWeight: FontWeight.bold, color: _accent);

// Keep the size visible as the path shortens, then compact the size and filename.
const _fileName = TextSpan(text: 'Summer vacation');
const _file = TextSpan(
  children: [
    _fileName,
    TextSpan(
      text: '.pdf',
      style: TextStyle(color: _muted),
    ),
  ],
);
const _folder = TextSpan(
  children: [
    TextSpan(
      text: 'Travel/',
      style: TextStyle(color: _muted),
    ),
    _file,
  ],
);
const _path = TextSpan(
  children: [
    TextSpan(
      text: '/Documents/',
      style: TextStyle(color: _muted),
    ),
    _folder,
  ],
);
const _size = text.TextContent.plain('1 200 MB', style: _highlight);
const _shortSize = text.TextContent.plain('1.2 GB', style: _highlight);
const travelFileRow = text.Text(
  text.TextContent.stretched(text.TextContent.rich(_path), _size),
  compacts: [
    text.TextContent.stretched(text.TextContent.rich(_folder), _size),
    text.TextContent.stretched(text.TextContent.rich(_file), _size),
    text.TextContent.stretched(text.TextContent.rich(_file), _shortSize),
    text.TextContent.stretched(text.TextContent.rich(_fileName), _shortSize),
  ],
  ellipsis: text.TextEllipsis.middle,
  semanticsLabel: '/Documents/Travel/Summer vacation.pdf, 1 200 MB',
);

class _HighlightUppercase extends text.TextModifier {
  const _HighlightUppercase() : super(priority: text.ModifierPriority.styling);

  @override
  void apply(text.ModifierText value) {
    for (final run in value.editableRuns) {
      if (run.text == run.text.toUpperCase()) run.style = run.style.merge(_highlight);
    }
  }
}

class TextExample extends StatelessWidget {
  const TextExample({super.key});

  static const examples = _SpecimenState.examples;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'any_text · Type specimen',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: DemoColors.scheme,
      scaffoldBackgroundColor: _paper,
      sliderTheme: const SliderThemeData(trackHeight: 4),
    ),
    home: const _Specimen(),
  );
}

class _Specimen extends StatefulWidget {
  const _Specimen();

  @override
  State<_Specimen> createState() => _SpecimenState();
}

class _SpecimenState extends State<_Specimen> {
  double fraction = .48;
  double scale = 1;
  bool rtl = false;

  bool uppercase = true;
  bool padded = true;

  static text.TextContent _directionLabel(BuildContext context) =>
      text.TextContent.plain(Directionality.of(context) == TextDirection.rtl ? 'Right to left' : 'Left to right');

  static const examples = <(String, text.Text)>[
    (
      'Ordered compacts',
      text.Text(
        text.TextContent.plain('Wednesday, 16 December 2026'),
        compacts: [
          text.TextContent.plain('Wed, 16 Dec 2026'),
          text.TextContent.plain('16 Dec'),
          text.TextContent.plain('16'),
        ],
      ),
    ),
    ('Adaptive file row', travelFileRow),
    (
      'Stretched pair',
      text.Text(
        text.TextContent.stretched(text.TextContent.plain('Completed tasks'), text.TextContent.plain('128 of 150')),
      ),
    ),
    (
      'Mixed pair · independent modifiers',
      text.Text(
        text.TextContent.stretched(
          text.TextContent.plain('Distance this week', modifiers: [text.UppercaseModifier()]),
          text.TextContent.rich(TextSpan(text: '42.195 km', style: _highlight)),
        ),
        compacts: [
          text.TextContent.stretched(text.TextContent.plain('Distance'), text.TextContent.plain('42 km')),
          text.TextContent.rich(TextSpan(text: '42 km', style: _highlight)),
        ],
      ),
    ),
    (
      'Start ellipsis',
      text.Text(text.TextContent.plain('Documents / Summer trip / Tickets.pdf'), ellipsis: text.TextEllipsis.start),
    ),
    (
      'Rich middle ellipsis',
      text.Text(
        text.TextContent.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Report', style: _highlight),
              TextSpan(text: ' — field observations, December'),
              TextSpan(text: '.pdf', style: _highlight),
            ],
          ),
        ),
        ellipsis: text.TextEllipsis.middle,
      ),
    ),
    ('End ellipsis', text.Text(text.TextContent.plain('An ordinary label uses Flutter’s native end ellipsis.'))),
    (
      'Grapheme clusters',
      text.Text(
        text.TextContent.plain('Cafe\u0301 · 👩🏽‍💻 · 東京 · 👨‍👩‍👧‍👦 · نهاية'),
        ellipsis: text.TextEllipsis.middle,
      ),
    ),
    ('Single-line normalization', text.Text(text.TextContent.plain('One\n    continuous\r\n  line'))),
    ('Deferred direction label', text.Text(text.TextSource.builder(_directionLabel))),
    (
      'Multiline · 3 lines',
      text.Text(
        text.TextContent.plain(
          'A second line starts here.\nDrag the width control to see ordinary wrapping and native overflow.',
        ),
        maxLines: 3,
      ),
    ),
    (
      'Train details · soft wrapping off',
      text.Text(
        text.TextContent.plain('London King’s Cross to Edinburgh Waverley\nPlatform 6 · Departs at 14:35'),
        softWrap: false,
        maxLines: null,
        overflow: TextOverflow.clip,
      ),
    ),
  ];

  Widget slider(String name, String value, Slider control) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          Text(
            value,
            style: const TextStyle(color: _accent, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      control,
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final samples = <(String, Widget)>[
                  ...examples,
                  (
                    'Combine modifiers',
                    text.Text(
                      const text.TextContent.plain('Go'),
                      modifiers: [
                        const _HighlightUppercase(),
                        if (uppercase) const text.UppercaseModifier(),
                        if (padded) const text.PadModifier(minCharacters: 4, character: '·'),
                      ],
                      style: const TextStyle(backgroundColor: DemoColors.blueTint),
                    ),
                  ),
                  ('Calendar cells · canvas', const _CanvasDates()),
                ];
                final available = (bounds.maxWidth - 32).clamp(0.0, 788.0);
                final width = (available * fraction).roundToDouble().clamp(0.0, available);
                final widthSlider = slider(
                  'Width',
                  '${width.round()} px',
                  Slider(
                    key: const Key('width'),
                    min: .1,
                    value: fraction,
                    onChanged: (v) => setState(() => fraction = v),
                  ),
                );
                final scaleSlider = slider(
                  'Text scale',
                  '${(scale * 100).round()}%',
                  Slider(
                    key: const Key('scale'),
                    min: .75,
                    max: 2,
                    divisions: 25,
                    value: scale,
                    onChanged: (v) => setState(() => scale = v),
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'any_text',
                            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -1),
                          ),
                        ),
                        const Text('RTL', style: TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        Switch(key: const Key('rtl'), value: rtl, onChanged: (v) => setState(() => rtl = v)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (bounds.maxWidth >= 480)
                      Row(
                        children: [
                          Expanded(child: widthSlider),
                          const SizedBox(width: 32),
                          Expanded(child: scaleSlider),
                        ],
                      )
                    else ...[
                      widthSlider,
                      scaleSlider,
                    ],
                    const Divider(height: 1),
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('Drag across the text samples to select and copy.', style: TextStyle(color: _muted)),
                    ),
                    Expanded(
                      child: SelectionArea(
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          itemCount: samples.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final (title, sample) = samples[i];
                            return DecoratedBox(
                              decoration: BoxDecoration(
                                color: DemoColors.background,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${(i + 1).toString().padLeft(2, '0')}   $title',
                                      style: const TextStyle(color: _muted, fontSize: 13, fontWeight: FontWeight.w600),
                                    ),
                                    if (i == examples.length)
                                      Wrap(
                                        children: [
                                          FilterChip(
                                            key: const Key('uppercase'),
                                            label: const Text('Uppercase'),
                                            selected: uppercase,
                                            onSelected: (v) => setState(() => uppercase = v),
                                          ),
                                          FilterChip(
                                            key: const Key('pad'),
                                            label: const Text('Pad'),
                                            selected: padded,
                                            onSelected: (v) => setState(() => padded = v),
                                          ),
                                        ],
                                      ),
                                    const SizedBox(height: 12),
                                    SizedBox(
                                      key: ValueKey('sample-$i'),
                                      width: width,
                                      child: DecoratedBox(
                                        decoration: const BoxDecoration(
                                          color: DemoColors.blueTint,
                                          border: Border.symmetric(vertical: BorderSide(color: DemoColors.blueTint)),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                          child: Directionality(
                                            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                                            child: MediaQuery(
                                              data: MediaQuery.of(context)
                                                  .copyWith(textScaler: TextScaler.linear(scale)),
                                              child: DefaultTextStyle(
                                                style: const TextStyle(fontSize: 18, height: 1.4, color: _ink),
                                                child: sample,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _CanvasDates extends StatefulWidget {
  const _CanvasDates();

  @override
  State<_CanvasDates> createState() => _CanvasDatesState();
}

class _CanvasDatesState extends State<_CanvasDates> {
  static const _days = [('Monday', '14'), ('Tuesday', '15'), ('Wednesday', '16')];
  List<text.TextLayout> _labels = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _releaseLabels();
    _labels = [
      for (final (day, date) in _days)
        text.TextLayout(
          text.TextContent.plain('$day $date'),
          context: context,
          compacts: [text.TextContent.plain('${day.substring(0, 3)} $date'), text.TextContent.plain(date)],
          textAlign: TextAlign.center,
        ),
    ];
  }

  void _releaseLabels() {
    for (final label in _labels) {
      label.dispose();
    }
  }

  @override
  void dispose() {
    _releaseLabels();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: _days.map((day) => '${day.$1} ${day.$2}').join(', '),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final cell = BoxConstraints.tightFor(width: bounds.maxWidth / _labels.length);
        final height = _labels.map((label) => label.layout(cell).height).reduce(math.max);
        return CustomPaint(
          key: const Key('calendar'),
          size: Size(bounds.maxWidth, height),
          painter: _CalendarPainter(_labels, Directionality.of(context)),
        );
      },
    ),
  );
}

class _CalendarPainter extends CustomPainter {
  const _CalendarPainter(this.labels, this.direction);

  final List<text.TextLayout> labels;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final divider = Paint()..color = DemoColors.divider;
    final width = size.width / labels.length;
    for (final (index, label) in labels.indexed) {
      final column = direction == TextDirection.ltr ? index : labels.length - 1 - index;
      final x = column * width;
      if (column > 0) canvas.drawLine(Offset(x, 0), Offset(x, size.height), divider);
      label.paint(canvas, Offset(x, (size.height - label.size.height) / 2));
    }
  }

  @override
  bool shouldRepaint(_CalendarPainter oldDelegate) =>
      labels != oldDelegate.labels || direction != oldDelegate.direction;
}
