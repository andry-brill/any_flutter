import 'package:any_text/any_text.dart' as adaptive;
import 'package:any_text_example/demo_palette.dart';
import 'package:any_text_example/main.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Widget> screenshots(BuildContext context, Widget Function(int, List<(String, Widget)>) gallery) {
  final examples = {for (final (name, sample) in TextExample.examples) name: sample};
  final date = examples['Ordered compacts']!;
  const body = TextStyle(fontSize: 23, letterSpacing: -.3, color: DemoColors.text, fontWeight: FontWeight.w500);
  Widget dateAt(double size, Color color) => DefaultTextStyle(
    style: body.copyWith(fontSize: size, color: color, fontFamily: 'Inter', fontWeight: FontWeight.w600),
    child: date,
  );
  const file = adaptive.TextContent.plain('Summer vacation.pdf');
  const fileWidths = [736.0, 602.0, 504.0, 440.0, 386.0, 336.0];

  return {
    'screenshot': gallery(1, [
      (
        '',
        Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 18,
          children: [
            dateAt(73, DemoColors.gray),
            const Icon(Icons.arrow_downward_rounded, color: DemoColors.green, size: 116),
            dateAt(181, DemoColors.blue),
          ],
        ),
      ),
    ]),
    'overview': Column(
      spacing: 14,
      children: [
        for (final width in fileWidths)
          Expanded(
            child: SizedBox(
              width: width,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Center(
                    child: DefaultTextStyle.merge(
                      style: body.copyWith(fontSize: 27, height: 1.25),
                      child: travelFileRow,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
    'overview_2': gallery(2, [
      for (final (name, mode) in [
        ('Start ellipsis', adaptive.TextEllipsis.start),
        ('Middle ellipsis', adaptive.TextEllipsis.middle),
        ('End ellipsis', null),
      ])
        (name, _steps((_) => adaptive.Text(file, ellipsis: mode))),
      (
        'Styled spans',
        _steps(
          (_) => DefaultTextStyle.merge(
            style: const TextStyle(color: DemoColors.text),
            child: examples['Rich middle ellipsis']!,
          ),
          widths: [321, 254, 190],
        ),
      ),
      (
        'Combined modifiers',
        _steps(
          (step) => adaptive.Text(
            const adaptive.TextContent.plain('Travel'),
            modifiers: [
              if (step >= 1) const adaptive.UppercaseModifier(),
              if (step >= 2) const adaptive.PadModifier(minCharacters: 10, character: '·'),
            ],
          ),
          widths: [132, 178, 224],
        ),
      ),
      (
        'Multiline text',
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: DemoColors.canvas, borderRadius: BorderRadius.circular(12)),
          child: adaptive.Text(
            const adaptive.TextContent.plain('Photos from the summer trip are ready to share with your friends.'),
            style: body.copyWith(height: 1.5),
            maxLines: 3,
          ),
        ),
      ),
    ]),
  };
}

Widget _steps(Widget Function(int) sample, {List<double> widths = const [280, 202, 140]}) => Column(
  mainAxisSize: MainAxisSize.min,
  spacing: 9,
  children: [
    for (final (i, width) in widths.indexed)
      Container(
        alignment: Alignment.center,
        width: width,
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: [DemoColors.tint(DemoColors.gray, .06), DemoColors.canvas, DemoColors.blueTint][i],
          borderRadius: BorderRadius.circular(10),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: 22,
            fontWeight: i == 2 ? FontWeight.w600 : FontWeight.w500,
            color: [DemoColors.gray, DemoColors.text, DemoColors.blue][i],
          ),
          child: sample(i),
        ),
      ),
  ],
);
