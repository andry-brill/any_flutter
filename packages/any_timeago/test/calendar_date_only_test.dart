import 'package:any_timeago/any_timeago.dart';
import 'package:any_timeago/locales/de.dart' as de;
import 'package:any_timeago/locales/en.dart' as en;
import 'package:any_timeago/locales/en_us.dart' as en_us;
import 'package:any_timeago/locales/ja.dart' as ja;
import 'package:any_timeago/steps/intl_calendar.dart' as calendar;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(initializeTimeAgoDateFormatting);

  TimeAgoResult result(DateTime time, DateTime to) =>
      timeAgoResult(time, to: to, locale: en_us.locale, steps: calendar.stepsDateOnly);

  test('compares calendar days even at zero and a second across midnight', () {
    final midnight = DateTime.utc(2024, 3);
    final before = DateTime.utc(2024, 2, 29, 23, 59, 59);
    for (final format in TimeAgoFormat.values) {
      for (final (time, to, expected) in [
        (midnight, midnight, 'today'),
        (DateTime.utc(2024, 3, 1, 23, 59), midnight, 'today'),
        (before, midnight, 'yesterday'),
        (midnight, before, 'tomorrow'),
        (DateTime.utc(2024, 2, 28, 23, 59), midnight, 'Feb 28'),
      ]) {
        expect(
          timeAgo(
            time,
            to: to,
            locale: en_us.locale,
            steps: calendar.stepsDateOnly,
            format: format,
            directional: true,
            future: true,
          ),
          expected,
        );
      }
    }
  });

  test('uses localized names and date patterns in both directions', () {
    final to = DateTime.utc(2026, 7, 24, 12);
    for (final (locale, time, text) in [
      (de.locale, DateTime.utc(2026, 7, 23), 'gestern'),
      (de.locale, to, 'heute'),
      (ja.locale, DateTime.utc(2026, 7, 25, 23), '明日'),
      (ja.locale, DateTime.utc(2026, 7, 20, 12), '7月20日'),
      (en.locale, DateTime.utc(2026, 7, 20), '20 Jul'),
      (en_us.locale, DateTime.utc(2026, 9, 15, 9), 'Sep 15'),
      (en_us.locale, DateTime.utc(2025, 9, 15, 23), 'Sep 15, 2025'),
      (en.locale, DateTime.utc(2027, 7, 20), '20 Jul 2027'),
    ]) {
      expect(timeAgo(time, to: to, locale: locale, steps: calendar.stepsDateOnly), text);
    }
  });

  test('respects calendar overrides and fallback dates without formatting a clock', () {
    final locale = en.locale.copyWith(
      calendar: en.locale.calendar.copyWith(today: 'Today'),
      functions: const IntlTimeAgoLocaleFunctions('zz_ZZ'),
    );
    String label(DateTime time) => timeAgo(
      time,
      to: DateTime(2026, 7, 24),
      locale: locale,
      steps: calendar.stepsDateOnly,
      fallbackFunctions: const _DateFunctions(),
    );
    expect(label(DateTime(2026, 7, 24)), 'Today');
    expect(label(DateTime(2026, 7, 20)), 'Jul 20');
    expect(label(DateTime(2025, 7, 20)), 'Jul 20, 2025');
  });

  test('follows January 1 through every change and then stops', () {
    final time = DateTime.utc(2027, 1, 1, 17);
    for (final (to, expected, next) in [
      (DateTime.utc(2025, 12, 31), 'Jan 1, 2027', DateTime.utc(2026, 12, 31)),
      (DateTime.utc(2026, 12, 31), 'tomorrow', DateTime.utc(2027)),
      (DateTime.utc(2027), 'today', DateTime.utc(2027, 1, 2)),
      (time, 'today', DateTime.utc(2027, 1, 2)),
      (DateTime.utc(2027, 1, 2), 'yesterday', DateTime.utc(2027, 1, 3)),
      (DateTime.utc(2027, 1, 3), 'Jan 1', DateTime.utc(2028)),
    ]) {
      final value = result(time, to);
      expect(value.text, expected);
      expect(value.values.single.step, same(calendar.stepsDateOnly.single));
      expect((value.nextUpdate as TimeAgoUpdateAfter).duration, next.difference(to));
      expect(result(time, next.subtract(const Duration(milliseconds: 1))).text, expected);
    }
    final stable = result(time, DateTime.utc(2028));
    expect(stable.text, 'Jan 1, 2027');
    expect(stable.nextUpdate, isA<TimeAgoUpdateNever>());
  });

  test('drops the year at New Year and waits until the day before the date', () {
    final time = DateTime.utc(2028, 3, 1, 8);
    final before = result(time, DateTime.utc(2027, 12, 31, 23, 59));
    expect(before.text, 'Mar 1, 2028');
    expect((before.nextUpdate as TimeAgoUpdateAfter).duration, const Duration(minutes: 1));
    final sameYear = result(time, DateTime.utc(2028));
    expect(sameYear.text, 'Mar 1');
    expect((sameYear.nextUpdate as TimeAgoUpdateAfter).duration, const Duration(days: 59));
    expect(result(time, DateTime.utc(2028, 2, 29)).text, 'tomorrow');
  });

  test('yesterday takes precedence over the year for December 31', () {
    final time = DateTime.utc(2025, 12, 31, 23, 59);
    final yesterday = result(time, DateTime.utc(2026, 1, 1, 22));
    expect(yesterday.text, 'yesterday');
    expect((yesterday.nextUpdate as TimeAgoUpdateAfter).duration, const Duration(hours: 2));
    final stable = result(time, DateTime.utc(2026, 1, 2));
    expect(stable.text, 'Dec 31, 2025');
    expect(stable.nextUpdate, isA<TimeAgoUpdateNever>());
  });

  test('uses local midnights across spring and autumn offset changes', () {
    // US and European DST transition dates. In a fixed-offset zone these
    // still check the same contract with ordinary 24-hour days.
    for (final (month, day) in [(3, 8), (3, 29), (10, 25), (11, 1)]) {
      final start = DateTime(2026, month, day);
      final next = DateTime(2026, month, day + 1);
      final length = next.difference(start);
      final today = result(next.subtract(const Duration(seconds: 1)), start);
      expect(today.text, 'today');
      expect((today.nextUpdate as TimeAgoUpdateAfter).duration, length);
      final tomorrow = result(next, start);
      expect(tomorrow.text, 'tomorrow');
      expect((tomorrow.nextUpdate as TimeAgoUpdateAfter).duration, length);
      expect(result(start, next).text, 'yesterday');
      final later = result(DateTime(2026, month, day + 2), start);
      expect((later.nextUpdate as TimeAgoUpdateAfter).duration, length);
    }
  });

  test('the reference clock sets midnight even when the input uses another zone', () {
    final local = DateTime(2026, 5, 10, 23, 30);
    final utc = DateTime.utc(2026, 5, 10, 23, 30);
    for (final (time, to) in [(utc, local), (local, utc)]) {
      final today = result(time, to);
      expect(today.text, 'today');
      expect((today.nextUpdate as TimeAgoUpdateAfter).duration, const Duration(minutes: 30));
    }
  });

  test('duration results stay fixed', () {
    final value = durationAgoResult(Duration.zero, locale: en.locale, steps: calendar.stepsDateOnly);
    expect(value.text, 'today');
    expect(value.nextUpdate, isA<TimeAgoUpdateNever>());
  });
}

class _DateFunctions extends EnUsTimeAgoLocaleFunctions {
  const _DateFunctions();

  @override
  String formatTime(DateTime value, {bool includeSeconds = false}) => throw StateError('Unexpected clock');
}
