import 'package:any_timeago/any_timeago.dart';
import 'package:any_timeago/locales/en.dart' as en;
import 'package:any_timeago/steps/intl_calendar.dart' as calendar;
import 'package:any_timeago_example/demo_palette.dart';
import 'package:any_timeago_example/main.dart';
import 'package:material_ui/material_ui.dart';

Future<Map<String, Widget>> screenshots(
  BuildContext context,
  Widget Function(int, List<(String, Widget)>) gallery,
) async {
  await initializeTimeAgoDateFormatting();
  final examples = FormatShowcase.examples;
  final english = {for (final row in examples.where((e) => e.language == 'English')) row.feature: row.formats};
  const title = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: DemoColors.text);
  const label = TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: DemoColors.gray);
  const value = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: DemoColors.blue,
    fontFamilyFallback: ['Noto Sans JP'],
  );
  final now = DateTime.utc(2026, 12, 16, 12);
  String round(TimeAgoRounding mode) => timeAgo(
    now.subtract(const Duration(minutes: 1, seconds: 36)),
    to: now,
    locale: en.locale,
    steps: [TimeAgoStep.unit(TimeAgoUnit.minute, rounding: mode)],
  );
  Widget comparison(String before, String after) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      Text(before, style: label.copyWith(fontSize: 19)),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(after, style: value.copyWith(fontSize: 30)),
      ),
    ],
  );

  return {
    'screenshot': gallery(1, [
      (
        '',
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(child: Text(english['Past']!['Long']!, style: label.copyWith(fontSize: 95))),
            const Icon(Icons.arrow_downward_rounded, color: DemoColors.green, size: 116),
            Text(english['Past']!['Mini']!, style: value.copyWith(fontSize: 214, height: 1.1)),
          ],
        ),
      ),
    ]),
    'overview': gallery(2, [
      ('Round down', comparison('1 min 36 sec', round(TimeAgoRounding.floor))),
      ('Round to nearest', comparison('1 min 36 sec', round(TimeAgoRounding.round))),
      ('Cutoff', comparison('10 years', english['Cutoff']!['Long']!)),
      (
        'Calendar date',
        comparison(
          '2020-05-20',
          timeAgo(DateTime.utc(2020, 5, 20), to: now, locale: en.locale, steps: calendar.stepsDateOnly),
        ),
      ),
      ('Custom unit', comparison('30 years', english['Custom unit']!['Long']!)),
      ('Multiple units', comparison('17 days', english['Multi-unit']!['Long']!)),
    ]),
    'overview_2': gallery(2, [
      for (final row in examples.where((e) => e.language != 'English' || e.feature == 'Past'))
        (
          '',
          Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(row.language, style: title),
                  Text(row.feature, style: label),
                ],
              ),
              const SizedBox(height: 12),
              for (final format in row.formats.entries)
                Expanded(
                  child: Row(
                    spacing: 8,
                    children: [
                      Text(format.key, style: label),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(format.value, style: value),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ]),
  };
}
