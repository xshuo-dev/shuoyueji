import 'package:flutter/foundation.dart';
import 'package:lunar/lunar.dart';

/// One day of the Chinese calendar, as the calendar page needs it.
///
/// Wraps the `lunar` package so the UI and tests speak in product terms
/// (lunar label, solar term, statutory holiday, make-up workday) and a future
/// swap of the underlying engine only touches this file.
@immutable
class ChinaCalendarDay {
  const ChinaCalendarDay({
    required this.date,
    required this.lunarDay,
    required this.lunarMonth,
    required this.solarTerm,
    required this.holidayName,
    required this.isAdjustedWorkday,
    required this.ganZhiYear,
  });

  final DateTime date;

  /// Lunar day name, e.g. 初一, 十五, 廿三.
  final String lunarDay;

  /// Lunar month name without the 月 suffix, e.g. 正, 闰二, 腊.
  final String lunarMonth;

  /// One of the 24 solar terms when the day is exactly that term, else null.
  final String? solarTerm;

  /// Statutory holiday name (元旦节/春节/清明节/劳动节/端午节/中秋节/国庆节).
  final String? holidayName;

  /// True when the day is a make-up workday that belongs to [holidayName].
  final bool isAdjustedWorkday;

  /// Sexagenary year name, e.g. 丙午.
  final String? ganZhiYear;

  bool get isHoliday => holidayName != null && !isAdjustedWorkday;

  bool get isLunarMonthStart => lunarDay == '初一';

  String get lunarDateLabel => '$lunarMonth月$lunarDay';

  /// Short holiday name used in the month grid.
  ///
  /// The engine spells statutory days as 元旦节/清明节/…; calendars read better
  /// with 元旦/清明/端午/中秋/国庆, while 春节 and 劳动节 stay as they are.
  String? get holidayLabel {
    final name = holidayName;
    if (name == null) return null;
    return switch (name) {
      '元旦节' => '元旦',
      '清明节' => '清明',
      '端午节' => '端午',
      '中秋节' => '中秋',
      '国庆节' => '国庆',
      _ => name,
    };
  }

  /// Compact secondary label under the day number.
  ///
  /// Priority mirrors how Chinese calendars are read: the holiday carries the
  /// day, then a solar term, then the lunar month on its first day, then the
  /// plain lunar date.
  String? get gridLabel {
    final holiday = holidayLabel;
    if (holiday != null) return isAdjustedWorkday ? '班' : holiday;
    final term = solarTerm;
    if (term != null) return term;
    if (isLunarMonthStart) return '$lunarMonth月';
    if (lunarDay.isEmpty) return null;
    return lunarDay;
  }
}

/// Lunar dates, solar terms and the State Council holiday schedule.
///
/// Parsing is cached per day because the month grid rebuilds on every scroll
/// frame and the lunar engine computes a whole solar-term table per instance.
class ChinaCalendar {
  const ChinaCalendar._();

  static const int _cacheLimit = 512;
  static final Map<String, ChinaCalendarDay> _cache = {};

  static ChinaCalendarDay describe(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final key = dayKey(day);
    final cached = _cache[key];
    if (cached != null) return cached;
    final parsed = _parse(day);
    if (_cache.length >= _cacheLimit) _cache.clear();
    _cache[key] = parsed;
    return parsed;
  }

  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static ChinaCalendarDay _parse(DateTime day) {
    try {
      final lunar = Lunar.fromDate(day);
      final holiday = HolidayUtil.getHolidayByYmd(day.year, day.month, day.day);
      final term = lunar.getJieQi();
      return ChinaCalendarDay(
        date: day,
        lunarDay: lunar.getDayInChinese(),
        lunarMonth: lunar.getMonthInChinese(),
        solarTerm: term.isEmpty ? null : term,
        holidayName: holiday?.getName(),
        isAdjustedWorkday: holiday?.isWork() ?? false,
        ganZhiYear: lunar.getYearInGanZhi(),
      );
    } catch (_) {
      // Outside the engine's supported range: degrade to a plain day rather
      // than breaking the whole month view.
      return ChinaCalendarDay(
        date: day,
        lunarDay: '',
        lunarMonth: '',
        solarTerm: null,
        holidayName: null,
        isAdjustedWorkday: false,
        ganZhiYear: null,
      );
    }
  }
}
