import 'package:any_layout/any_layout.dart' show ReorderMove;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('moves convert between final indices and original insertion boundaries', () {
    for (final (from, to, boundary) in [(0, 1, 2), (1, 3, 4), (3, 0, 0), (2, 1, 1), (1, 1, 1)]) {
      final move = ReorderMove(oldIndex: from, finalIndex: to);
      expect(move.insertionIndex, boundary);
      expect(move.isForward, to > from);
      expect(move.isBackward, to < from);
      expect(move.isNoOp, from == to);
      final converted = ReorderMove.fromInsertionIndex(oldIndex: from, insertionIndex: boundary);
      expect(converted, move);
      expect(converted.hashCode, move.hashCode);
    }
    expect(
      const ReorderMove.fromInsertionIndex(oldIndex: 1, insertionIndex: 2),
      const ReorderMove(oldIndex: 1, finalIndex: 1),
    );
  });

  test('applyTo matches removal followed by insertion for every source and destination', () {
    for (final growable in [true, false]) {
      for (var from = 0; from < 5; from++) {
        for (var to = 0; to < 5; to++) {
          final expected = ['a', 'b', null, 'b', 'c'];
          final items = List.of(expected, growable: growable);
          expected.insert(to, expected.removeAt(from));
          ReorderMove(oldIndex: from, finalIndex: to).applyTo(items);
          expect(items, expected, reason: 'from $from to $to, growable $growable');
        }
      }
    }
  });

  test('applyTo checks both indices before changing the list, including no-ops', () {
    final items = ['a', 'b'];
    for (final (from, to) in [(2, 0), (0, 2), (2, 2)]) {
      final move = ReorderMove(oldIndex: from, finalIndex: to);
      expect(() => move.applyTo(items), throwsRangeError);
      expect(items, ['a', 'b']);
    }
    const ReorderMove(oldIndex: 0, finalIndex: 0).applyTo(const ['a']);
  });
}
