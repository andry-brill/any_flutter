import 'package:any_layout/any_layout.dart' as layout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Widget _item(String id) => layout.ReorderableItem(
  key: ValueKey(id),
  child: layout.ReorderableDragStartListener(child: tile('handle-$id', 20, 20)),
);

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('a spanning grid slot reflows around fixed controls in $direction', (tester) async {
      final order = ['a', 'b', 'c'];
      final calls = <layout.ReorderMove>[];
      Widget build(double width) => MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) => frame(
            layout.ReorderableGrid(
              columns: const [layout.Track.fr(1), layout.Track.fr(1), layout.Track.maxContent()],
              columnGap: 4,
              rowGap: 6,
              padding: const EdgeInsetsDirectional.only(start: 8, end: 2),
              onMove: (move) => setState(() {
                calls.add(move);
                move.applyTo(order);
              }),
              proxyBuilder: (_, child, index) => tile('proxy', 30, 20),
              children: [
                _item(order[0]),
                layout.GridPlacement(rowStart: 1, columnStart: 3, child: tile('edit', 32, 36)),
                _item(order[1]),
                layout.GridPlacement(rowStart: 2, columnStart: 1, columnSpan: 2, child: _item(order[2])),
                layout.GridPlacement(rowStart: 2, columnStart: 3, child: tile('remove', 32, 28)),
              ],
            ),
            width: width,
            direction: direction,
          ),
        ),
      );
      await tester.pumpWidget(build(150));
      final action = tester.getRect(key('edit'));
      final tail = tester.element(key('c'));
      expect(tester.getSize(key('a')), const Size(50, 36));
      expect(tester.getSize(key('c')), const Size(104, 28));
      expect(tester.getTopLeft(key('remove')).dy, 42);
      final drag = await tester.startGesture(tester.getCenter(key('c')));
      await tester.pump();
      await drag.moveTo(action.center);
      await tester.pump();
      expect(tester.getSize(key('c')).width, 104);
      await tester.pumpWidget(build(190));
      expect(tester.getSize(key('proxy')).width, 104);
      final leading = tester.getCenter(key('a')) + Offset(direction == TextDirection.rtl ? 6 : -6, 0);
      await drag.moveTo(leading);
      await tester.pump();
      expect(tester.getSize(key('proxy')).width, 104);
      expect(tester.getSize(key('c')), const Size(70, 36));
      expect(tester.getSize(key('b')), const Size(144, 28));
      expect(tester.getSize(key('edit')), action.size);
      await drag.up();
      await tester.pumpAndSettle();
      expect(order, ['c', 'a', 'b']);
      expect(calls, [const layout.ReorderMove(oldIndex: 2, finalIndex: 0)]);
      expect(tester.element(key('c')), same(tail));
    });
  }

  testWidgets('the full cell is a target even when a centered child is small', (tester) async {
    final calls = <layout.ReorderMove>[];
    await tester.pumpWidget(
      MaterialApp(
        home: frame(
          layout.ReorderableGrid(
            columns: const [layout.Track.fr(1), layout.Track.fr(1)],
            rows: const [layout.Track.px(80)],
            justifyItems: layout.AlignmentMode.center,
            alignItems: layout.AlignmentMode.center,
            onMove: calls.add,
            children: [_item('a'), _item('b')],
          ),
          width: 200,
        ),
      ),
    );
    final drag = await tester.startGesture(tester.getCenter(key('a')));
    await drag.moveTo(const Offset(190, 75));
    await drag.up();
    await tester.pumpAndSettle();
    expect(calls, [const layout.ReorderMove(oldIndex: 0, finalIndex: 1)]);
  });

  testWidgets('crossing a fixed multi-row cell never inserts there', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: frame(
          layout.ReorderableGrid(
            columns: const [layout.Track.fr(1), layout.Track.px(20)],
            onMove: (_) => fail('fixed control'),
            children: [
              _item('a'),
              _item('b'),
              layout.GridPlacement(rowStart: 1, columnStart: 2, rowSpan: 2, child: tile('remove', 20, 30)),
            ],
          ),
          width: 140,
        ),
      ),
    );
    final drag = await tester.startGesture(tester.getCenter(key('a')));
    await drag.moveTo(const Offset(130, 36));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(key('a')), Offset.zero);
  });

  for (final flow in layout.GridFlow.values.where((value) => value != layout.GridFlow.row)) {
    testWidgets('rejects ambiguous $flow', (tester) async {
      await tester.pumpWidget(frame(layout.ReorderableGrid(flow: flow, onMove: (_) {}, children: [_item('a')])));
      expect(tester.takeException().toString(), contains('GridFlow.row'));
    });
  }

  testWidgets('reports non-source-ordered movable placements before pickup', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: frame(
          layout.ReorderableGrid(
            columns: const [layout.Track.fr(1), layout.Track.fr(1)],
            onMove: (_) => fail('invalid'),
            children: [
              layout.GridPlacement(columnStart: 2, rowStart: 1, child: _item('a')),
              layout.GridPlacement(columnStart: 1, rowStart: 1, child: _item('b')),
            ],
          ),
          width: 140,
        ),
      ),
    );
    await tester.tap(key('a'));
    expect(tester.takeException().toString(), contains('source order'));
  });

  testWidgets('reports a movable cell overlapping a span from the previous row', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: frame(
          layout.ReorderableGrid(
            columns: const [layout.Track.fr(1), layout.Track.fr(1)],
            rows: const [layout.Track.px(24), layout.Track.px(24)],
            onMove: (_) => fail('overlap'),
            children: [
              layout.GridPlacement(columnStart: 1, rowStart: 1, rowSpan: 2, child: _item('a')),
              layout.GridPlacement(columnStart: 2, rowStart: 1, child: _item('b')),
              layout.GridPlacement(columnStart: 1, rowStart: 2, child: _item('c')),
            ],
          ),
          width: 140,
        ),
      ),
    );
    await tester.tap(key('b'));
    expect(tester.takeException().toString(), contains('cannot overlap'));
  });

  testWidgets('a placement inside the movable item explains how to keep it on the slot', (tester) async {
    await tester.pumpWidget(
      frame(
        layout.ReorderableGrid(
          onMove: (_) {},
          children: [
            layout.ReorderableItem(
              key: const ValueKey('a'),
              child: layout.GridPlacement(columnSpan: 2, child: tile('box', 10)),
            ),
          ],
        ),
      ),
    );
    expect(tester.takeException().toString(), contains('GridPlacement around a ReorderableItem'));
  });
}
