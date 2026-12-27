import 'dart:math';

import 'package:any_sparklines/any_sparklines.dart';
import 'package:any_sparklines_example/demo_palette.dart';
import 'package:any_sparklines_example/main.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Widget> screenshots(BuildContext context, Widget Function(int, List<(String, Widget)>) gallery) {
  return {
    'screenshot': gallery(1, [('', _layeredRings())]),
    'overview': gallery(3, [
      for (final entry in galleryPlots.entries)
        (
          entry.key,
          Padding(
            padding: const EdgeInsets.all(8),
            child: Center(child: entry.value),
          ),
        ),
    ]),
  };
}

Widget _layeredRings() {
  const stroke = 14.0;
  const slice = 2 * pi / 8;
  const rings = [(84.0, .81, chartMainColor), (64.0, .62, chartSecondaryColor)];

  return SparklinesChart(
    animate: false,
    layout: const RelativeLayout(minX: -100, maxX: 100, minY: -100, maxY: 100),
    charts: [
      PieData.clockwise(
        thickness: const ThicknessData(size: Dx(stroke)),
        borderRadius: const Dx(stroke / 2),
        pies: [
          for (final (radius, fraction, color) in rings)
            for (final (progress, fill) in [(1.0, DemoColors.tint(color, .16)), (fraction, color)])
              DataPoint(
                x: radius,
                dy: progress * 2 * pi,
                data: {IThicknessOverride: ThicknessOverride(color: fill)},
              ),
        ],
      ),
      PieData.clockwise(
        thickness: const ThicknessData(size: Dx(2 * stroke)),
        borderRadius: const Dx(5),
        padAngle: pi / 36,
        pies: [
          for (var i = 0; i < 8; i++)
            DataPoint(
              x: 37,
              y: i * slice,
              dy: slice,
              data: {IThicknessOverride: ThicknessOverride(color: DemoColors.tint(DemoColors.blue, i < 6 ? .72 : .16))},
            ),
        ],
      ),
    ],
  );
}
