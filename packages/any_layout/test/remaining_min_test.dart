import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  for (final axis in Axis.values) {
    final row = axis == Axis.horizontal;
    double main(Size size) => row ? size.width : size.height;
    (double, double) range(BoxConstraints c) => row ? (c.minWidth, c.maxWidth) : (c.minHeight, c.maxHeight);
    Widget box(String name, double extent) => tile(name, row ? extent : 40, row ? 40 : extent);
    Widget scroll(Widget child, {double max = double.infinity}) => frame(
      SingleChildScrollView(
        scrollDirection: axis,
        child: ConstrainedBox(
          constraints: row
              ? BoxConstraints(minWidth: 200, maxWidth: max)
              : BoxConstraints(minHeight: 200, maxHeight: max),
          child: child,
        ),
      ),
      width: row ? 320 : 40,
      height: row ? 40 : 320,
    );

    testWidgets('scrolling ${axis.name} LayoutBuilder sees only the remaining constraints', (tester) async {
      final offers = <(double, double)>[];
      Widget build(layout.RemainingMin mode, double content, {double header = 40, double gap = 10}) => scroll(
        layout.Flex(
          key: const ValueKey('flex'),
          direction: axis,
          spacing: gap,
          children: [
            box('title', header),
            layout.FlexItem(
              remainingMin: mode,
              child: LayoutBuilder(
                builder: (_, bounds) {
                  offers.add(range(bounds));
                  return box('body', content);
                },
              ),
            ),
          ],
        ),
      );
      const fixed = layout.RemainingMin.fixed, grow = layout.RemainingMin.grow;
      for (final (mode, content, header, gap, low, actual) in [
        (grow, 100.0, 40.0, 10.0, 150.0, 150.0),
        (grow, 260.0, 40.0, 10.0, 150.0, 260.0),
        (fixed, 260.0, 40.0, 10.0, 150.0, 150.0),
        (fixed, 100.0, 75.0, 15.0, 110.0, 110.0),
        (fixed, 100.0, 210.0, 10.0, 0.0, 0.0),
        (grow, 100.0, 210.0, 10.0, 0.0, 100.0),
      ]) {
        offers.clear();
        await tester.pumpWidget(build(mode, content, header: header, gap: gap));
        expect(offers, [(low, mode == fixed ? low : double.infinity)]);
        expect(main(tester.getSize(key('body'))), actual);
        expect(main(tester.getSize(key('flex'))), header + gap + actual);
      }
    });

    testWidgets('${axis.name} keeps the finite incoming range under both MainAxisSize settings', (tester) async {
      final offers = <(double, double)>[];
      for (final size in MainAxisSize.values) {
        for (final content in [180.0, 260.0]) {
          offers.clear();
          await tester.pumpWidget(
            scroll(
              layout.Flex(
                key: const ValueKey('flex'),
                direction: axis,
                mainAxisSize: size,
                mainAxisAlignment: MainAxisAlignment.end,
                gapBetween: (a, b) => 10,
                children: [
                  layout.FlexItem(
                    remainingMin: layout.RemainingMin.grow,
                    child: LayoutBuilder(
                      builder: (_, bounds) {
                        offers.add(range(bounds));
                        return box('body', content);
                      },
                    ),
                  ),
                  box('title', 40),
                ],
              ),
              max: 280,
            ),
          );
          expect(offers, [(150.0, 230.0)]);
          final actual = content.clamp(150.0, 230.0);
          final extent = size == MainAxisSize.max ? 280 : actual + 50;
          expect(main(tester.getSize(key('flex'))), extent);
          expect(main(tester.getSize(key('body'))), actual);
          final offset = tester.getTopLeft(key('body')) - tester.getTopLeft(key('flex'));
          expect(row ? offset.dx : offset.dy, extent - 50 - actual);
        }
      }
    });

    testWidgets('${axis.name} preserves bounds, weights and dry layout across child replacement', (tester) async {
      const item = layout.FlexItem(
        remainingMin: layout.RemainingMin.grow,
        weight: 3,
        minMain: 20,
        maxMain: 180,
        child: SizedBox.shrink(),
      );
      final flex = layout.Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        children: [
          layout.FlexItem(remainingMin: layout.RemainingMin.fixed, child: box('first', 10)),
          item.withChild(box('second', 220)),
        ],
      );
      await tester.pumpWidget(scroll(flex, max: 280));
      final render = tester.renderObject<layout.RenderLayoutBox>(find.byWidget(flex));
      expect(main(tester.getSize(key('first'))), 50);
      expect(main(tester.getSize(key('second'))), 180);
      expect(main(render.size), 230);
      expect(render.getDryLayout(render.constraints), render.size);
      final other = row
          ? const BoxConstraints(minWidth: 100, maxWidth: 120)
          : const BoxConstraints(minHeight: 100, maxHeight: 120);
      expect(main(render.getDryLayout(other)), 120);
      expect(main(render.size), 230);
    });

    testWidgets('${axis.name} measures a remaining item once after mixed siblings take their shares', (tester) async {
      final offers = <(double, double)>[], controls = <(double, double)>[];
      final endpoints = <(int, int)>[];
      for (final mode in layout.RemainingMin.values) {
        offers.clear();
        controls.clear();
        endpoints.clear();
        final flex = layout.Flex(
          direction: axis,
          gapBetween: (a, b) {
            endpoints.add((a, b));
            return 10;
          },
          children: [
            layout.FlexItem(
              remainingMin: mode,
              minMain: 20,
              child: LayoutBuilder(
                builder: (_, constraints) {
                  offers.add(range(constraints));
                  return box('body', 80);
                },
              ),
            ),
            layout.Expanded(maxMain: 30, child: box('expanded', 10)),
            const layout.Spacer(key: ValueKey('space')),
            layout.Flexible(child: box('loose', 10)),
            layout.Shrinkable(
              child: LayoutBuilder(
                builder: (_, constraints) {
                  controls.add(range(constraints));
                  return box('control', 40);
                },
              ),
            ),
          ],
        );
        await tester.pumpWidget(scroll(flex, max: 220));
        // 220 - 30 in gaps - 20 reserved - 40 for the control leaves 130.
        // Expanded caps at 30. Spacer and Flexible get 50 each, but only
        // 10 of the loose share is used, leaving 40–60 for the first child.
        expect(endpoints, [(0, 1), (1, 3), (3, 4)]);
        expect(controls, [(0, 170)]);
        expect(offers, [(40, mode == layout.RemainingMin.fixed ? 40 : 60)]);
        expect(main(tester.getSize(key('expanded'))), 30);
        expect(main(tester.getSize(key('space'))), 50);
        expect(main(tester.getSize(key('loose'))), 10);
        expect(main(tester.getSize(key('body'))), offers.single.$2);
      }
    });

    testWidgets('${axis.name} reuses natural flex sizes in a scroll view until the allocation changes', (tester) async {
      final tight = <(double, double)>[], loose = <(double, double)>[], offers = <(double, double)>[];
      Widget probe(String name, double extent, List<(double, double)> calls) => LayoutBuilder(
        builder: (_, constraints) {
          calls.add(range(constraints));
          return box(name, extent);
        },
      );
      for (final extent in [120.0, 60.0]) {
        tight.clear();
        loose.clear();
        offers.clear();
        await tester.pumpWidget(
          scroll(
            layout.Flex(
              direction: axis,
              children: [
                layout.Expanded(child: probe('tight', extent, tight)),
                layout.FlexItem(remainingMin: layout.RemainingMin.grow, child: probe('body', 50, offers)),
                layout.Flexible(child: probe('loose', extent, loose)),
                const layout.Spacer(key: ValueKey('space')),
                layout.Shrinkable(child: box('control', 20)),
              ],
            ),
          ),
        );
        final growing = extent == 60;
        expect(tight, [(0, double.infinity), if (growing) (80, 80)]);
        expect(loose, [(0, double.infinity), if (growing) (0, 80)]);
        expect(offers, [(growing ? 20 : 0, double.infinity)]);
        expect(main(tester.getSize(key('tight'))), growing ? 80 : 120);
        expect(main(tester.getSize(key('loose'))), extent);
        expect(main(tester.getSize(key('space'))), growing ? 20 : 0);
      }
    });
  }

  testWidgets('a growing wrap line sets the available width for Expanded and Spacer on another line', (tester) async {
    final offers = <BoxConstraints>[];
    for (final first in [true, false]) {
      offers.clear();
      final growing = [
        tile('heading', 170),
        layout.FlexItem(
          remainingMin: layout.RemainingMin.grow,
          minMain: 20,
          child: LayoutBuilder(
            builder: (_, bounds) {
              offers.add(bounds);
              return tile('body', 100);
            },
          ),
        ),
      ];
      final ordinary = [
        tile('title', 120),
        const layout.Spacer(key: ValueKey('space')),
        layout.Expanded(child: tile('expanded', 20)),
      ];
      await tester.pumpWidget(
        frame(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: layout.Row(
              key: const ValueKey('flex'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              wrap: layout.Wrapping.wrap,
              children: first ? [...growing, ...ordinary] : [...ordinary, ...growing],
            ),
          ),
        ),
      );
      expect(offers.single.minWidth, 20);
      expect(offers.single.maxWidth, 110);
      expect(tester.getSize(key('flex')).width, 270);
      expect(tester.getSize(key('space')).width, 65);
      expect(tester.getSize(key('expanded')).width, 85);
    }
  });

  testWidgets('changing only the mode relayouts a retained child and clearing it restores ordinary Flex', (
    tester,
  ) async {
    final offers = <BoxConstraints>[];
    final body = LayoutBuilder(
      builder: (_, bounds) {
        offers.add(bounds);
        return tile('body', 40, 260);
      },
    );
    Widget build(layout.RemainingMin? mode) => frame(
      SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 200),
          child: layout.Column(
            spacing: 10,
            children: [
              tile('title', 40, 40),
              layout.FlexItem(remainingMin: mode, child: body),
            ],
          ),
        ),
      ),
      width: 40,
      height: 320,
    );
    for (final mode in [layout.RemainingMin.fixed, layout.RemainingMin.grow, null]) {
      await tester.pumpWidget(build(mode));
    }
    expect(offers.map((c) => (c.minHeight, c.maxHeight)), [(150, 150), (150, double.infinity), (0, double.infinity)]);
  });

  testWidgets('stretch keeps the remaining range when LayoutBuilder adapts to the final width', (tester) async {
    final offers = <BoxConstraints>[];
    await tester.pumpWidget(
      frame(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 200, maxHeight: 280),
          child: layout.Column(
            key: const ValueKey('flex'),
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              tile('title', 90, 40),
              layout.FlexItem(
                remainingMin: layout.RemainingMin.grow,
                child: LayoutBuilder(
                  builder: (_, bounds) {
                    offers.add(bounds);
                    return tile('body', 30, bounds.hasTightWidth ? 200 : 160);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(offers.map((c) => (c.minHeight, c.maxHeight)), [(150, 230), (150, 230)]);
    expect(tester.getSize(key('body')), const Size(90, 200));
    expect(tester.getSize(key('flex')), const Size(90, 250));
  });

  testWidgets('a sibling filling the cross axis makes the first stretched offer final', (tester) async {
    final offers = <BoxConstraints>[];
    await tester.pumpWidget(
      frame(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 200, maxHeight: 280, maxWidth: 90),
          child: layout.Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              layout.FlexItem(
                remainingMin: layout.RemainingMin.grow,
                child: LayoutBuilder(
                  builder: (_, bounds) {
                    offers.add(bounds);
                    return tile('body', 30, bounds.hasTightWidth ? 200 : 160);
                  },
                ),
              ),
              layout.Shrinkable(child: tile('title', 90, 40)),
            ],
          ),
        ),
      ),
    );
    expect(offers, [const BoxConstraints(minWidth: 90, maxWidth: 90, minHeight: 160, maxHeight: 240)]);
    expect(tester.getSize(key('body')), const Size(90, 200));
  });
}
