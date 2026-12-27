import 'dart:ui';

import 'package:any_borders/any_borders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Decoration stores border defaults in Border', () {
    const border = Border(
      sides: Side(width: 4),
      corners: RoundedCorner(radius: 12),
      ratio: 2,
    );

    const decoration = _TestDecoration(border: border);

    expect(decoration.border, border);
    expect(
      decoration
          .getClipPath(Offset.zero & const Size(200, 200), TextDirection.ltr)
          .getBounds()
          .size,
      const Size(200, 100),
    );
  });

  test('BoxDecoration equality is based on BoxBorder and runtimeType', () {
    const a = BoxDecoration(
      border: BoxBorder(
        sides: Side(width: 4),
        corners: RoundedCorner(radius: 12),
      ),
    );
    const b = BoxDecoration(
      border: BoxBorder(
        sides: Side(width: 4),
        corners: RoundedCorner(radius: 12),
      ),
    );
    const c = BoxDecoration(
      border: BoxBorder(
        sides: Side(width: 8),
        corners: RoundedCorner(radius: 12),
      ),
    );

    expect(a, b);
    expect(a, isNot(c));
    expect(a, isNot(_TestDecoration(border: a.border)));
  });

  test('Border equality does not mix base and box border types', () {
    const base = Border(
      sides: Side(width: 4),
      corners: RoundedCorner(radius: 12),
    );

    const box = BoxBorder(
      sides: Side(width: 4),
      corners: RoundedCorner(radius: 12),
    );

    expect(base == box, isFalse);
    expect(box == base, isFalse);
  });
}

class _TestDecoration extends Decoration {
  const _TestDecoration({super.border});

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? textDirection,
      Border border, List<double> sideOffsets) {
    if (bounds.isEmpty) return const [];
    final side = border.sides.copyWith(offset: sideOffsets.single);
    return [
      point(bounds.topLeft, border: border, side: side),
      point(bounds.topRight, border: border, side: side),
      point(bounds.bottomRight, border: border, side: side),
      point(bounds.bottomLeft, border: border, side: side),
    ];
  }
}
