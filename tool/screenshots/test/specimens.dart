part of 'overview_test.dart';

Widget sheet(String title, String subtitle, Widget content) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: const Locale('en', 'US'),
  theme: ThemeData(
    fontFamily: 'Inter',
    scaffoldBackgroundColor: DemoColors.background,
    colorScheme: ColorScheme.fromSeed(seedColor: DemoColors.blue, primary: DemoColors.blue, onSurface: DemoColors.ink),
  ),
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700, letterSpacing: -1, color: DemoColors.ink),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(fontSize: 19, color: DemoColors.secondary)),
          const SizedBox(height: 24),
          content,
        ],
      ),
    ),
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
  return sheet(
    'Borders and shapes',
    'Side profiles, gradients and custom outlines from the gallery.',
    Expanded(
      child: GridView.count(
        crossAxisCount: 3,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 1.18,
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
              padding: 12,
            ),
        ],
      ),
    ),
  );
}

Widget accountComparison() {
  Widget panel(double width) => SizedBox(
    width: width,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${width.round()} px', style: caption),
        const SizedBox(height: 12),
        const layout.AccountPreview(),
      ],
    ),
  );
  Widget line(String title, String body) => Row(
    children: [
      SizedBox(
        width: 98,
        child: Text(title, style: label.copyWith(color: DemoColors.blue)),
      ),
      Text(body, style: caption),
    ],
  );
  return sheet(
    'Responsive layouts',
    'The same account card at two different widths.',
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [panel(424), const SizedBox(width: 20), panel(292)],
          ),
          const Spacer(),
          card(
            Column(
              children: [
                line('Flex', 'The account name shares space with the statement action.'),
                const Divider(height: 32, color: DemoColors.divider),
                line('Grid', 'The balance stays aligned with its description.'),
                const Divider(height: 32, color: DemoColors.divider),
                line('Wrap', 'Labels move to the next line when space runs out.'),
              ],
            ),
            padding: 24,
          ),
        ],
      ),
    ),
  );
}

Widget typeSpecimen() {
  const pair = adaptive.Text(
    adaptive.TextContent.stretched(
      adaptive.TextContent.plain('Completed tasks'),
      adaptive.TextContent.rich(
        TextSpan(
          text: '128 of 150',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    ),
    compacts: [
      adaptive.TextContent.stretched(adaptive.TextContent.plain('Done'), adaptive.TextContent.plain('128/150')),
      adaptive.TextContent.plain('85%'),
    ],
  );
  const file = adaptive.TextContent.rich(
    TextSpan(
      children: [
        TextSpan(
          text: 'Report',
          style: TextStyle(fontWeight: FontWeight.bold, color: DemoColors.blue),
        ),
        TextSpan(text: ' — field observations, December 2026'),
        TextSpan(
          text: '.pdf',
          style: TextStyle(fontWeight: FontWeight.bold, color: DemoColors.blue),
        ),
      ],
    ),
  );
  Widget sample(String name, double width, Widget value) => Row(
    children: [
      SizedBox(width: 160, child: Text(name, style: caption)),
      SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Color(0xFFEEF3FF),
            border: Border.symmetric(vertical: BorderSide(color: Color(0xFF87ABF8), width: 2)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: 'Inter', fontSize: 24, color: DemoColors.ink),
              child: value,
            ),
          ),
        ),
      ),
    ],
  );
  Widget section(String title, List<Widget> rows) => card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: label),
        const SizedBox(height: 8),
        for (final row in rows) ...[const SizedBox(height: 16), row],
      ],
    ),
    padding: 26,
  );
  return sheet(
    'Adaptive text',
    'See how one label responds as the available space changes.',
    Column(
      children: [
        section('Ordered alternatives', [
          for (final width in [486.0, 244.0, 108.0]) sample('${width.round()} px', width, pair),
        ]),
        const SizedBox(height: 20),
        section('Rich text truncation', [
          sample('Start ellipsis', 420, const adaptive.Text(file, ellipsis: adaptive.TextEllipsis.start)),
          sample('Middle ellipsis', 420, const adaptive.Text(file, ellipsis: adaptive.TextEllipsis.middle)),
        ]),
      ],
    ),
  );
}

Widget gridDiagram() {
  final tree = engine.LayoutTree();
  final children = List.generate(6, (_) => tree.leaf());
  final root = tree.grid(
    style: const engine.NodeStyle(),
    layout: engine.GridStyle(
      columns: [engine.Track.px(132), engine.Track.fr(2), engine.Track.fr(1)],
      rows: [engine.Track.fr(1), engine.Track.fr(1)],
      columnGap: 12,
      rowGap: 12,
    ),
    children: children,
  );
  Widget view(double width) {
    final result = engine.computeLayout(tree, root, engine.LayoutInput.tight(width: width, height: 148));
    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${width.round()} px', style: label),
              const Spacer(),
              Text('12 px gaps', style: caption),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: width,
            height: 148,
            child: Stack(
              children: [
                for (final (index, id) in children.indexed)
                  Builder(
                    builder: (context) {
                      final rect = result[id].rect;
                      final color = [DemoColors.blue, DemoColors.teal, DemoColors.purple][index % 3];
                      return Positioned(
                        left: rect.x,
                        top: rect.y,
                        width: rect.width,
                        height: rect.height,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: index < 3 ? color : color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              index < 3 ? ['132 px', '2fr', '1fr'][index] : '${rect.width.round()} px',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: index < 3 ? Colors.white : DemoColors.ink,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
      padding: 26,
    );
  }

  return sheet(
    'Grid geometry',
    'A fixed first track and two flexible tracks share the same row.',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        view(678),
        const SizedBox(height: 20),
        view(426),
        const SizedBox(height: 20),
        const Text('The two flexible tracks divide the remaining width in a 2:1 ratio.', style: caption),
      ],
    ),
  );
}
