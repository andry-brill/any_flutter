// flutter test --no-pub --reporter expanded test/benchmarks/curved_geometry.dart
// Run separately from straight_geometry.dart. Each phase gets a fresh contour.
import 'dart:convert';
import 'dart:math' as math;
import 'package:any_borders/any_borders.dart';
import 'package:any_borders/src/geometry_diagnostics.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _side = AnySide(color: Color(0xff224466), width: 6, align: 0);
const _size = Size(240, 160);
const _biarc = AnyBiarc(startTangent: Offset(1, 1), endTangent: Offset(1, 1));
const _arc = AnyArc(bulge: .2);
const _profile = AnyBoxBorderProfiles(top: AnySegmentProfile(_biarc));

AnyBoxDecoration _box(AnyBoxBorderProfiles profiles,
        {AnySide side = _side, List<AnyBoxBreak> breaks = const []}) =>
    AnyBoxDecoration(
        enableCache: false,
        border: AnyBoxBorder(
            sides: side,
            corners: const RoundedCorner(radius: 12),
            profiles: profiles,
            breaks: breaks));

AnyContour _disk(int count) {
  final angle = 2 * math.pi / count;
  return AnyContour(
    background: null,
    backgroundBase: AnyShapeBase.shapeBorder,
    clipBase: AnyShapeBase.innerBorder,
    shadowBase: AnyShapeBase.outerBorder,
    points: [
      for (int i = 0; i < count; i++)
        AnyPoint(
            point: Offset.fromDirection(angle * i, 100),
            side: _side,
            shape: const RoundedCorner(),
            segment: AnyArc.sweep(angle))
    ],
  );
}

void main() {
  test('native curve preparation and region assembly', () {
    void report(String name, AnyContour Function(int) build) {
      final counts = GeometryDiagnostics();
      counts.run(() => build(0).regions(backgroundMerge: false));
      const samples = 60;
      final prepare = <double>[], regions = <double>[];
      for (int pass = -2; pass < 5; pass++) {
        final timer = Stopwatch()..start();
        final contours = List.generate(samples, build);
        final first = timer.elapsedMicroseconds;
        for (final c in contours) {
          c.regions(backgroundMerge: false);
        }
        timer.stop();
        if (pass >= 0) {
          prepare.add(first / samples);
          regions.add((timer.elapsedMicroseconds - first) / samples);
        }
      }
      prepare.sort();
      regions.sort();
      print('CURVE_US ${jsonEncode({
            'name': name,
            'prepare': prepare[2],
            'regions': regions[2],
            'work': {for (final e in counts.counts.entries) e.key.name: e.value}
          })}');
    }

    for (final n in [4, 16, 64]) {
      report('$n arcs', (_) => _disk(n));
    }
    for (final (name, box) in [
      ('arc', _box(const AnyBoxBorderProfiles(top: AnySegmentProfile(_arc)))),
      ('biarc', _box(_profile)),
      (
        'dense dashes',
        _box(_profile,
            side: _side.copyWith(dash: const AnyDash(pattern: [3, 2])))
      ),
      (
        'linked gaps',
        _box(_profile, breaks: const [
          AnyBoxBreak.horizontal(
              ends: ZigZagSideEnd(trim: 15), marker: SlashMarker.doubleSlash()),
        ])
      ),
    ]) {
      report(name, (_) => box.buildContour(_size, TextDirection.ltr));
    }
    final tween = AnyDecorationTween(
        begin: _box(_profile),
        end: _box(_profile, side: _side.copyWith(width: 20)));
    report(
        'width tween',
        (i) =>
            tween.lerp((i + .5) / 60).buildContour(_size, TextDirection.ltr));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
