import 'package:test/test.dart';

import '../example/console.dart';
import '../tool/screenshots.dart';

void main() {
  test('the Wrap illustration counts only hidden labels and shows all labels when expanded', () {
    expect(wrapRows(expanded: false), ['[Home] [Food] [Travel] [Health] [+4]']);
    expect(wrapRows(expanded: true), [
      '[Home] [Food] [Travel] [Health] [Savings]',
      '[Projects] [Bills] [Rent] [Collapse]',
    ]);
  });

  test('the thumbnail centers each number between shared grid edges', () {
    expect(terminalScreenshots()['screenshot']!.single.$2, [
      '┌───────────┬───┐',
      '│     1     │   │',
      '├───┬───────┤ 2 │',
      '│   │   4   │   │',
      '│ 3 ├───────┴───┤',
      '│   │     5     │',
      '└───┴───────────┘',
    ]);
  });

  test('default console output shows the two shrinking policies and all five grid areas', () {
    expect(renderConsole(), '''
Shrinkable Flex with middle ellipsis
[Save all selected photos]           [Add to album] [Share] [...]
[Save all... photos] [Add to album] [Share] [...]
[S...s] [A...m] [Share] [...]

Shrinkable Flex with compact labels
[Save all selected photos]           [Add to album] [Share] [...]
[Save] [Add] [Share] [...]
[↓] [+] [Share] [...]

Named grid areas
┌───────────────────────────────────────────────┬───────────────┐
│                    Housing                    │               │
├───────────────┬───────────────────────────────┤    Travel     │
│               │           Transport           │               │
│   Groceries   ├───────────────────────────────┴───────────────┤
│               │                    Savings                    │
└───────────────┴───────────────────────────────────────────────┘''');
  });

  test('fractional tracks share rounded borders at a custom width', () {
    expect(renderConsole(columns: 35), '''
Shrinkable Flex
with middle ellipsis
[Sav...os] [Add...um] [Share] [...]

Shrinkable Flex with compact labels
[Save]          [Add] [Share] [...]

Named grid areas
┌─────────────────────────┬───────┐
│         Housing         │       │
├────────┬────────────────┤Travel │
│        │   Transport    │       │
│Gro...es├────────────────┴───────┤
│        │        Savings         │
└────────┴────────────────────────┘''');
  });

  test('only surplus space expands the first gap at every supported width', () {
    for (var width = minColumns; width <= maxColumns; width++) {
      final lines = renderConsole(columns: width).split('\n');
      expect(lines.every((line) => line.length <= width), isTrue);
      final rows = lines.where((line) => line.startsWith('['));
      expect(rows, hasLength(2));
      const full = '[Save all selected photos] [Add to album] [Share] [...]';
      for (final row in rows) {
        expect(row, endsWith(' [Share] [...]'));
        expect(row.length, width, reason: row);
        if (width >= full.length) {
          expect(row, full.replaceFirst('] [', ']${' ' * (width - full.length + 1)}['));
        } else if (row == rows.last) {
          expect(row, matches(r'^\[(Save|↓)\] +\[(Add to album|Add|\+)\] \[Share\] \[\.\.\.\]$'));
        } else if (width == minColumns + 1) {
          expect(row, '[…]  […] [Share] [...]');
        } else {
          expect('] ['.allMatches(row), hasLength(3), reason: row);
        }
      }
      final grid = lines.skip(lines.indexOf('Named grid areas') + 1);
      expect(grid, hasLength(7));
      for (final line in grid) {
        expect(line.length, width, reason: line);
      }
    }
    expect(() => renderConsole(columns: minColumns - 1), throwsRangeError);
    expect(() => renderConsole(columns: maxColumns + 1), throwsRangeError);
  });
}
