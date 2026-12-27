import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

class _Tracked extends StatefulWidget {
  const _Tracked(this.onDispose, {super.key});
  final VoidCallback onDispose;
  @override
  State<_Tracked> createState() => _TrackedState();
}

class _TrackedState extends State<_Tracked> {
  @override
  Widget build(BuildContext context) => const SizedBox(width: 10, height: 10);
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }
}

class _LiveOnly extends LeafRenderObjectWidget {
  const _LiveOnly(this.width);
  final double width;
  @override
  _LiveOnlyBox createRenderObject(BuildContext context) => _LiveOnlyBox(width);
  @override
  void updateRenderObject(BuildContext context, _LiveOnlyBox renderObject) {
    if (renderObject.width == width) return;
    renderObject.width = width;
    renderObject.markNeedsLayout();
  }
}

class _LiveOnlyBox extends RenderBox {
  _LiveOnlyBox(this.width);
  double width;
  @override
  void performLayout() => size = constraints.constrain(Size(width, 18));
  @override
  double computeMinIntrinsicWidth(double height) => 12;
}

void main() {
  for (final fixedHeight in [true, false]) {
    testWidgets(
      'a child-only change releases space and reopens a minimum-clamped sibling with fixedHeight=$fixedHeight',
      (tester) async {
        final compact = ValueNotifier(false);
        addTearDown(compact.dispose);
        var parentBuilds = 0;
        final offers = <(double, double)>[];
        await tester.pumpWidget(
          frame(
            Builder(
              builder: (_) {
                parentBuilds++;
                return layout.Row(
                  children: [
                    layout.FlexItem(basis: const layout.Dimension.px(120), minMain: 60, child: tile('title', 120, 20)),
                    layout.FlexItem(
                      basis: const layout.Dimension.px(120),
                      minMain: 0,
                      shrink: layout.FlexShrink.auto,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: compact,
                        builder: (_, useIcon, _) => LayoutBuilder(
                          builder: (_, constraints) {
                            offers.add((constraints.minWidth, constraints.maxWidth));
                            return tile('button', useIcon && constraints.maxWidth < 90 ? 24 : 120);
                          },
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            width: 100,
            height: fixedHeight ? 20 : null,
          ),
        );
        for (final useIcon in [false, true, false]) {
          compact.value = useIcon;
          await tester.pump();
          expect(offers, contains((0.0, 40.0)), reason: 'button offer with compact=$useIcon');
          expect(tester.getSize(key('title')).width, useIcon ? 76 : 60, reason: 'title with compact=$useIcon');
          expect(tester.getSize(key('button')).width, useIcon ? 24 : 40, reason: 'button with compact=$useIcon');
          offers.clear();
        }
        expect(parentBuilds, 1);
      },
    );
  }
  testWidgets('a live-only child that fills a finite offer keeps its allocation around a compact icon', (tester) async {
    final offers = <double>[];
    await tester.pumpWidget(
      frame(
        layout.Row(
          children: [
            layout.FlexItem(basis: const layout.Dimension.px(120), minMain: 60, child: tile('title', 120)),
            layout.Shrinkable(
              child: LayoutBuilder(
                builder: (_, constraints) {
                  offers.add(constraints.maxWidth);
                  return SizedBox(
                    key: const ValueKey('button'),
                    width: constraints.maxWidth,
                    child: Center(child: tile('icon', 24)),
                  );
                },
              ),
            ),
          ],
        ),
        width: 100,
        height: 20,
      ),
    );
    expect(offers.first, 100);
    expect(offers.last, 40);
    expect(tester.getSize(key('title')).width, 60);
    expect(tester.getSize(key('button')).width, 40);
    expect(tester.getSize(key('icon')).width, 24);
  });
  for (final alignment in [CrossAxisAlignment.start, CrossAxisAlignment.stretch]) {
    for (final text in [false, true]) {
      testWidgets('child-only ${text ? 'text' : 'box'} resize moves its sibling with ${alignment.name} alignment', (
        tester,
      ) async {
        Future<List<double>> offsets(bool native) async {
          final expanded = ValueNotifier(false);
          addTearDown(expanded.dispose);
          final children = [
            ValueListenableBuilder<bool>(
              valueListenable: expanded,
              builder: (_, large, _) => text
                  ? Text(large ? 'AAAAAA' : 'A', style: const TextStyle(fontSize: 12))
                  : SizedBox(width: large ? 100 : 40, height: 18),
            ),
            tile('sibling', 8),
          ];
          var builds = 0;
          await tester.pumpWidget(
            frame(
              Builder(
                builder: (_) {
                  builds++;
                  return native
                      ? Row(crossAxisAlignment: alignment, children: children)
                      : layout.Row(crossAxisAlignment: alignment, children: children);
                },
              ),
              width: 250,
              height: 32,
            ),
          );
          final positions = [tester.getTopLeft(key('sibling')).dx];
          for (final large in [true, false]) {
            expanded.value = large;
            await tester.pump();
            positions.add(tester.getTopLeft(key('sibling')).dx);
          }
          expect(builds, 1);
          return positions;
        }

        final expected = await offsets(true);
        expect(expected[1], greaterThan(expected.first));
        expect(expected.last, expected.first);
        expect(await offsets(false), expected);
      });
    }
  }
  testWidgets('nested rows, live-only boxes and wrapped builders reflow and receive their final allocation', (
    tester,
  ) async {
    for (final kind in ['nested row', 'live only', 'wrapped builder']) {
      final width = ValueNotifier(40.0);
      addTearDown(width.dispose);
      final child = ValueListenableBuilder<double>(
        valueListenable: width,
        builder: (_, w, _) => switch (kind) {
          'nested row' => layout.Row(
            mainAxisSize: MainAxisSize.min,
            children: [SizedBox(width: w)],
          ),
          'live only' => _LiveOnly(w),
          _ => Padding(
            padding: EdgeInsets.zero,
            child: LayoutBuilder(builder: (_, _) => SizedBox(width: w)),
          ),
        },
      );
      await tester.pumpWidget(
        frame(
          layout.Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [child, tile('sibling', 8)]),
          width: 250,
          height: 32,
        ),
      );
      for (final w in [40.0, 100.0, 40.0]) {
        width.value = w;
        await tester.pump();
        expect(tester.getTopLeft(key('sibling')).dx, w, reason: kind);
        final box = tester.renderObject<RenderBox>(find.byWidget(child));
        expect(box.constraints, BoxConstraints.tight(Size(w, 32)), reason: kind);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
  testWidgets('a custom Flex child can supply its automatic minimum without supporting dry layout', (tester) async {
    await tester.pumpWidget(
      frame(
        layout.Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _LiveOnly(100),
            layout.FlexItem(minMain: 48, child: tile('sibling', 48)),
          ],
        ),
        width: 55,
        height: 32,
      ),
    );
    expect(tester.getTopLeft(key('sibling')).dx, 12);
  });
  testWidgets('a declared threshold preserves the label and an opaque action returns space in either order', (t) async {
    for (final declared in [false, true]) {
      for (final reverse in [false, true]) {
        final action = layout.Shrinkable(
          adaptive: declared ? layout.AdaptiveSize(expanded: 100, compact: 24, threshold: 90) : null,
          expandedCross: 10,
          compactCross: 10,
          child: LayoutBuilder(builder: (_, c) => tile('action', c.maxWidth < 90 ? 24 : 100)),
        );
        final label = layout.Shrinkable(child: tile('label', 160));
        Widget row(double width) => frame(
          layout.Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: reverse ? [action, label] : [label, action],
          ),
          width: width,
        );
        for (final width in [150.0, 180.0, 80.0, 150.0]) {
          await t.pumpWidget(row(width));
          final actionWidth = width < 90 || !declared && width < 180 ? 24.0 : 90.0;
          expect(t.getSize(key('label')).width, width - actionWidth);
          expect(t.getSize(key('action')).width, actionWidth);
        }
        if (declared) {
          final box = t.renderObject<layout.RenderLayoutBox>(find.byType(layout.Row));
          expect(box.getDryLayout(const BoxConstraints.tightFor(width: 180)), const Size(180, 10));
          expect(t.getSize(key('action')).width, 90);
        }
      }
    }
  });
  testWidgets('two opaque actions release room around ordinary trailing content', (t) async {
    Widget action(String name) =>
        layout.Shrinkable(child: LayoutBuilder(builder: (_, c) => tile(name, c.maxWidth < 90 ? 24 : 100)));
    await t.pumpWidget(
      frame(
        layout.Row(
          children: [
            action('a'),
            layout.Shrinkable(child: tile('label', 160)),
            action('b'),
            layout.FlexItem(shrink: 0, child: tile('tail', 10)),
          ],
        ),
        width: 150,
      ),
    );
    expect(t.getSize(key('label')).width, 92);
    expect(t.getTopLeft(key('tail')).dx, 140);
  });
  testWidgets('adding and removing first shrinkable, resize and reorder retain focus and keyed elements', (t) async {
    final focus = FocusNode(), tracked = GlobalKey(), kept = GlobalKey();
    var disposals = 0;
    addTearDown(focus.dispose);
    Widget row(bool shrink, bool reorder, double width) {
      final a = _Tracked(() => disposals++, key: tracked),
          b = Focus(key: kept, focusNode: focus, child: const Text('name'));
      return frame(
        layout.Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (shrink) layout.Shrinkable(child: tile('first', 40)),
            ...(reorder ? [b, a] : [a, b]),
          ],
        ),
        width: width,
      );
    }

    await t.pumpWidget(row(false, false, 160));
    final element = kept.currentContext, state = tracked.currentState;
    focus.requestFocus();
    await t.pump();
    await t.pumpWidget(row(true, true, 80));
    await t.pumpWidget(row(false, true, 160));
    expect(kept.currentContext, same(element));
    expect(tracked.currentState, same(state));
    expect(focus.hasFocus, isTrue);
    expect(disposals, 0);
    await t.pumpWidget(const SizedBox.shrink());
    expect(disposals, 1);
  });
  testWidgets('RTL semantics use reading order and clipping follows committed overflow', (t) async {
    final handle = t.ensureSemantics();
    try {
      final owner = GlobalKey();
      Widget item(String name) => Semantics(container: true, label: name, child: const SizedBox(width: 30, height: 10));
      await t.pumpWidget(
        frame(
          Semantics(
            key: owner,
            container: true,
            explicitChildNodes: true,
            child: layout.Row(
              clipBehavior: Clip.hardEdge,
              children: [
                layout.FlexItem(shrink: 0, child: item('first')),
                layout.FlexItem(shrink: 0, child: item('second')),
              ],
            ),
          ),
          direction: TextDirection.rtl,
          width: 50,
          height: 10,
        ),
      );
      final box = t.renderObject<layout.RenderLayoutBox>(find.byType(layout.Row));
      expect(box.overflowBounds.left, -10);
      expect(box.describeApproximatePaintClip(box.firstChild!), const Rect.fromLTWH(0, 0, 50, 10));
      final semantics = t.getSemantics(find.byKey(owner));
      final labels = semantics
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .map((n) => n.getSemanticsData().label);
      expect(labels, ['first', 'second']);
    } finally {
      handle.dispose();
    }
  });
}
