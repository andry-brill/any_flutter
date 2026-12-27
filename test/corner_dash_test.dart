import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _flows = [AnyDashFlow.fitCorners, AnyDashFlow.solidCorners];

AnyContour _box(
  AnyDashFlow flow, {
  Size size = const Size(170, 116),
  List<double> pattern = const [18, 14],
  double phase = 0,
  double width = 4,
  AnyDashCap cap = AnyDashCap.flat,
  AnyCorner corners = const RoundedCorner(),
  AnyEdgeProfile? profile,
  List<AnyBoxBreak> breaks = const [],
}) {
  final side = AnySide(
    width: width,
    align: AnySide.alignCenter,
    color: const Color(0xff007070),
    dash: AnyDash(pattern: pattern, phase: phase, cap: cap, flow: flow),
  );
  return AnyBoxDecoration(
      border: AnyBoxBorder(
    sides: side,
    corners: corners,
    breaks: breaks,
    profiles: AnyBoxBorderProfiles(top: profile),
  )).buildContour(size, TextDirection.ltr);
}

Path _mask(AnyContour c) => c.regions(backgroundMerge: false).regions.single.$2;

void main() {
  for (final flow in _flows) {
    test('$flow reserves both ends, preserves gaps and ignores phase', () {
      // A 170 px side holds two 9 px ends, five 14 px gaps and
      // four adjusted 20.5 px dashes.
      for (final phase in [0.0, 14.1, -100.25]) {
        final path = _mask(_box(flow, phase: phase));
        for (double x = .25; x < 170; x += .5) {
          final inside = x < 9 || x > 161 || (x - 9) % 34.5 >= 14;
          expect(path.contains(Offset(x, 0)), inside,
              reason: 'x=$x phase=$phase');
        }
      }
    });

    test('$flow keeps the alternating order of odd patterns', () {
      final path = _mask(
          _box(flow, size: const Size(132, 88), pattern: const [12, 6, 4]));
      for (double x = .5; x < 132; x++) {
        final s = (x + 6) % 44;
        final on = s < 12 || s >= 18 && s < 22 || s >= 34 && s < 40;
        expect(path.contains(Offset(x, 0)), on, reason: 'x=$x');
      }
    });

    test('$flow fits the whole zigzag, including dashes across vertices', () {
      // Eight 25 px slopes make ten repeats of [8, 12].
      final c = _box(flow,
          size: const Size(160, 90),
          pattern: const [8, 12],
          width: 2,
          profile: const AnyZigZagProfile(count: 4, depth: 15));
      final path = _mask(c);
      expect(c.count, 11);
      for (int i = 0; i < 8; i++) {
        final edge = c.segmentAt(i);
        expect(edge.length, closeTo(25, 1e-9));
        for (double s = .5; s < 25; s++) {
          final expected = (25 * i + s + 4) % 20 < 8;
          expect(path.contains(edge.pointAtDistance(s)), expected,
              reason: 'slope $i, s=$s');
        }
      }
    });

    test('$flow handles short edges and preserves intentional breaks', () {
      for (final cap in AnyDashCap.values) {
        final c = _box(flow, size: const Size(26, 90), cap: cap, breaks: const [
          AnyBoxBreak.vertical(ends: StraightSideEnd(trim: 3))
        ]);
        final path = _mask(c);
        for (final y in [0.0, 90.0]) {
          for (double x = .5; x < 26; x++) {
            expect(path.contains(Offset(x, y)), x < 10 || x > 16);
          }
        }
        // The second side has enough room for dashes.
        expect(path.contains(const Offset(26, 16)), isFalse);
      }
    });

    test('$flow handles overlapping round caps on short sides', () {
      final path = _mask(_box(flow,
          size: const Size(26, 90),
          width: 10,
          cap: AnyDashCap.round,
          pattern: const [18, 6]));
      // The two caps would meet only near the center of the stroke.
      expect(path.contains(const Offset(13, -4.5)), isTrue);
    });

    test('$flow cuts a break out of a corner dash without moving later dashes',
        () {
      final uncut = _box(flow, cap: AnyDashCap.round);
      final cut = _box(flow, cap: AnyDashCap.round, breaks: const [
        AnyBoxBreak.vertical(position: .03, ends: StraightSideEnd(trim: 2)),
      ]);
      final before = _mask(uncut), after = _mask(cut);
      expect(before.contains(const Offset(5, 0)), isTrue);
      expect(after.contains(const Offset(5, 0)), isFalse);
      for (double x = 8.25; x < 170; x++) {
        expect(after.contains(Offset(x, 0)), before.contains(Offset(x, 0)));
      }
    });

    test('$flow rejects patterns below the supported resolution', () {
      expect(() => _mask(_box(flow, pattern: const [1e-9, 1e-9])),
          throwsArgumentError);
    });
  }

  test('solid corners cover the fitted turn, including noncircular corners',
      () {
    for (final corners in const <AnyCorner>[
      RoundedCorner(radius: 24),
      BevelCorner(radius: 24),
    ]) {
      final centered = _box(AnyDashFlow.fitCorners, corners: corners);
      final solid = _box(AnyDashFlow.solidCorners, corners: corners);
      final short = _mask(centered), full = _mask(solid);
      for (final corner in solid.shapeCorners) {
        for (final t in [.1, .4, .6, .9]) {
          final at = corner.pointAt(t);
          expect(short.contains(at), t == .4 || t == .6,
              reason: '$corners, t=$t');
          expect(full.contains(at), isTrue, reason: '$corners, t=$t');
        }
      }
    }
  });
}
