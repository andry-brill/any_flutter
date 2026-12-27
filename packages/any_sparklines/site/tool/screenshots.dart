import 'dart:math';

import 'package:any_sparklines/any_sparklines.dart';
import 'package:any_sparklines_site/demo_palette.dart';
import 'package:any_sparklines_site/main.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Widget> screenshots(BuildContext context, Widget Function(int, List<(String, Widget)>) gallery) {
  Widget chart(String group, String name, List<ISparklinesData> Function(List<ISparklinesData>) compose) {
    final example = examples[group]!.singleWhere((e) => e.title == name);
    const options = CommonOptions(width: gridWidth, height: gridHeight, animation: false);
    return SizedBox.expand(
      child: FittedBox(
        child: SizedBox.square(
          dimension: gridWidth + 24,
          child: Center(child: example.plot(options, compose(example.initialCharts))),
        ),
      ),
    );
  }

  return {
    'overview_2': gallery(2, [
      ('Line and bar', chart('Combo charts', 'Line and bar', _combo)),
      ('Stacked bars', chart('Bar charts', 'Stacked bars', _stacked)),
      ('Variable line width', chart('Line charts', 'Linear dynamic thickness and paint', _flow)),
      ('Variable slice thickness', chart('Pie charts', 'Dynamic thickness', _slices)),
    ]),
  };
}

// Keep the site plots and use fewer, larger marks at README width.
List<DataPoint> _series(List<double> heights) => [
  for (final (i, height) in heights.indexed) DataPoint(x: (i + .5) / heights.length, dy: height),
];

List<ISparklinesData> _combo(List<ISparklinesData> charts) {
  final trend = _series([.40, .56, .76, .63, .55, .78, .93]);
  return [
    charts.whereType<BarData>().single.copyWith(
      bars: _series([.23, .35, .54, .42, .29, .46, .69]),
      borderRadius: const Px(4),
      thickness: ThicknessData(size: const Px(15), color: DemoColors.tint(DemoColors.green, .48)),
    ),
    charts.whereType<LineData>().single.copyWith(
      line: trend,
      lineType: const CurvedLineData(smoothness: 1),
      thickness: const ThicknessData(size: Px(4), color: DemoColors.blue),
      pointStyle: const CircleDataPointStyle(radius: Px(5), color: DemoColors.blue),
    ),
    LineData.scatter(
      layout: const RelativeLayout.normalized(),
      points: trend,
      pointStyle: const CircleDataPointStyle(radius: Px(2.2), color: DemoColors.background),
    ),
  ];
}

List<ISparklinesData> _stacked(List<ISparklinesData> charts) {
  final stack = DataPointPipeline().stack(spacing: .025);
  final bars = charts.first as BarData;
  return [
    for (final (values, color) in [
      ([.18, .28, .44, .30, .39, .21], DemoColors.blue),
      ([.16, .22, .28, .17, .25, .20], DemoColors.tint(DemoColors.green, .72)),
      ([.12, .18, .22, .15, .20, .11], DemoColors.tint(DemoColors.blue, .32)),
    ])
      bars.copyWith(
        bars: stack.build(_series(values)),
        layout: const RelativeLayout.normalized(),
        borderRadius: const Px(4),
        thickness: ThicknessData(size: const Px(18), color: color),
      ),
  ];
}

List<ISparklinesData> _flow(List<ISparklinesData> charts) {
  final line = charts.single as LineData;
  const stroke = 4.0;

  // Vary the stroke independently of the curve and taper it at both ends.
  double weight(double t) {
    final value = sin(pi * t);
    return value * value;
  }

  LineData wave(Color color, double Function(double) height, double Function(double) width) => line.copyWith(
    layout: const RelativeLayout.normalized(),
    thickness: ThicknessData(size: const Px(stroke), color: color),
    line: [
      for (var i = 0; i <= 100; i++)
        DataPoint(
          x: .04 + .92 * i / 100,
          dy: height(i / 100),
          data: {IThicknessOverride: ThicknessOverride(size: Px(stroke + width(i / 100)))},
        ),
    ],
  );

  return [
    wave(
      DemoColors.tint(DemoColors.blue, .22),
      (t) => .5 + .32 * sin(2 * pi * (t - .14)) + .2 * (t - .5),
      (t) => 13 * weight(t),
    ),
    wave(
      DemoColors.tint(DemoColors.green, .68),
      (t) => .5 + .26 * sin(2 * pi * t + .82) + .3 * (t - .5),
      (t) => 11 * weight(2 * t),
    ),
    wave(
      DemoColors.tint(DemoColors.blue, .88),
      (t) => .5 + .21 * sin(2 * pi * t - 2.32) + .3 * (t - .5),
      (t) => 12 * weight(t),
    ),
  ];
}

List<ISparklinesData> _slices(List<ISparklinesData> charts) {
  final pie = charts.single as PieData;
  const shades = [.32, .66, 1.0];
  return [
    pie.copyWith(
      pies: [
        for (final (i, slice) in pie.pies.indexed)
          slice.copyWith(
            data: {
              IThicknessOverride: ThicknessOverride(
                size: slice.thickness?.size,
                align: slice.thickness?.align,
                color: DemoColors.tint(DemoColors.blue, shades[i]),
              ),
            },
          ),
      ],
    ),
  ];
}
