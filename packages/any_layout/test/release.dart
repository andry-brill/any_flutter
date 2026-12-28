import 'dart:async';

import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';

/// Exercise live sizing, spacing and wrapping with assertions disabled.
Future<void> checkLibrary() async {
  await _checkButtons(widthFactor: 1);
  await _checkButtons(widthFactor: null);
  await _checkGapsAndWrapping();
  await _checkRemainingMin();
}

Future<void> _checkRemainingMin() async {
  for (final mode in layout.RemainingMin.values) {
    final fixed = mode == layout.RemainingMin.fixed;
    final offers = <BoxConstraints>[];
    final column = GlobalKey();
    await _show(
      SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 200),
          child: layout.Column(
            key: column,
            spacing: 10,
            children: [
              const SizedBox(height: 40),
              layout.FlexItem(
                remainingMin: mode,
                child: LayoutBuilder(
                  builder: (_, bounds) {
                    offers.add(bounds);
                    return const SizedBox(height: 260);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      100,
    );
    final box = column.currentContext!.findRenderObject() as RenderBox;
    if (offers.single.minHeight != 150 ||
        offers.single.maxHeight != (fixed ? 150 : double.infinity) ||
        box.size.height != (fixed ? 200 : 310)) {
      throw StateError('Unexpected $mode offer or column size: $offers, ${box.size}');
    }
  }
}

Future<void> _checkButtons({required double? widthFactor}) async {
  final natural = GlobalKey(), responsive = GlobalKey();
  for (final width in [200.0, 100.0, 200.0]) {
    await _show(
      layout.Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          layout.Shrinkable(
            child: SizedBox(
              key: natural,
              height: 24,
              child: Center(widthFactor: widthFactor, child: const SizedBox(width: 80)),
            ),
          ),
          const layout.Spacer(),
          layout.Shrinkable(
            child: Padding(
              key: responsive,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: LayoutBuilder(
                builder: (_, bounds) {
                  if (!bounds.hasBoundedWidth) throw StateError('Unbounded responsive action');
                  return SizedBox(width: bounds.maxWidth < 52 ? 16 : 52, height: 24);
                },
              ),
            ),
          ),
        ],
      ),
      width,
    );
    final first = natural.currentContext!.findRenderObject() as RenderBox;
    final second = responsive.currentContext!.findRenderObject() as RenderBox;
    final expected = width == 100
        ? (76.0, 24.0)
        : widthFactor == null
        ? (140.0, 60.0)
        : (80.0, 60.0);
    if ((first.size.width, second.size.width) != expected) {
      throw StateError(
        'Unexpected button sizes at $width with widthFactor $widthFactor: ${first.size}, ${second.size}',
      );
    }
  }
}

// Negative gaps assert in debug. Check the documented release fallback as
// well as the one-pixel boundary between an exact fit and a second RTL run.
Future<void> _checkGapsAndWrapping() async {
  final wrap = GlobalKey(), row = GlobalKey(), second = GlobalKey();
  await _show(
    layout.Row(
      key: row,
      spacing: -7,
      gapBetween: (_, _) => -3,
      children: [
        const SizedBox.square(dimension: 20),
        SizedBox.square(key: second, dimension: 20),
        const SizedBox.square(dimension: 20),
      ],
    ),
    60,
  );
  final box = row.currentContext!.findRenderObject() as RenderBox;
  final child = second.currentContext!.findRenderObject() as RenderBox;
  if (child.localToGlobal(Offset.zero, ancestor: box).dx != 20 || child.size.width != 20) {
    throw StateError('Negative pair spacing must resolve to zero.');
  }
  for (final width in [107.0, 106.0]) {
    await _show(
      layout.Wrap(
        key: wrap,
        spacing: 7,
        runSpacing: 13,
        children: const [SizedBox(width: 50, height: 20), SizedBox(width: 50, height: 20)],
      ),
      width,
    );
    final render = wrap.currentContext!.findRenderObject() as layout.RenderLayoutBox;
    final runs = render.resolvedRuns;
    final expected = width == 107 ? 1 : 2;
    if (runs.length != expected ||
        runs.first.children.first.bounds.x != width - 50 ||
        render.size != Size(width, expected == 1 ? 20 : 53) ||
        render.getDryLayout(const BoxConstraints.tightFor(width: 106)) != const Size(106, 53) ||
        !identical(render.resolvedRuns, runs)) {
      throw StateError('Unexpected live or dry wrap layout at width $width.');
    }
  }
  await _show(
    SizedBox(
      height: 80,
      child: layout.Wrap(
        key: wrap,
        alignment: WrapAlignment.center,
        overflowAlignment: WrapAlignment.end,
        runAlignment: WrapAlignment.spaceBetween,
        spacing: 8,
        children: const [SizedBox(width: 64, height: 20), SizedBox(width: 48, height: 20)],
      ),
    ),
    100,
  );
  final aligned = (wrap.currentContext!.findRenderObject() as layout.RenderLayoutBox).resolvedRuns;
  if (aligned.length != 2 || aligned.first.bounds.x != 0 || aligned.last.bounds.x != 0 || aligned.last.bounds.y != 60) {
    throw StateError('Expected two trailing RTL runs at opposite vertical edges.');
  }
  // The overflow label is remeasured after the first frame. Inspect the
  // committed layout once the final number of hidden items has been reported.
  final visible = Completer<({int visibleCount, bool collapsible})>();
  var hidden = 0;
  await _show(
    layout.Wrap(
      key: wrap,
      spacing: 4,
      runSpacing: 4,
      maxRuns: 2,
      onVisibleLayoutChanged: visible.complete,
      overflowBuilder: (_, count) {
        hidden = count;
        return const SizedBox(width: 50, height: 20);
      },
      children: List.filled(5, const SizedBox(width: 50, height: 20)),
    ),
    120,
  );
  final report = await visible.future.timeout(const Duration(seconds: 10));
  final collapsed = wrap.currentContext!.findRenderObject() as layout.RenderLayoutBox;
  if (report != (visibleCount: 3, collapsible: true) ||
      hidden != 2 ||
      collapsed.size != const Size(120, 44) ||
      !collapsed.resolvedRuns.last.children.last.isOverflow) {
    throw StateError('Expected three visible tiles and an overflow action for two more');
  }
}

Future<void> _show(Widget child, double width) async {
  runApp(
    Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
  await WidgetsBinding.instance.endOfFrame;
}
