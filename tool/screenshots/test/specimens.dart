part of 'overview_test.dart';

Widget overview(Widget content) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: const Locale('en', 'US'),
  theme: ThemeData(
    fontFamily: 'Inter',
    scaffoldBackgroundColor: DemoColors.background,
    colorScheme: ColorScheme.fromSeed(seedColor: DemoColors.blue, primary: DemoColors.blue, onSurface: DemoColors.ink),
  ),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(32), child: content),
  ),
);

Widget card(Widget child, {double padding = 20}) => DecoratedBox(
  decoration: BoxDecoration(
    color: DemoColors.surface,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: DemoColors.divider),
  ),
  child: Padding(padding: EdgeInsets.all(padding), child: child),
);

const caption = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: DemoColors.secondary);
const label = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: DemoColors.ink);

Widget bordersGallery() {
  final items = {for (final item in borders.examples().whereType<borders.E>()) item.title: item};
  return overview(
    GridView.count(
      crossAxisCount: 3,
      crossAxisSpacing: 14,
      mainAxisSpacing: 14,
      padding: EdgeInsets.zero,
      children: [
        for (final (name, display, end) in [
          ('Mixed corners', 'Mixed corners', false),
          ('Gradient steps', 'Gradient fill', false),
          ('Multi', 'Layered edges', false),
          ('Bounded waves', 'Soft shadow', false),
          ('Gradient dash', 'Dashed curve', false),
          ('NotchCorner', 'Notched corners', false),
          ('Ticket', 'Ticket', false),
          ('Crown', 'Crown', true),
          ('Cut gem', 'Cut gem', false),
        ])
          card(
            Column(
              children: [
                Expanded(
                  child: Center(
                    child: Transform.scale(
                      scale: name == 'Crown' ? 0.59 : 0.78,
                      child: Container(
                        width: name == 'Cut gem' ? 152 : 200,
                        height: name == 'Cut gem' ? 110 : 100,
                        decoration: end ? items[name]!.end : items[name]!.begin,
                      ),
                    ),
                  ),
                ),
                Text(display, style: caption),
              ],
            ),
          ),
      ],
    ),
  );
}

Widget cardGrid(List<Widget> cards) {
  const columns = 3;
  return overview(
    Column(
      spacing: 14,
      children: [
        for (var i = 0; i < cards.length; i += columns)
          Expanded(
            child: Row(spacing: 14, children: [for (final tile in cards.skip(i).take(columns)) Expanded(child: tile)]),
          ),
      ],
    ),
  );
}

Widget sparklineGallery() => cardGrid([
  for (final plot in sparklines.galleryPlots.entries)
    card(
      Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Center(child: plot.value),
            ),
          ),
          const SizedBox(height: 16),
          Text(plot.key, style: caption),
        ],
      ),
    ),
]);

Widget formatGallery() {
  const preset = TextStyle(fontSize: 14, color: DemoColors.secondary);
  const input = TextStyle(fontSize: 17, color: DemoColors.secondary);
  const result = TextStyle(fontFamily: 'Noto Sans', fontSize: 28, fontWeight: FontWeight.w700, color: DemoColors.blue);

  Widget line(String value, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(value, style: style),
  );

  return cardGrid([
    for (final example in numbers.CompactExampleApp.examples)
      card(
        Column(
          children: [
            line(example.feature, label),
            const SizedBox(height: 4),
            line(example.preset, preset),
            const Spacer(),
            line(example.result, result),
            line(example.input, input),
          ],
        ),
      ),
  ]);
}

Widget timeGallery() {
  const feature = TextStyle(fontSize: 15, color: DemoColors.secondary);
  const format = TextStyle(fontSize: 14, color: DemoColors.secondary);
  final value = caption.copyWith(color: DemoColors.blue);

  Widget line(String name, String text) => Expanded(
    child: Row(
      spacing: 8,
      children: [
        Text(name, style: format),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(text, style: value),
          ),
        ),
      ],
    ),
  );

  return cardGrid([
    for (final example in time.FormatShowcase.examples)
      card(
        Column(
          children: [
            Text(example.language, style: label),
            const SizedBox(height: 4),
            Text(example.feature, style: feature),
            const SizedBox(height: 14),
            for (final entry in example.formats.entries) line(entry.key, entry.value),
          ],
        ),
      ),
  ]);
}

Widget treemapGallery() => overview(
  spending.spendingBreakdown(
    groupBuilder: (name, amount, chart) => card(
      Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                style: label,
                children: [
                  TextSpan(text: name),
                  TextSpan(text: '  $amount', style: caption),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: chart),
        ],
      ),
      padding: 16,
    ),
  ),
);

Widget layoutExamples() {
  Widget toolbars(String title, List<double> widths, {required bool compacts}) => card(
    Column(
      spacing: 8,
      children: [
        for (final width in widths)
          SizedBox(
            width: width,
            child: layout.PhotoToolbar(compacts: compacts),
          ),
        Text(title, style: caption),
      ],
    ),
    padding: 16,
  );
  return overview(
    Column(
      spacing: 14,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // For each shortened row, subtract the spacer's measured width with the bundled Inter font.
        toolbars(layout.PhotoToolbar.ellipsisTitle, [704, 464.0040283203125, 318.0458221435547], compacts: false),
        toolbars(layout.PhotoToolbar.compactTitle, [704, 278.3681182861328, 244.4597625732422], compacts: true),
        Expanded(
          child: card(
            const Column(
              spacing: 10,
              children: [
                Expanded(child: layout.CategoryGrid()),
                Text('Named grid areas', style: caption),
              ],
            ),
            padding: 16,
          ),
        ),
      ],
    ),
  );
}

Widget typeSpecimen() {
  const muted = TextStyle(color: DemoColors.secondary);
  const sizeStyle = TextStyle(color: DemoColors.blue, fontWeight: FontWeight.w700);
  const fullSize = adaptive.TextContent.plain('1 276 MB', style: sizeStyle);
  const compactSize = adaptive.TextContent.plain('1.2 GB', style: sizeStyle);

  const name = TextSpan(text: 'some long project file');
  const file = TextSpan(
    children: [
      name,
      TextSpan(text: '.pdf', style: muted),
    ],
  );
  const path = TextSpan(
    children: [
      TextSpan(text: 'path/', style: muted),
      file,
    ],
  );
  const fullPath = TextSpan(
    children: [
      TextSpan(text: '/some/', style: muted),
      path,
    ],
  );

  const row = adaptive.Text(
    adaptive.TextContent.stretched(adaptive.TextContent.rich(fullPath), fullSize),
    compacts: [
      adaptive.TextContent.stretched(adaptive.TextContent.rich(path), fullSize),
      adaptive.TextContent.stretched(adaptive.TextContent.rich(file), fullSize),
      adaptive.TextContent.stretched(adaptive.TextContent.rich(file), compactSize),
      adaptive.TextContent.stretched(adaptive.TextContent.rich(name), compactSize),
    ],
    ellipsis: adaptive.TextEllipsis.middle,
    style: TextStyle(fontSize: 27.5, letterSpacing: -0.4, fontWeight: FontWeight.w500, color: DemoColors.ink),
    semanticsLabel: '/some/path/some long project file.pdf, 1 276 MB',
  );

  // One width for each presentation, then a final width that triggers middle ellipsis.
  const widths = <double>[736, 630, 548, 486, 428, 372];
  return overview(
    Column(
      spacing: 14,
      children: [
        for (final width in widths)
          Expanded(
            child: SizedBox(
              width: width,
              child: card(const Center(child: row), padding: 24),
            ),
          ),
      ],
    ),
  );
}
