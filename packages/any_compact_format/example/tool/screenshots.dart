import 'package:any_compact_format_example/demo_palette.dart';
import 'package:any_compact_format_example/main.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Widget> screenshots(BuildContext context, Widget Function(int, List<(String, Widget)>) gallery) {
  final samples = CompactExampleApp.examples;
  const input = TextStyle(fontSize: 20, color: DemoColors.gray);
  const result = TextStyle(fontSize: 40, fontFamily: 'Noto Sans', fontWeight: FontWeight.w700, color: DemoColors.blue);

  Widget line(String value, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(value, style: style),
  );
  Widget comparison(String feature) {
    final sample = samples.singleWhere((s) => s.feature == feature);
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [line(sample.result, result), line(sample.input, input)],
    );
  }

  Widget group(List<String> features) => gallery(2, [for (final feature in features) (feature, comparison(feature))]);
  final compact = samples.singleWhere((s) => s.feature == 'Compact numbers');
  return {
    'screenshot': gallery(1, [
      (
        '',
        Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 18,
          children: [
            line(compact.input, input.copyWith(fontSize: 102, fontWeight: FontWeight.w600)),
            const Icon(Icons.arrow_downward_rounded, size: 115, color: DemoColors.green),
            line(compact.result, result.copyWith(fontSize: 188)),
          ],
        ),
      ),
    ]),
    'overview': group([
      'Compact numbers',
      'Tiny decimals',
      'Huge integers',
      'Scientific',
      'Engineering',
      'SI prefixes',
    ]),
    'overview_2': group(['Sign & precision', 'Precision & rounding', 'Localization', 'File sizes', 'Area', 'Mass']),
  };
}
