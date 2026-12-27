import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  for (final axis in Axis.values) {
    testWidgets('a shrink-wrapped ${axis.name} Flex centers the size its loose child actually takes', (t) async {
      final row = axis == Axis.horizontal;
      final flex = layout.Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          tile('icon', 16, 16),
          layout.Flexible(
            child: LayoutBuilder(
              builder: (_, bounds) {
                final compact = (row ? bounds.maxWidth : bounds.maxHeight) < 100;
                return tile('label', compact ? 40 : 100, compact ? 40 : 100);
              },
            ),
          ),
        ],
      );
      await t.pumpWidget(frame(Center(child: flex), width: 80, height: 80));
      final group = t.getRect(find.byWidget(flex));
      expect(row ? group.width : group.height, 60);
      expect(row ? group.left : group.top, 10);
      expect(t.getSize(key('label')), const Size.square(40));
    });

    testWidgets('Flexible uses its natural size in a shrink-wrapped or unbounded ${axis.name} Flex', (t) async {
      final horizontal = axis == Axis.horizontal;
      for (final unbounded in [false, true]) {
        final flex = layout.Flex(
          direction: axis,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile('icon', 16, 16),
            layout.Flexible(child: tile('label', 60, 60)),
          ],
        );
        await t.pumpWidget(frame(unbounded ? UnconstrainedBox(child: flex) : flex));
        expect(t.getSize(key('label')), const Size.square(60));
        expect(t.getSize(find.byWidget(flex)), horizontal ? const Size(76, 60) : const Size(60, 76));
      }
    });
  }

  testWidgets('Flex asserts on negative spacing and runSpacing', (t) async {
    for (final flex in [const layout.Row(spacing: -10), const layout.Column(runSpacing: -10)]) {
      await t.pumpWidget(frame(flex));
      expect(t.takeException(), isA<AssertionError>());
    }
  });

  testWidgets('gapBetween asserts on a negative result for a content pair', (t) async {
    final row = layout.Row(gapBetween: (_, _) => -10, children: [tile('a', 10), const layout.Spacer(), tile('b', 10)]);
    await t.pumpWidget(frame(Offstage(child: row), width: 40, height: 10));
    expect(
      t.takeException(),
      isA<AssertionError>().having((error) => error.toString(), 'gap assertion', contains('gapBefore')),
    );
  });

  testWidgets('gapBetween can override positive spacing with zero for one pair', (t) async {
    final row = layout.Row(
      spacing: 7,
      gapBetween: (previous, next) => previous == 0 ? 0 : 4,
      children: [tile('a', 10), tile('b', 10), tile('c', 10)],
    );
    await t.pumpWidget(frame(row, width: 40));
    expect(t.getTopLeft(key('b')).dx, 10);
    expect(t.getTopLeft(key('c')).dx, 24);
  });

  testWidgets('CSS bases 100/50 shrink proportionally, auto peers share 50/50 on either axis', (t) async {
    for (final row in [true, false]) {
      for (final useAuto in [false, true]) {
        final axis = row ? Axis.horizontal : Axis.vertical;
        final children = [
          for (final (name, extent) in [('a', 100.0), ('b', 50.0)])
            layout.FlexItem(
              basis: layout.Dimension.px(extent),
              shrink: useAuto ? layout.FlexShrink.auto : 1,
              minMain: 0,
              child: tile(name, extent, extent),
            ),
        ];
        await t.pumpWidget(
          frame(
            layout.Flex(direction: axis, children: children),
            width: row ? 100 : 20,
            height: row ? 20 : 100,
          ),
        );
        double size(String n) => row ? t.getSize(key(n)).width : t.getSize(key(n)).height;
        expect(size('a'), closeTo(useAuto ? 50 : 200 / 3, 1e-8));
        expect(size('b'), closeTo(useAuto ? 50 : 100 / 3, 1e-8));
      }
    }
  });
  testWidgets('endpoint gaps, consecutive spacers, tight surplus', (t) async {
    final pairs = <(int, int)>{};
    await t.pumpWidget(
      frame(
        layout.Row(
          gapBetween: (a, b) {
            pairs.add((a, b));
            return 5;
          },
          children: [tile('a', 10), tile('b', 10), const layout.Spacer(), const layout.Spacer(), tile('c', 10)],
        ),
        width: 100,
      ),
    );
    expect(pairs, {(0, 1), (1, 4)});
    expect(t.getTopLeft(key('b')).dx, 15);
    expect(t.getTopLeft(key('c')).dx, 90);
    await t.pumpWidget(
      frame(
        layout.Row(
          children: [
            layout.Shrinkable(fit: FlexFit.tight, child: tile('a', 10)),
            layout.Shrinkable(flex: 2, fit: FlexFit.tight, child: tile('b', 10)),
          ],
        ),
        width: 80,
      ),
    );
    expect(t.getSize(key('a')).width, 30);
    expect(t.getSize(key('b')).width, 50);
    await t.pumpWidget(
      frame(
        UnconstrainedBox(
          constrainedAxis: Axis.horizontal,
          child: layout.Column(
            children: [
              layout.Shrinkable(child: tile('a', 10, 30)),
              const layout.Spacer(),
              tile('b', 10, 20),
            ],
          ),
        ),
        width: 100,
      ),
    );
    expect(t.getSize(find.byType(layout.Column)).height, 50);
  });
  for (final axis in Axis.values) {
    final row = axis == Axis.horizontal;
    final name = row ? 'Row' : 'Column';
    Widget parent(List<Widget> children, {CrossAxisAlignment alignment = CrossAxisAlignment.stretch}) => row
        ? layout.Row(crossAxisAlignment: alignment, children: children)
        : layout.Column(crossAxisAlignment: alignment, children: children);

    Future<void> expectRange(WidgetTester t, Widget Function(Widget) wrap, Size minimum, Size maximum) async {
      final small = wrap(tile('small', 1, 2)), large = wrap(tile('large', 150, 150));
      await t.pumpWidget(frame(parent([small, large], alignment: CrossAxisAlignment.start), width: 240, height: 240));
      expect(t.getSize(key('small')), minimum, reason: '${small.runtimeType} minimum');
      expect(t.getSize(key('large')), maximum, reason: '${large.runtimeType} maximum');
    }

    testWidgets('$name keeps physical width and height bounds on both flex widgets', (t) async {
      for (final wrap in <Widget Function(Widget)>[
        (child) => layout.FlexItem(minWidth: 24, maxWidth: 70, minHeight: 18, maxHeight: 42, child: child),
        (child) => layout.Shrinkable(minWidth: 24, maxWidth: 70, minHeight: 18, maxHeight: 42, child: child),
      ]) {
        await expectRange(t, wrap, const Size(24, 18), const Size(70, 42));
      }
    });

    testWidgets('$name intersects main and cross bounds with physical bounds', (t) async {
      for (final wrap in <Widget Function(Widget)>[
        (child) => layout.FlexItem(
          minMain: 32,
          maxMain: 70,
          minCross: 24,
          maxCross: 36,
          minWidth: 28,
          maxWidth: 50,
          minHeight: 20,
          maxHeight: 90,
          child: child,
        ),
        (child) => layout.Shrinkable(
          minMain: 32,
          maxMain: 70,
          minCross: 24,
          maxCross: 36,
          minWidth: 28,
          maxWidth: 50,
          minHeight: 20,
          maxHeight: 90,
          child: child,
        ),
      ]) {
        await expectRange(
          t,
          wrap,
          row ? const Size(32, 24) : const Size(28, 32),
          row ? const Size(50, 36) : const Size(36, 70),
        );
      }
    });

    testWidgets('$name stretch clamps the cross offer for each bounded child', (t) async {
      final children = [
        layout.FlexItem(minCross: 24, maxCross: 32, child: tile('logical', 10)),
        layout.Shrinkable(
          minWidth: row ? null : 24,
          maxWidth: row ? null : 32,
          minHeight: row ? 24 : null,
          maxHeight: row ? 32 : null,
          child: tile('physical', 10),
        ),
        tile('peer', 10),
      ];
      for (final (available, expected) in [(16.0, 24.0), (28.0, 28.0), (48.0, 32.0)]) {
        await t.pumpWidget(frame(parent(children), width: row ? 120 : available, height: row ? available : 120));
        for (final id in ['logical', 'physical', 'peer']) {
          final box = t.renderObject<RenderBox>(key(id));
          final extent = id == 'peer' ? available : expected;
          expect(row ? box.size.height : box.size.width, extent, reason: id);
          expect(row ? box.constraints.hasTightHeight : box.constraints.hasTightWidth, isTrue, reason: id);
        }
      }
    });

    testWidgets('$name updates bounds on a mounted child and honors a conflicting minimum', (t) async {
      final bounds = ValueNotifier<(double?, double?)>((null, 32));
      addTearDown(bounds.dispose);
      final item = ValueListenableBuilder<(double?, double?)>(
        valueListenable: bounds,
        child: tile('changing', 10),
        builder: (_, value, child) => layout.Shrinkable(
          minHeight: row ? value.$1 : null,
          minWidth: row ? null : value.$1,
          maxCross: value.$2,
          child: child!,
        ),
      );
      await t.pumpWidget(frame(parent([item]), width: row ? 120 : 48, height: row ? 48 : 120));
      for (final (min, max, extent) in <(double?, double?, double)>[
        (null, 32, 32),
        (null, 20, 20),
        (28, 20, 28),
        (null, 20, 20),
        (null, null, 48),
      ]) {
        bounds.value = (min, max);
        await t.pump();
        final size = t.getSize(key('changing'));
        expect(row ? size.height : size.width, extent);
      }
    });

    testWidgets('$name gives unused space to Expanded when a growing child hits its maximum', (t) async {
      for (final bounded in [
        layout.Expanded(
          maxMain: 50,
          maxWidth: row ? 30 : null,
          maxHeight: row ? null : 30,
          maxCross: 16,
          child: tile('bounded', 10),
        ),
        layout.Flexible(fit: FlexFit.tight, maxMain: 30, maxCross: 16, child: tile('bounded', 10)),
        layout.FlexItem(
          basis: const layout.Dimension.px(0),
          grow: 1,
          minMain: 0,
          maxWidth: row ? 30 : null,
          maxHeight: row ? null : 30,
          maxCross: 16,
          child: tile('bounded', 10),
        ),
        layout.Shrinkable(fit: FlexFit.tight, maxMain: 30, maxCross: 16, child: tile('bounded', 10)),
      ]) {
        await t.pumpWidget(
          frame(
            parent([bounded, layout.Expanded(child: tile('fill', 10))]),
            width: row ? 100 : 48,
            height: row ? 48 : 100,
          ),
        );
        expect(t.getSize(key('bounded')), row ? const Size(30, 16) : const Size(16, 30));
        expect(t.getSize(key('fill')), row ? const Size(70, 48) : const Size(48, 70));
        final offset = t.getTopLeft(key('fill'));
        expect(row ? offset.dx : offset.dy, 30);
      }
    });

    testWidgets('$name allocates weighted shares to Flexible, Expanded and Spacer', (t) async {
      const int shares = 2;
      await t.pumpWidget(
        frame(
          parent([
            layout.Flexible(minMain: 14, child: tile('loose', 10)),
            layout.Expanded(flex: shares, child: tile('expanded', 10)),
            layout.Flexible(flex: .5, fit: FlexFit.tight, child: tile('tight', 10)),
            const layout.Spacer(flex: .5, key: ValueKey('spacer')),
          ]),
          width: row ? 160 : 20,
          height: row ? 20 : 160,
        ),
      );
      for (final (id, extent) in [('loose', 14.0), ('expanded', 80.0), ('tight', 20.0), ('spacer', 20.0)]) {
        final size = t.getSize(key(id));
        expect(row ? size.width : size.height, extent, reason: id);
      }
      final offset = t.getTopLeft(key('expanded'));
      expect(row ? offset.dx : offset.dy, 14);
    });

    testWidgets('$name keeps zero-flex children at their natural size within bounds', (t) async {
      final children = [
        layout.Flexible(flex: 0, child: tile('natural', 35, 35)),
        layout.Expanded(flex: 0, maxMain: 20, child: tile('bounded', 35, 35)),
        layout.Expanded(child: tile('fill', 10)),
      ];
      await t.pumpWidget(frame(parent(children), width: row ? 100 : 24, height: row ? 24 : 100));
      for (final (id, extent) in [('natural', 35.0), ('bounded', 20.0), ('fill', 45.0)]) {
        final size = t.getSize(key(id));
        expect(row ? size.width : size.height, extent, reason: id);
      }
    });
  }
  testWidgets('Flutter flex children require migration to their package counterparts', (t) async {
    for (final child in [const Expanded(child: SizedBox()), const Flexible(child: SizedBox()), const Spacer()]) {
      await t.pumpWidget(frame(layout.Row(children: [child]), width: 100, height: 20));
      expect(
        t.takeException(),
        isA<FlutterError>().having((e) => e.toString(), 'incompatible parent data', contains('FlexParentData')),
      );
    }
  });

  testWidgets('auto children and Expanded share a row, CSS wrap/reversal positions rows', (t) async {
    await t.pumpWidget(
      frame(
        layout.Row(
          children: [
            layout.Shrinkable(child: tile('button', 24)),
            layout.Expanded(child: tile('fill', 10)),
          ],
        ),
        width: 120,
        height: 20,
      ),
    );
    expect(t.getSize(key('fill')).width, 96);
    await t.pumpWidget(
      frame(
        layout.Row(
          wrap: layout.Wrapping.reverse,
          reverse: true,
          spacing: 4,
          runSpacing: 2,
          children: [tile('a', 40), tile('b', 40), tile('c', 40)],
        ),
        width: 88,
        height: 40,
      ),
    );
    expect(t.getTopLeft(key('a')).dx, 48);
    expect(t.getTopLeft(key('c')).dy, 0);
  });
}
