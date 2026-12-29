import '../src/enums.dart';
import '../src/time_ago_context.dart';
import '../src/time_ago_step.dart';
import '../src/time_ago_update.dart';

const _afterOneMinute = Duration(minutes: 1, microseconds: 1);
const _afterThirtyMinutes = Duration(minutes: 30, microseconds: 1);

/// Intl calendar-oriented steps for activity feeds and message lists.
///
/// Values through one minute render the locale's current `now` label. Values
/// through 30 minutes use localized relative minutes. Older values render the
/// locale's named yesterday, today, or tomorrow, a localized month-day in the
/// current year, or a localized year-month-day in other years, combined with a
/// localized clock without seconds.
const steps = <TimeAgoStep>[
  TimeAgoStep.custom(unit: TimeAgoUnit.now, formatter: _now, nextUpdate: _neverUpdates),
  TimeAgoStep.unit(TimeAgoUnit.minute, minTime: _afterOneMinute),
  TimeAgoStep.custom(minTime: _afterThirtyMinutes, formatter: _dateTime, nextUpdate: _nextUpdate),
];

/// The same behavior as [steps], with seconds in the localized clock.
const stepsWithSeconds = <TimeAgoStep>[
  TimeAgoStep.custom(unit: TimeAgoUnit.now, formatter: _now, nextUpdate: _neverUpdates),
  TimeAgoStep.unit(TimeAgoUnit.minute, minTime: _afterOneMinute),
  TimeAgoStep.custom(minTime: _afterThirtyMinutes, formatter: _dateTimeWithSeconds, nextUpdate: _nextUpdate),
];

/// Calendar dates without a clock or relative time units.
///
/// Uses the locale's yesterday, today, and tomorrow labels, even across a
/// year boundary. Other dates include the year only outside the reference
/// year. Live labels change at midnight in the reference clock's time zone.
const stepsDateOnly = <TimeAgoStep>[
  TimeAgoStep.custom(
    minTime: Duration.zero,
    formatter: _dateOnly,
    nextUpdate: _nextDateOnlyUpdate,
    updateOnDirectionChange: false,
  ),
];

String _now(TimeAgoStepContext context) {
  return context.locale.now.current;
}

String _dateOnly(TimeAgoStepContext context) {
  final time = context.time;
  final to = context.to;
  return time == null || to == null ? '' : _calendarDate(context, time, to).date;
}

String _dateTime(TimeAgoStepContext context) {
  return _formatDateTime(context, includeSeconds: false);
}

String _dateTimeWithSeconds(TimeAgoStepContext context) {
  return _formatDateTime(context, includeSeconds: true);
}

String _formatDateTime(TimeAgoStepContext context, {required bool includeSeconds}) {
  final time = context.time;
  final to = context.to;
  if (time == null || to == null) {
    return '';
  }

  final (:date, :relative) = _calendarDate(context, time, to);
  final clock = context.resolvedFunctions.formatTime(time, includeSeconds: includeSeconds);
  return context.locale.calendar.combineDateAndTime(date, clock, relative: relative);
}

({String date, bool relative}) _calendarDate(TimeAgoStepContext context, DateTime time, DateTime to) {
  final calendar = context.locale.calendar;
  return switch (_calendarDayDifference(time, to)) {
    1 => (date: calendar.yesterday, relative: true),
    0 => (date: calendar.today, relative: true),
    -1 => (date: calendar.tomorrow, relative: true),
    _ when time.year == to.year => (date: context.resolvedFunctions.formatMonthDay(time), relative: false),
    _ => (date: context.resolvedFunctions.formatYearMonthDay(time), relative: false),
  };
}

int _calendarDayDifference(DateTime time, DateTime to) {
  // Compare civil dates on a uniform timeline, even on 23- or 25-hour days.
  final timeDate = DateTime.utc(time.year, time.month, time.day);
  final toDate = DateTime.utc(to.year, to.month, to.day);
  return toDate.difference(timeDate).inDays;
}

TimeAgoUpdate _neverUpdates(TimeAgoStepContext context) {
  return const TimeAgoUpdate.never();
}

TimeAgoUpdate _nextDateOnlyUpdate(TimeAgoStepContext context) => _nextUpdate(context, dateOnly: true);

TimeAgoUpdate _nextUpdate(TimeAgoStepContext context, {bool dateOnly = false}) {
  final time = context.time;
  final to = context.to;
  if (time == null || to == null) {
    return const TimeAgoUpdate.never();
  }

  final midnight = to.isUtc ? DateTime.utc : DateTime.new;
  final dayDifference = _calendarDayDifference(time, to);
  // Timestamp steps transition back to relative minutes before a future
  // event. A date later today stays "today" until the next midnight.
  final future = dateOnly ? dayDifference < 0 : context.duration.isNegative;
  if (!future) {
    if (dayDifference == 0 || dayDifference == 1) {
      return TimeAgoUpdate.after(midnight(to.year, to.month, to.day + 1).difference(to));
    }
    return time.year == to.year
        ? TimeAgoUpdate.after(midnight(to.year + 1).difference(to))
        : const TimeAgoUpdate.never();
  }
  if (dayDifference >= 0) return const TimeAgoUpdate.never();
  if (dayDifference == -1) {
    return TimeAgoUpdate.after(midnight(time.year, time.month, time.day).difference(to));
  }

  // A future date loses its year or becomes "tomorrow", whichever comes
  // first. January 1 becomes "tomorrow" while it is still December.
  final previousDay = midnight(time.year, time.month, time.day - 1);
  if (time.year > to.year) {
    final yearStart = midnight(time.year);
    if (yearStart.isBefore(previousDay)) return TimeAgoUpdate.after(yearStart.difference(to));
  }
  return TimeAgoUpdate.after(previousDay.difference(to));
}
