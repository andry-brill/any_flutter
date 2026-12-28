import 'package:any_layout/any_layout.dart' as layout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

enum _Collection { wrap, columns, grid }

void main() {
  for (final collection in _Collection.values) {
    group(collection.name, () {
      final events = <Object>[];
      setUp(events.clear);

      Widget build({bool Function(int)? canDrag, bool Function(layout.ReorderMove)? canMove, int member = 0}) {
        Widget item(String id) => layout.ReorderableItem(
          key: ValueKey(id),
          child: layout.ReorderableDragStartListener(child: tile('handle-$id', 40, 20)),
        );
        final children = [item('a'), tile('fixed', 40, 20), item('b'), item('c'), item('d')];
        void start(int index) => events.add('start $index');
        void end(int index) => events.add('end $index');
        Widget proxy(BuildContext context, Widget child, int index) => tile('proxy', 40, 20);
        final board = switch (collection) {
          _Collection.wrap => layout.ReorderableWrap(
            canDrag: canDrag,
            canMove: canMove,
            onReorderStart: start,
            onMove: events.add,
            onReorderEnd: end,
            dragMembership: [member],
            proxyBuilder: proxy,
            children: children,
          ),
          _Collection.columns => layout.ReorderableWrap.columns(
            columns: 5,
            canDrag: canDrag,
            canMove: canMove,
            onReorderStart: start,
            onMove: events.add,
            onReorderEnd: end,
            dragMembership: [member],
            proxyBuilder: proxy,
            children: children,
          ),
          _Collection.grid => layout.ReorderableGrid(
            columns: List.filled(5, const layout.Track.fr(1)),
            canDrag: canDrag,
            canMove: canMove,
            onReorderStart: start,
            onMove: events.add,
            onReorderEnd: end,
            dragMembership: [member],
            proxyBuilder: proxy,
            children: children,
          ),
        };
        return MaterialApp(
          home: GestureDetector(onTap: () => events.add('tap'), child: frame(board, width: 200)),
        );
      }

      testWidgets('denied pickup leaves taps available and starts no drag', (tester) async {
        final pickups = <int>[];
        await tester.pumpWidget(
          build(
            canDrag: (index) {
              pickups.add(index);
              return false;
            },
          ),
        );
        expect(pickups, isEmpty);
        final drag = await tester.startGesture(tester.getCenter(key('b')));
        await tester.pump();
        expect(key('proxy'), findsNothing);
        await drag.up();
        await tester.pumpAndSettle();
        expect(pickups, [1]);
        expect(events, ['tap']);
      });

      testWidgets('an unchanged drag starts and ends without proposing a move', (tester) async {
        await tester.pumpWidget(build(canMove: (_) => fail('unchanged')));
        final drag = await tester.startGesture(tester.getCenter(key('c')));
        await drag.moveBy(const Offset(2, 0));
        await drag.up();
        await tester.pumpAndSettle();
        expect(events, ['start 2', 'end 2']);
      });

      testWidgets('crosses a forbidden destination and commits a movable-only final index', (tester) async {
        final moves = <layout.ReorderMove>[];
        await tester.pumpWidget(
          build(
            canMove: (move) {
              moves.add(move);
              return move.finalIndex != 2;
            },
          ),
        );
        final origin = tester.getCenter(key('b')), fixed = tester.getRect(key('fixed'));
        final blocked = tester.getCenter(key('c')) + const Offset(4, 0);
        final last = tester.getCenter(key('d'));
        final drag = await tester.startGesture(origin);
        await drag.moveTo(blocked);
        await tester.pump();
        expect(tester.getCenter(key('b')), origin);
        expect(tester.getCenter(key('proxy')), blocked);
        expect(events, ['start 1']);
        await drag.moveTo(last + const Offset(4, 0));
        await tester.pump();
        expect(tester.getCenter(key('b')), last);
        expect(tester.getRect(key('fixed')), fixed);
        await drag.up();
        await tester.pumpAndSettle();
        const accepted = layout.ReorderMove(oldIndex: 1, finalIndex: 3);
        expect(moves, [const layout.ReorderMove(oldIndex: 1, finalIndex: 2), accepted, accepted]);
        expect(events, ['start 1', accepted, 'end 3']);
        expect(key('proxy'), findsNothing);
      });

      testWidgets('a rejected drop discards both the preview and a more recent pending move', (tester) async {
        final moves = <layout.ReorderMove>[];
        await tester.pumpWidget(
          build(
            canMove: (move) {
              moves.add(move);
              return move.finalIndex != 3;
            },
          ),
        );
        final origin = tester.getCenter(key('a')), second = tester.getCenter(key('b'));
        final drag = await tester.startGesture(origin);
        await drag.moveTo(second + const Offset(4, 0));
        await tester.pump();
        expect(tester.getCenter(key('a')), second);
        await drag.moveTo(tester.getCenter(key('c')) + const Offset(4, 0), timeStamp: const Duration(milliseconds: 10));
        await drag.moveTo(tester.getCenter(key('d')) + const Offset(4, 0), timeStamp: const Duration(milliseconds: 20));
        await tester.pump();
        expect(tester.getCenter(key('a')), second);
        expect(moves, [
          for (final i in [1, 2, 3]) layout.ReorderMove(oldIndex: 0, finalIndex: i),
        ]);
        await drag.up();
        await tester.pumpAndSettle();
        expect(tester.getCenter(key('a')), origin);
        expect(tester.getCenter(key('b')), second);
        expect(events, ['start 0', 'end 0']);
        expect(key('proxy'), findsNothing);
      });

      for (final guard in ['canDrag', 'canMove']) {
        testWidgets('rechecks the latest $guard before committing a preview', (tester) async {
          await tester.pumpWidget(build());
          final origin = tester.getCenter(key('c')), first = tester.getCenter(key('a'));
          final drag = await tester.startGesture(origin);
          await drag.moveTo(first - const Offset(4, 0));
          await tester.pump();
          expect(tester.getCenter(key('c')), first);
          await tester.pumpWidget(
            build(
              canDrag: (index) => guard != 'canDrag' || index != 2,
              canMove: (move) => guard != 'canMove' || move != const layout.ReorderMove(oldIndex: 2, finalIndex: 0),
            ),
          );
          await drag.up();
          await tester.pumpAndSettle();
          expect(events, ['start 2', 'end 2']);
          expect(tester.getCenter(key('c')), origin);
          expect(key('proxy'), findsNothing);
        });
      }

      for (final action in ['return to source', 'pointer cancel', 'membership change']) {
        testWidgets('$action ends at the pickup index without committing', (tester) async {
          final moves = <layout.ReorderMove>[];
          await tester.pumpWidget(
            build(
              canMove: (move) {
                moves.add(move);
                return true;
              },
            ),
          );
          final origin = tester.getCenter(key('b'));
          final drag = await tester.startGesture(origin);
          await drag.moveTo(tester.getCenter(key('a')) - const Offset(4, 0));
          await tester.pump();
          switch (action) {
            case 'return to source':
              await drag.moveTo(origin + const Offset(4, 0));
              await drag.up();
            case 'pointer cancel':
              await drag.cancel();
            case 'membership change':
              await tester.pumpWidget(build(member: 1));
              await drag.up();
          }
          await tester.pumpAndSettle();
          expect(moves, [const layout.ReorderMove(oldIndex: 1, finalIndex: 0)]);
          expect(events, ['start 1', 'end 1']);
          expect(tester.getCenter(key('b')), origin);
          expect(key('proxy'), findsNothing);
        });
      }
    });
  }
}
