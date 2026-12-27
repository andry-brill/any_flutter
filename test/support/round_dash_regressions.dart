import 'dart:ui' as ui;

import 'package:any_borders/any_borders.dart';
import 'package:flutter/painting.dart';

const _red = Color(0x80ff0000);
const _blue = Color(0x800000ff);

AnyBoxDecoration _example(double phase, bool mixed,
    {AnyDashFlow flow = AnyDashFlow.continuous}) {
  const tangent = Offset(1, -1.75);
  final horizontal = AnySide(
    width: 10,
    align: 0,
    color: _red,
    dash: AnyDash(
        pattern: const [18, 14],
        phase: phase,
        // Reproduce the original phase-sensitive cuts at exact distances.
        resizing: flow.usesPhase ? const {} : const {DashResize.dashes},
        cap: AnyDashCap.round,
        flow: flow),
  );
  final vertical = mixed
      ? horizontal.copyWith(
          gradient: const LinearGradient(colors: [_blue, _blue]))
      : horizontal;
  return AnyBoxDecoration(
    enableCache: false,
    border: AnyBoxBorder(
      sides: horizontal,
      right: vertical,
      left: vertical,
      corners: const RoundedCorner(radius: 18),
      profiles: const AnyBoxBorderProfiles(
          top: AnySegmentProfile(
              AnyBiarc(startTangent: tangent, endTangent: tangent))),
      breaks: const [
        AnyBoxBreak.horizontal(
          ends: ZigZagSideEnd(trim: 13.8, depth: 3),
          marker: SlashMarker.doubleSlash(overhang: 5, width: 2.5),
        )
      ],
    ),
  );
}

// A 20 px neck collapses between the two 12 px inside borders. Keep
// the corner under test well away from the collapsed part of the ring.
AnyContour _neck() {
  const vertices = [
    Offset(100, 0),
    Offset(160, 0),
    Offset(160, 60),
    Offset(100, 60),
    Offset(100, 40),
    Offset(60, 40),
    Offset(60, 60),
    Offset(0, 60),
    Offset(0, 0),
    Offset(60, 0),
    Offset(60, 20),
    Offset(100, 20),
  ];
  return AnyContour(
    background: null,
    backgroundBase: AnyShapeBase.shapeBorder,
    clipBase: AnyShapeBase.innerBorder,
    shadowBase: AnyShapeBase.outerBorder,
    points: [
      for (var i = 0; i < vertices.length; i++)
        AnyPoint(
          point: vertices[i],
          shape: RoundedCorner(radius: i == 1 ? 18 : 0),
          side: AnySide(
              width: 12,
              align: AnySide.alignInside,
              color: i.isEven ? _red : _blue,
              dash: const AnyDash(
                  pattern: [18, 14],
                  resizing: {},
                  phase: 27,
                  cap: AnyDashCap.round)),
        ),
    ],
  );
}

