import 'package:any_layout/any_layout.dart' as layout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

Widget _item(String id, {bool enabled = true, Widget? child}) => layout.ReorderableItem(
  key: ValueKey(id),
  child: layout.ReorderableDragStartListener(enabled: enabled, child: child ?? tile('handle-$id', 40, 20)),
);

void main() {
  testWidgets('pickup keeps the source position in an offset overlay and a fast release uses the latest target', (
    tester,
  ) async {
    final moves = <(int, int)>[];
    await tester.pumpWidget(
      Padding(
        padding: const EdgeInsets.only(left: 70, top: 40),
        child: MaterialApp(
          home: frame(
            layout.ReorderableWrap(
              onReorder: (a, b) => moves.add((a, b)),
              proxyBuilder: (_, child, index) => tile('proxy', 40, 20),
              children: [_item('a'), _item('b'), _item('c')],
            ),
          ),
        ),
      ),
    );
    final source = tester.getRect(key('a'));
    final drag = await tester.startGesture(source.center);
    await tester.pump();
    expect(tester.getRect(key('proxy')), source);
    await drag.moveTo(tester.getCenter(key('b')) + const Offset(5, 0), timeStamp: const Duration(milliseconds: 10));
    await tester.pump();
    await drag.moveTo(tester.getCenter(key('c')) + const Offset(5, 0), timeStamp: const Duration(milliseconds: 20));
    await drag.up();
    await tester.pumpAndSettle();
    expect(moves, [(0, 3)]);
  });

  testWidgets('cancellation can safely update state in the parent holding the list', (tester) async {
    late StateSetter refresh;
    var enabled = true;
    int? end;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) {
            refresh = setState;
            return frame(
              layout.ReorderableWrap(
                dragEnabled: enabled,
                onReorder: (_, _) => fail('disabled'),
                onReorderEnd: (index) => setState(() => end = index),
                children: [_item('a'), _item('b')],
              ),
            );
          },
        ),
      ),
    );
    final drag = await tester.startGesture(tester.getCenter(key('a')));
    await tester.pump();
    refresh(() => enabled = false);
    await tester.pumpAndSettle();
    await drag.up();
    expect(end, 0);
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets('aligned natural and fixed runs use the displayed drag and drop bounds in $direction', (tester) async {
      for (final fixed in [false, true]) {
        final moves = <(int, int)>[];
        final children = [_item('a'), _item('b'), _item('c')];
        void reorder(int from, int to) => moves.add((from, to));
        Widget proxy(BuildContext context, Widget child, int index) => tile('proxy', 40, 20);
        final wrap = fixed
            ? layout.ReorderableWrap.columns(
                columns: 2,
                alignment: WrapAlignment.end,
                runAlignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 8,
                onReorder: reorder,
                proxyBuilder: proxy,
                children: children,
              )
            : layout.ReorderableWrap(
                alignment: WrapAlignment.end,
                runAlignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 8,
                onReorder: reorder,
                proxyBuilder: proxy,
                children: children,
              );
        await tester.pumpWidget(MaterialApp(home: frame(wrap, width: 100, height: 100, direction: direction)));
        final source = tester.getRect(key('a')), tail = tester.getRect(key('c'));
        final rtl = direction == TextDirection.rtl;
        expect(source.top, 52);
        expect(tail.top, 80);
        expect(rtl ? tail.left : tail.right, rtl ? 0 : 100);
        final drag = await tester.startGesture(source.center);
        await tester.pump();
        expect(tester.getRect(key('proxy')), source);
        // Drop just before the midpoint of the aligned last child.
        await drag.moveTo(tail.center + Offset(rtl ? 4 : -4, 0));
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();
        expect(moves, [(0, 2)]);
      }
    });

    testWidgets('overflowAlignment moves reorderable drag handles with their runs in $direction', (tester) async {
      for (final fixed in [false, true]) {
        final moves = <(int, int)>[];
        final items = [_item('a'), _item('b'), _item('c')];
        void reorder(int from, int to) => moves.add((from, to));
        final wrap = fixed
            ? layout.ReorderableWrap.columns(
                columns: 2,
                spacing: 10,
                overflowAlignment: WrapAlignment.end,
                onReorder: reorder,
                children: items,
              )
            : layout.ReorderableWrap(
                spacing: 10,
                overflowAlignment: WrapAlignment.end,
                onReorder: reorder,
                children: items,
              );
        await tester.pumpWidget(MaterialApp(home: frame(wrap, width: 100, direction: direction)));
        final tail = tester.getRect(key('c'));
        final rtl = direction == TextDirection.rtl;
        expect(tail.top, 20);
        expect(rtl ? tail.left : tail.right, rtl ? 0 : 100);
        final target = tester.getCenter(key('a'));
        final drag = await tester.startGesture(tail.center);
        await tester.pump();
        await drag.moveTo(target + Offset(rtl ? 4 : -4, 0));
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();
        expect(moves, [(2, 0)]);
      }
    });

    testWidgets('natural runs move across a fixed slot in $direction and preserve focus', (tester) async {
      final ids = ['a', 'b', 'c'];
      final events = <String>[];
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (_, setState) {
              Widget item(String id) => _item(
                id,
                child: id == 'a' ? Focus(focusNode: focus, child: tile('handle-a', 40, 20)) : null,
              );
              return frame(
                layout.ReorderableWrap(
                  spacing: 5,
                  runSpacing: 8,
                  onReorderStart: (i) => events.add('start $i'),
                  onReorderEnd: (i) => events.add('end $i'),
                  onReorder: (from, to) => setState(() {
                    events.add('$from $to');
                    ids.insert(to > from ? to - 1 : to, ids.removeAt(from));
                  }),
                  proxyBuilder: (_, child, index) => tile('proxy', 40, 20),
                  children: [item(ids.first), tile('fixed', 40, 20), item(ids[1]), item(ids.last)],
                ),
                width: 85,
                direction: direction,
              );
            },
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      final element = tester.element(key('a'));
      final fixed = tester.getRect(key('fixed'));
      final destination = tester.getCenter(key('c')) + Offset(direction == TextDirection.rtl ? -5 : 5, 0);
      final drag = await tester.startGesture(tester.getCenter(key('a')));
      await tester.pump();
      expect(key('proxy'), findsOneWidget);
      await drag.moveTo(destination);
      await tester.pump();
      expect(tester.getRect(key('fixed')), fixed);
      expect(tester.getTopLeft(key('a')).dy, 28);
      await drag.up();
      await tester.pumpAndSettle();
      expect(ids, ['b', 'c', 'a']);
      expect(events, ['start 0', '0 3', 'end 2']);
      expect(tester.element(key('a')), same(element));
      expect(focus.hasFocus, isTrue);
      expect(key('proxy'), findsNothing);
    });
  }

  testWidgets('columns keep a wide tail span at the destination while the weight travels with its owner', (
    tester,
  ) async {
    final calls = <(int, int)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: frame(
          layout.ReorderableWrap.columns(
            columns: 3,
            padding: const EdgeInsets.fromLTRB(2, 3, 4, 5),
            onReorder: (a, b) => calls.add((a, b)),
            proxyBuilder: (_, child, index) => tile('proxy', 10, 20),
            children: [
              layout.Expanded(flex: 2, child: _item('a')),
              _item('b'),
              _item('c'),
              layout.WrapItem(span: 3, child: _item('d')),
            ],
          ),
          width: 126,
        ),
      ),
    );
    expect(tester.getSize(key('a')).width, 60);
    expect(tester.getSize(key('d')).width, 120);
    final drag = await tester.startGesture(tester.getCenter(key('d')));
    await tester.pump();
    final proxy = find.ancestor(of: key('proxy'), matching: find.byType(Padding)).first;
    expect(tester.getRect(proxy), const Rect.fromLTWH(0, 23, 126, 25));
    await drag.moveTo(const Offset(10, 10));
    await tester.pump();
    expect(tester.getSize(key('proxy')).width, 120);
    expect(tester.getSize(key('d')).width, 30);
    expect(tester.getSize(key('a')).width, 60);
    expect(tester.getSize(key('c')).width, 120);
    await drag.up();
    await tester.pumpAndSettle();
    expect(calls, [(3, 0)]);
  });

  for (final action in ['pointer cancel', 'disabled', 'membership changed', 'key changed', 'unmounted']) {
    testWidgets('$action clears a preview without committing it', (tester) async {
      final events = <int>[];
      Widget build({bool enabled = true, String member = 'c', String id = 'b'}) => MaterialApp(
        home: frame(
          layout.ReorderableWrap(
            dragEnabled: enabled,
            dragMembership: [member],
            onReorder: (_, _) => fail('cancelled move'),
            onReorderEnd: events.add,
            children: [_item('a'), _item(id)],
          ),
          width: 100,
        ),
      );
      await tester.pumpWidget(build());
      final drag = await tester.startGesture(tester.getCenter(key('a')));
      await drag.moveTo(const Offset(75, 10));
      await tester.pump();
      expect(tester.getTopLeft(key('a')).dx, 40);
      expect(key('handle-a'), findsNWidgets(2));
      switch (action) {
        case 'pointer cancel':
          await drag.cancel();
        case 'disabled':
          await tester.pumpWidget(build(enabled: false));
        case 'membership changed':
          await tester.pumpWidget(build(member: 'other'));
        case 'key changed':
          await tester.pumpWidget(build(id: 'other'));
        case 'unmounted':
          await tester.pumpWidget(const SizedBox());
      }
      if (action != 'pointer cancel') await drag.up();
      await tester.pumpAndSettle();
      expect(key('handle-a'), findsNWidgets(action == 'unmounted' ? 0 : 1));
      if (action != 'unmounted') {
        expect(tester.getTopLeft(key('a')).dx, 0);
        expect(events, [0]);
      }
    });
  }

  testWidgets('disabled handles and handles in fixed widgets never pick up an item', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: frame(
          layout.ReorderableWrap(
            onReorder: (_, _) => fail('move'),
            onReorderStart: (_) => fail('start'),
            children: [
              _item(
                'a',
                enabled: false,
                child: ColoredBox(color: Colors.red, child: tile('handle-a', 40, 20)),
              ),
              layout.ReorderableDragStartListener(
                child: ColoredBox(
                  key: const ValueKey('fixed'),
                  color: Colors.green,
                  child: tile('handle-fixed', 40, 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(key('a'));
    await tester.tap(key('fixed'));
  });

  testWidgets('duplicate keys identify the ambiguous item', (tester) async {
    await tester.pumpWidget(
      frame(layout.ReorderableWrap(onReorder: (_, _) {}, children: [_item('one'), _item('one')])),
    );
    expect(tester.takeException().toString(), contains('Duplicate key'));
  });
}
