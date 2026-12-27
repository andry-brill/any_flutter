import 'dart:ui';

import 'package:any_borders/any_borders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(DecorationCache.clear);

  tearDown(() {
    DecorationCache.limit = 1000;
    DecorationCache.clear();
  });

  test('returns null for missing keys', () {
    final key = (_TestDecoration(1), const Size(10, 10), TextDirection.ltr);

    expect(DecorationCache.get(key), isNull);
  });

  test('stores and returns contours by key', () {
    final key = (_TestDecoration(1), const Size(10, 10), TextDirection.ltr);
    final contour = _contour();

    DecorationCache.put(key, [contour]);

    expect(DecorationCache.get(key)!.single, same(contour));
  });

  test('evicts least recently used contours when limit is exceeded', () {
    DecorationCache.limit = 2;
    final firstKey =
        (_TestDecoration(1), const Size(10, 10), TextDirection.ltr);
    final secondKey =
        (_TestDecoration(2), const Size(10, 10), TextDirection.ltr);
    final thirdKey =
        (_TestDecoration(3), const Size(10, 10), TextDirection.ltr);
    final firstContour = _contour();
    final secondContour = _contour();
    final thirdContour = _contour();

    DecorationCache.put(firstKey, [firstContour]);
    DecorationCache.put(secondKey, [secondContour]);
    DecorationCache.put(thirdKey, [thirdContour]);

    expect(DecorationCache.get(firstKey), isNull);
    expect(DecorationCache.get(secondKey)!.single, same(secondContour));
    expect(DecorationCache.get(thirdKey)!.single, same(thirdContour));
  });

  test('refreshes key recency on get', () {
    DecorationCache.limit = 2;
    final firstKey =
        (_TestDecoration(1), const Size(10, 10), TextDirection.ltr);
    final secondKey =
        (_TestDecoration(2), const Size(10, 10), TextDirection.ltr);
    final thirdKey =
        (_TestDecoration(3), const Size(10, 10), TextDirection.ltr);
    final firstContour = _contour();
    final secondContour = _contour();
    final thirdContour = _contour();

    DecorationCache.put(firstKey, [firstContour]);
    DecorationCache.put(secondKey, [secondContour]);

    expect(DecorationCache.get(firstKey)!.single, same(firstContour));

    DecorationCache.put(thirdKey, [thirdContour]);

    expect(DecorationCache.get(secondKey), isNull);
    expect(DecorationCache.get(firstKey)!.single, same(firstContour));
    expect(DecorationCache.get(thirdKey)!.single, same(thirdContour));
  });

  test('clear removes stored contours', () {
    final key = (_TestDecoration(1), const Size(10, 10), TextDirection.ltr);

    DecorationCache.put(key, [_contour()]);
    DecorationCache.clear();

    expect(DecorationCache.get(key), isNull);
  });
}

Contour _contour() {
  return Contour(
    points: [
      Point(
        shape: const RoundedCorner(),
        point: Offset.zero,
        side: const Side(),
      ),
      Point(
        shape: const RoundedCorner(),
        point: const Offset(10, 0),
        side: const Side(),
      ),
      Point(
        shape: const RoundedCorner(),
        point: const Offset(10, 10),
        side: const Side(),
      ),
      Point(
        shape: const RoundedCorner(),
        point: const Offset(0, 10),
        side: const Side(),
      ),
    ],
    background: null,
    backgroundBase: ShapeBase.zeroBorder,
    clipBase: ShapeBase.zeroBorder,
    shadowBase: ShapeBase.zeroBorder,
  );
}

class _TestDecoration extends Decoration {
  final int value;

  const _TestDecoration(this.value);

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

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is _TestDecoration && other.value == value && super == other;
  }

  @override
  int get hashCode => Object.hash(super.hashCode, value);
}
