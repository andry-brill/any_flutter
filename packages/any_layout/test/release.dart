import 'dart:async';

import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/widgets.dart';

/// Negative gaps assert in debug. Check the documented release fallback as
/// well as the one-pixel boundary between an exact fit and a second RTL run.
Future<void> checkLibrary() async {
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
