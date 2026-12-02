import 'package:between_us/app/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('yearly occurrence falling today is not pushed to next year', () {
    final entry = CalendarEntryData(
      id: 'anniversary-today',
      type: CalendarEntryType.anniversary,
      title: '相识纪念日',
      description: '',
      startsAt: DateTime(2020, 10, 21),
      repeatRule: CalendarRepeatRule.yearly,
    );
    final reference = DateTime(2026, 10, 21, 18, 30);

    expect(entry.nextOccurrenceFrom(reference), DateTime(2026, 10, 21));
  });

  test('yearly occurrence later this year stays in this year', () {
    final entry = CalendarEntryData(
      id: 'anniversary-later',
      type: CalendarEntryType.anniversary,
      title: '恋爱纪念日',
      description: '',
      startsAt: DateTime(2020, 12, 1),
      repeatRule: CalendarRepeatRule.yearly,
    );
    final reference = DateTime(2026, 10, 21, 18, 30);

    expect(entry.nextOccurrenceFrom(reference), DateTime(2026, 12, 1));
  });

  test('non-repeating event yesterday is no longer upcoming', () {
    final entry = CalendarEntryData(
      id: 'reminder-yesterday',
      type: CalendarEntryType.reminder,
      title: '提醒',
      description: '',
      startsAt: DateTime(2026, 10, 20, 9),
      repeatRule: CalendarRepeatRule.none,
    );

    expect(entry.nextOccurrenceFrom(DateTime(2026, 10, 21, 18, 30)), isNull);
  });
}
