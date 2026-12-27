import 'dart:math' as math;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dash_resize_regressions.dart';

const _side = AnySide(color: Color(0xff19747d), width: 4, align: 0);

AnyContour _circle(AnyDash dash) => AnyContour(
      background: null,
      backgroundBase: AnyShapeBase.shapeBorder,
      shadowBase: AnyShapeBase.outerBorder,
      clipBase: AnyShapeBase.innerBorder,
      points: [
        for (final x in [-50.0, 50.0])
          AnyPoint(
              point: Offset(x, 0),
              shape: const RoundedCorner(),
              segment: const AnyArc(bulge: 1),
              side: _side.copyWith(dash: dash)),
      ],
    );

void main() {
  for (final flow in AnyDashFlow.values) {
    for (final targets in resizeSets) {
      test('$flow resizing $targets with flat and round caps', () async {
        for (final cap in AnyDashCap.values) {
          await checkDashResize(flow, targets, cap);
        }
      });
    }
  }

  test('the default fits exactly ten repeats around a two-arc circle', () {
    const dash = AnyDash(pattern: [18, 14]);
    expect(dash.resizing, {DashResize.dashes});
    final mask =
        _circle(dash).regions(backgroundMerge: false).regions.single.$2;
    const period = 10 * math.pi;
    for (int i = 0; i < 10; i++) {
      for (final s in [.5, period - 14.5, period - 13.5, period - .5]) {
        final point = Offset.fromDirection(math.pi + (i * period + s) / 50, 50);
        expect(mask.contains(point), s < period - 14,
            reason: 'repeat $i, s=$s');
      }
    }
  });

  test('phase wraps at the requested cycle even after resizing', () {
    for (final targets in resizeSets) {
      Path path(double phase) => _circle(
              AnyDash(pattern: const [18, 14], phase: phase, resizing: targets))
          .regions(backgroundMerge: false)
          .regions
          .single
          .$2;
      final a = path(-7), b = path(25), c = path(57);
      for (int i = 0; i < 320; i++) {
        final at = Offset.fromDirection(i * math.pi / 160, 50);
        expect(a.contains(at), b.contains(at));
        expect(c.contains(at), b.contains(at));
      }
    }
  });

  test('matching resized runs cross fills and the closing vertex', () {
    const style = AnyDash(pattern: [18, 14]);
    final main = _side.copyWith(dash: style);
    final right = _side.copyWith(
        color: const Color(0xff003377),
        dash: const AnyDash(
            pattern: [18, 14],
            resizing: {DashResize.dashes, DashResize.corners}));
    final box =
        AnyBoxDecoration(border: AnyBoxBorder(sides: main, right: right))
            .buildContour(const Size(170, 120), TextDirection.ltr);
    final regions = box.regions(backgroundMerge: false).regions;
    final path = regions.firstWhere((r) => r.$1.color == right.color).$2;
    // The ignored corners flag must not split the 580 px perimeter.
    expect(path.contains(const Offset(170, 13)), isFalse);
    expect(path.contains(const Offset(170, 28)), isTrue);

    final open =
        AnyBoxDecoration(border: AnyBoxBorder(sides: main, bottom: _side))
            .buildContour(const Size(170, 120), TextDirection.ltr);
    final wrap = open.regions(backgroundMerge: false).regions.single.$2;
    // This 410 px run starts on the left and fits 13 repeats across index 0.
    expect(wrap.contains(const Offset(3, 0)), isFalse);
    expect(wrap.contains(const Offset(9, 0)), isTrue);
  });

  test('odd patterns scale entries according to their alternating role', () {
    final side = _side.copyWith(
        dash: const AnyDash(
            pattern: [12, 6, 4],
            flow: AnyDashFlow.restartPerSide,
            resizing: {DashResize.gaps}));
    final c = AnyBoxDecoration(border: AnyBoxBorder(sides: side))
        .buildContour(const Size(138, 90), TextDirection.ltr);
    final path = c.regions(backgroundMerge: false).regions.single.$2;
    // Three 46 px cycles. Keep painted 12, 4, 6 and resize the gaps by 24/22.
    for (double x = .25; x < 138; x += .5) {
      final s = x % 46;
      final second = 12 + 6 * 24 / 22, third = 16 + 18 * 24 / 22;
      final ink = s < 12 ||
          s >= second && s < second + 4 ||
          s >= third && s < third + 6;
      expect(path.contains(Offset(x, 0)), ink, reason: 'x=$x');
    }
  });

  test('corner-only resizing shares excess equally across unequal turns', () {
    final side = _side.copyWith(
        dash: const AnyDash(
            pattern: [18, 14],
            flow: AnyDashFlow.solidCorners,
            resizing: {DashResize.corners}));
    final c = AnyBoxDecoration(
            border: AnyBoxBorder(
                sides: side, topLeft: const RoundedCorner(radius: 30)))
        .buildContour(const Size(190, 120), TextDirection.ltr);
    final path = c.regions(backgroundMerge: false).regions.single.$2;
    // 160 straight pixels minus the right 9 px reservation leaves
    // 151 px. Four dashes and five gaps leave 4.5 px at each end.
    for (double x = 30.25; x < 190; x += .5) {
      final ink = x < 34.5 || x > 176.5 || (x - 34.5) % 32 >= 14;
      expect(path.contains(Offset(x, 0)), ink, reason: 'x=$x');
    }
  });

  test('round caps avoid a fitted gap narrower than the stroke', () {
    for (final cap in AnyDashCap.values) {
      final side = _side.copyWith(
          width: 10,
          dash: AnyDash(
              pattern: const [18, 14],
              flow: AnyDashFlow.restartPerSide,
              cap: cap,
              resizing: const {DashResize.gaps}));
      final c = AnyBoxDecoration(border: AnyBoxBorder(sides: side))
          .buildContour(const Size(54, 80), TextDirection.ltr);
      // Two repeats would reduce the gap to 9 px. Round caps need more.
      final path = c.regions(backgroundMerge: false).regions.single.$2;
      expect(path.contains(const Offset(34, 0)), cap == AnyDashCap.flat);
    }
  });

  test('shortening a pattern never reduces reserved corner coverage', () {
    for (final targets
        in resizeSets.where((s) => s.contains(DashResize.corners))) {
      final side = _side.copyWith(
          dash: AnyDash(
              pattern: const [18, 14],
              flow: AnyDashFlow.fitCorners,
              resizing: targets));
      final c = AnyBoxDecoration(border: AnyBoxBorder(sides: side))
          .buildContour(const Size(156, 100), TextDirection.ltr);
      final path = c.regions(backgroundMerge: false).regions.single.$2;
      expect(path.contains(const Offset(8.8, 0)), isTrue);
      expect(path.contains(const Offset(147.2, 0)), isTrue);
      // With corners alone, one fewer complete repeat fits and the
      // excess length extends the corners. Other targets can shrink.
      expect(path.contains(const Offset(14, 0)), targets.length == 1);
    }
  });

  test('resize order is immaterial and tween targets switch at halfway', () {
    const a = AnyDash(
        pattern: [18, 14], resizing: {DashResize.dashes, DashResize.gaps});
    const b = AnyDash(
        pattern: [18, 14], resizing: {DashResize.gaps, DashResize.dashes});
    const c = AnyDash(
        pattern: [20, 14],
        flow: AnyDashFlow.fitCorners,
        resizing: {DashResize.corners});
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const AnyDash(pattern: [18, 14])));
    AnyDash step(double t) =>
        AnySide.lerp(_side.copyWith(dash: a), _side.copyWith(dash: c), t).dash!;
    expect(step(.49).resizing, a.resizing);
    expect(step(.5).resizing, c.resizing);
    expect(step(.5).pattern, [19, 14]);
    expect(step(.5).flow, c.flow);
  });
}