/// Probe the actual rendered masks on the VM and in the CanvasKit runner.
/// Translucent fills expose both missing coverage and double painting.
Future<int> checkRoundDashRegressions() async {
  const size = Size(340, 188);
  const origin = Offset(12, 72);
  const config = ImageConfiguration(
      size: size, textDirection: TextDirection.ltr, devicePixelRatio: 3);
  var checks = 0;
  Future<void> verify(String label, void Function(Canvas) paint,
      Map<Offset, Color?> samples) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(3)
      ..translate(origin.dx, origin.dy);
    paint(canvas);
    final pic = recorder.endRecording();
    final image = await pic.toImage(1092, 816);
    try {
      final bytes = (await image.toByteData())!;
      for (final e in samples.entries) {
        final q = (e.key + origin) * 3;
        final at = (q.dy.floor() * image.width + q.dx.floor()) * 4;
        final red = bytes.getUint8(at),
            blue = bytes.getUint8(at + 2),
            alpha = bytes.getUint8(at + 3);
        final expected = e.value;
        if ((alpha - (expected == null ? 0 : 128)).abs() > 8 ||
            (red - (expected == _red ? 128 : 0)).abs() > 8 ||
            (blue - (expected == _blue ? 128 : 0)).abs() > 8) {
          throw StateError(
              '$label at ${e.key} expected $expected, got R=$red B=$blue A=$alpha');
        }
        checks++;
      }
    } finally {
      image.dispose();
      pic.dispose();
    }
  }

  for (final mixed in [false, true]) {
    // At 28.6 CanvasKit previously failed to construct the clipped path.
    for (final phase in [14.1, 13.7, 28.6]) {
      final d = _example(phase, mixed);
      final renderer = d.resolveRenderer(config);
      try {
        final vertical = mixed ? _blue : _red;
        await verify('biarc phase=$phase mixed=$mixed',
            (canvas) => renderer.paint(canvas, Offset.zero), {
          if (phase != 28.6) ...{
            // The end of a top dash extends across the top-right split.
            const Offset(328.4, 29.2): _red,
            const Offset(332, 31): vertical,
            // The start of a left dash reaches back onto the bottom side.
            const Offset(5.7, 183.15): _red,
            const Offset(4, 181.3): vertical,
            const Offset(9, 185.6): null,
          },
          const Offset(0, 94): null,
          const Offset(340, 94): null,
        });
      } finally {
        renderer.dispose();
      }
    }
  }
  // Probe both owners of each corner, including the closing seam. The
  // top-right turn measures 39.37 px. At 16 px from its split the fitted
  // dash has ended (9 px plus its cap), while a solid turn still paints.
  for (final flow in [AnyDashFlow.fitCorners, AnyDashFlow.solidCorners]) {
    final d = _example(14.1, true, flow: flow);
    final renderer = d.resolveRenderer(config);
    final corners = d.buildContour(size, TextDirection.ltr).shapeCorners;
    final solid = flow == AnyDashFlow.solidCorners;
    try {
      await verify(
          'biarc $flow', (canvas) => renderer.paint(canvas, Offset.zero), {
        for (int i = 0; i < corners.length; i++) ...{
          corners[i].pointAt(.4): i.isOdd ? _red : _blue,
          corners[i].pointAt(.6): i.isOdd ? _blue : _red,
        },
        corners[1].pointAt(.1): solid ? _red : null,
        corners[1].pointAt(.9): solid ? _blue : null,
        const Offset(20, 188): solid ? _red : null,
        const Offset(0, 168): solid ? _blue : null,
        const Offset(0, 94): null,
        const Offset(340, 94): null,
      });
    } finally {
      renderer.dispose();
    }
  }

  // These caps meet short diagonal rails tangentially. PathOps can
  // reject different intersections on CanvasKit and the native engine.
  for (final (phase, x) in const [(5.0, 105.0), (15.0, 75.0), (28.0, 65.0)]) {
    final tooth = AnySide(
        width: 10,
        align: 0,
        color: _red,
        dash: AnyDash(
            pattern: const [18, 14],
            resizing: const {},
            phase: phase,
            cap: AnyDashCap.round));
    final zigzag = AnyBoxDecoration(
        border: AnyBoxBorder(
      sides: tooth,
      corners: const RoundedCorner(radius: 18),
      profiles: const AnyBoxBorderProfiles(
          top: AnyZigZagProfile(count: 6, depth: 10)),
    ));
    final renderer = zigzag.resolveRenderer(const ImageConfiguration(
        size: Size(120, 78),
        textDirection: TextDirection.ltr,
        devicePixelRatio: 3));
    try {
      await verify('zigzag phase=$phase',
          (canvas) => renderer.paint(canvas, Offset.zero), {
        Offset(x, 5): _red,
        const Offset(60, 40): null,
      });
    } finally {
      renderer.dispose();
    }
  }
  final neck = _neck();
  final regions = neck.regions(backgroundMerge: false).regions;
  await verify('split neck', (canvas) {
    for (final (side, path) in regions) {
      canvas.drawPath(path, Paint()..color = side.color!);
    }
  }, {
    const Offset(149, 8.2): _red,
    const Offset(151.7, 10.9): _blue,
    const Offset(30, 30): null,
    const Offset(130, 30): null,
  });
  return checks;
}
