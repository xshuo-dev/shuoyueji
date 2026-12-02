import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/features/calendar/china_calendar.dart';

ChinaCalendarDay _day(int year, int month, int day) =>
    ChinaCalendar.describe(DateTime(year, month, day));

void main() {
  group('lunar dates', () {
    test('2026 Spring Festival is 正月初一 of 丙午 year', () {
      final day = _day(2026, 2, 17);

      expect(day.lunarDateLabel, '正月初一');
      expect(day.lunarDay, '初一');
      expect(day.lunarMonth, '正');
      expect(day.ganZhiYear, '丙午');
      expect(day.holidayName, '春节');
      expect(day.isHoliday, isTrue);
      expect(day.isAdjustedWorkday, isFalse);
    });

    test('2026 Mid-Autumn is 八月十五', () {
      final day = _day(2026, 9, 25);

      expect(day.lunarDateLabel, '八月十五');
      expect(day.holidayName, '中秋节');
    });

    test('known anchors from earlier years still convert', () {
      expect(_day(2025, 1, 29).lunarDateLabel, '正月初一');
      expect(_day(2025, 10, 6).lunarDateLabel, '八月十五');
      expect(_day(2024, 2, 10).lunarDateLabel, '正月初一');
    });

    test('a leap lunar month is labelled as 闰', () {
      final day = _day(2025, 8, 1);

      expect(day.lunarMonth, startsWith('闰'));
      expect(day.lunarDateLabel, startsWith('闰六月'));
    });
  });

  group('solar terms', () {
    test('2026 立春 and 清明 land on their calendar days', () {
      expect(_day(2026, 2, 4).solarTerm, '立春');
      expect(_day(2026, 4, 5).solarTerm, '清明');
    });

    test('a day without a solar term has none', () {
      expect(_day(2026, 3, 10).solarTerm, isNull);
    });
  });

  group('statutory holidays follow the State Council 2026 notice', () {
    test('New Year: Jan 1-3 off, Jan 4 make-up workday', () {
      for (final date in [1, 2, 3]) {
        final day = _day(2026, 1, date);
        expect(day.holidayName, '元旦节', reason: 'Jan $date should be 元旦节');
        expect(day.gridLabel, '元旦', reason: 'Jan $date should read 元旦');
        expect(day.isHoliday, isTrue);
      }
      final makeUp = _day(2026, 1, 4);
      expect(makeUp.holidayName, '元旦节');
      expect(makeUp.isHoliday, isFalse);
      expect(makeUp.isAdjustedWorkday, isTrue);
    });

    test('Spring Festival: Feb 15-23 off, Feb 14 and Feb 28 work', () {
      for (var date = 15; date <= 23; date++) {
        final day = _day(2026, 2, date);
        expect(day.holidayName, '春节', reason: 'Feb $date should be 春节');
        expect(day.isHoliday, isTrue);
      }
      expect(_day(2026, 2, 14).isAdjustedWorkday, isTrue);
      expect(_day(2026, 2, 28).isAdjustedWorkday, isTrue);
    });

    test('Qingming, Labour Day and Dragon Boat ranges', () {
      for (var date = 4; date <= 6; date++) {
        expect(_day(2026, 4, date).holidayName, '清明节');
      }
      for (var date = 1; date <= 5; date++) {
        expect(_day(2026, 5, date).holidayName, '劳动节');
      }
      expect(_day(2026, 5, 9).isAdjustedWorkday, isTrue);
      for (var date = 19; date <= 21; date++) {
        expect(_day(2026, 6, date).holidayName, '端午节');
      }
    });

    test('Mid-Autumn and National Day ranges with make-up days', () {
      for (var date = 25; date <= 27; date++) {
        expect(_day(2026, 9, date).holidayName, '中秋节');
      }
      for (var date = 1; date <= 7; date++) {
        expect(_day(2026, 10, date).holidayName, '国庆节');
      }
      expect(_day(2026, 9, 20).isAdjustedWorkday, isTrue);
      expect(_day(2026, 10, 10).isAdjustedWorkday, isTrue);
    });

    test('an ordinary day is not a holiday', () {
      final day = _day(2026, 10, 20);

      expect(day.holidayName, isNull);
      expect(day.isHoliday, isFalse);
      expect(day.isAdjustedWorkday, isFalse);
    });
  });

  group('grid label priority', () {
    test('holiday name outranks lunar day and solar term', () {
      expect(_day(2026, 2, 17).gridLabel, '春节');
      expect(_day(2026, 4, 5).gridLabel, '清明');
      expect(_day(2026, 10, 1).gridLabel, '国庆');
    });

    test('a make-up workday shows 班', () {
      expect(_day(2026, 2, 14).gridLabel, '班');
      expect(_day(2026, 10, 10).gridLabel, '班');
    });

    test('solar term outranks plain lunar date', () {
      expect(_day(2026, 2, 4).gridLabel, '立春');
    });

    test('ordinary days show their lunar date', () {
      final day = _day(2026, 10, 20);

      expect(day.gridLabel, day.lunarDay);
      expect(day.gridLabel, isNotEmpty);
    });
  });

  test('repeated lookups reuse the cached value', () {
    final first = ChinaCalendar.describe(DateTime(2026, 2, 17));
    final second = ChinaCalendar.describe(DateTime(2026, 2, 17));

    expect(identical(first, second), isTrue);
  });

  test('dates far outside the modern table still convert without throwing', () {
    final day = ChinaCalendar.describe(DateTime(1800, 1, 1));

    expect(day.date, DateTime(1800, 1, 1));
    expect(day.holidayName, isNull);
    expect(day.solarTerm, isNull);
  });
}
