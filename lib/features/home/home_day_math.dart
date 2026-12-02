/// Calendar-day helpers for the home cards.
///
/// The product rule is Asia/Shanghai everywhere: "days together" must flip at
/// 00:00 Beijing time even when the phone is set to another time zone, and it
/// must never flip at 23:59 because a device clock drifted.
library;

const Duration _shanghaiOffset = Duration(hours: 8);

/// The Beijing calendar day that [instant] falls on, returned as a UTC
/// midnight so `difference(...).inDays` counts calendar days, not 24h blocks.
DateTime shanghaiCalendarDay(DateTime instant) {
  final shifted = instant.toUtc().add(_shanghaiOffset);
  return DateTime.utc(shifted.year, shifted.month, shifted.day);
}

/// Inclusive day count: the first day together is 1.
///
/// 23:59 and 00:00 on either side of a Beijing midnight differ by exactly one
/// day, and a device in another time zone gets the same answer.
int daysTogetherInShanghai(DateTime start, DateTime now) {
  final days = shanghaiCalendarDay(now).difference(shanghaiCalendarDay(start));
  return days.inDays + 1;
}

/// Whole days from [now]'s Beijing day to [target]'s Beijing day. Negative
/// when the target already passed.
int daysUntilInShanghai(DateTime target, DateTime now) =>
    shanghaiCalendarDay(target)
        .difference(shanghaiCalendarDay(now))
        .inDays;
