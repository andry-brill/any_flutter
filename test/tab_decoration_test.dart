import 'dart:ui';

import 'package:any_borders/any_borders.dart';
import 'package:any_borders/extras.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'backtracking helpers preserve the closing side inside and outside offsets',
      () {
    for (final outward in [true, false]) {
      for (final align in [-1.0, 0.0, 1.0]) {
        final decoration = TabDecoration(
            offsetOutward: outward,
            enableCache: false,
            border: BoxBorder(
                corners: const RoundedCorner(radius: 18),
                sides: Side(
                    width: 10, align: align, color: const Color(0xff000000))));
        final c =
            decoration.buildContour(const Size(100, 70), TextDirection.ltr);
        final inside = 10 * (1 - align) / 2, outside = 10 * (1 + align) / 2;
        final inner = c.pathFor(ShapeBase.innerBorder),
            outer = c.pathFor(ShapeBase.outerBorder);
        expect(inner.contains(Offset(50, 70 - inside - 0.1)), isTrue);
        expect(inner.contains(Offset(50, 70 - inside + 0.1)), isFalse);
        expect(outer.contains(Offset(50, 70 + outside - 0.1)), isTrue);
        expect(outer.contains(Offset(50, 70 + outside + 0.1)), isFalse);
        final middle = Offset(50, 70 + (outside - inside) / 2);
        expect(
            c
                .regions(backgroundMerge: false)
                .regions
                .where((r) => r.$2.contains(middle))
                .length,
            1);
      }
    }
  });
  test('derives outward tab offsets from bottom corner extents by default', () {
    const decoration = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 12, n: 4),
        bottomRight: RoundedCorner.elliptical(p: 8, n: 24),
      ),
    );

    final points = decoration.points(
      Offset.zero & const Size(100, 40),
      TextDirection.ltr,
    );

    expect(points[0].point, const Offset(-12, 40));
    expect(points[1].point, const Offset(0, 40));
    expect(points[2].point, const Offset(0, 0));
    expect(points[3].point, const Offset(100, 0));
    expect(points[4].point, const Offset(100, 40));
    expect(points[5].point, const Offset(124, 40));
  });

  test('can inset tab offsets inside the bounds', () {
    const decoration = TabDecoration(
      offsetOutward: false,
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 12, n: 4),
        bottomRight: RoundedCorner.elliptical(p: 8, n: 24),
      ),
    );

    final points = decoration.points(
      Offset.zero & const Size(100, 40),
      TextDirection.ltr,
    );

    expect(points[0].point, const Offset(0, 40));
    expect(points[1].point, const Offset(12, 40));
    expect(points[2].point, const Offset(12, 0));
    expect(points[3].point, const Offset(76, 0));
    expect(points[4].point, const Offset(76, 40));
    expect(points[5].point, const Offset(100, 40));
  });

  test('normalizes oversized bottom corner extents to fit width', () {
    const decoration = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 80, n: 0),
        bottomRight: RoundedCorner.elliptical(p: 0, n: 40),
      ),
    );

    final points = decoration.points(
      Offset.zero & const Size(90, 40),
      TextDirection.ltr,
    );

    expect(points[0].point.dx, -60);
    expect(points[1].point.dx, 0);
    expect(points[4].point.dx, 90);
    expect(points[5].point.dx, 120);
  });

  test('oversized inset feet keep a visible body at finite and infinite radii',
      () {
    const size = Size(100, 60);
    for (final radius in [50.0, 60.0, double.infinity]) {
      final tab = TabDecoration(
          offsetOutward: false,
          border: BoxBorder(
              corners: RoundedCorner(radius: radius),
              sides: const Side(width: 4, color: Color(0xff224466))));
      final c = tab.buildContour(size, null);
      expect(c.count, 6);
      expect(c.segmentAt(2).length, 50);
      expect(c.clipPath.contains(const Offset(50, 30)), isTrue);
      expect(c.regions(backgroundMerge: false).regions, isNotEmpty);
    }
  });

  test('oversized asymmetric inset feet scale together inside fitted bounds',
      () {
    const size = Size(160, 100);
    const tab = TabDecoration(
        offsetOutward: false,
        border: BoxBorder(
            ratio: 1,
            bottomLeft: RoundedCorner.elliptical(p: 80),
            bottomRight: RoundedCorner.elliptical(n: 20)));
    final points = tab.points(Offset.zero & size, null);
    expect(points[0].point.dx, 30);
    expect(points[1].point.dx, 70);
    expect(points[4].point.dx, 120);
    expect(points[5].point.dx, 130);
    expect(tab.buildContour(size, null).clipPath.getBounds().isEmpty, isFalse);
  });

  test('resolves collapsed tab feet while keeping all authored points', () {
    const decoration = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 0, n: 0),
        bottomRight: RoundedCorner.elliptical(p: 0, n: 0),
      ),
    );

    final points = decoration.points(
      Offset.zero & const Size(100, 40),
      TextDirection.ltr,
    );

    final contour = decoration.buildContour(
      const Size(100, 40),
      TextDirection.ltr,
    );

    expect(points, hasLength(6));
    expect(points.first.point, points[1].point);
    expect(points.last.point, points[4].point);
    expect(contour.count, 4);
  });

  test('lerp moves the collapsed outward tab foot continuously', () {
    const collapsed = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 0, n: 0),
      ),
    );
    const expanded = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 20, n: 0),
      ),
    );

    final points = Point.lerp(
      collapsed.points(Offset.zero & const Size(100, 40), TextDirection.ltr),
      expanded.points(Offset.zero & const Size(100, 40), TextDirection.ltr),
      0.75,
    )!;

    expect(points, hasLength(6));
    expect(points[0].point, const Offset(-15, 40));
  });

  test('TabDecoration equality is based on BoxBorder and runtimeType', () {
    const a = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 12, n: 4),
        bottomRight: RoundedCorner.elliptical(p: 8, n: 24),
      ),
    );
    const b = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 12, n: 4),
        bottomRight: RoundedCorner.elliptical(p: 8, n: 24),
      ),
    );
    const c = TabDecoration(
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 16, n: 4),
        bottomRight: RoundedCorner.elliptical(p: 8, n: 24),
      ),
    );
    const d = TabDecoration(
      offsetOutward: false,
      border: BoxBorder(
        bottomLeft: RoundedCorner.elliptical(p: 12, n: 4),
        bottomRight: RoundedCorner.elliptical(p: 8, n: 24),
      ),
    );

    expect(a, b);
    expect(a, isNot(c));
    expect(a, isNot(d));
    expect(a, isNot(BoxDecoration(border: a.border)));
  });
}
