import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/features/home/home_screen.dart';

void main() {
  group('nextAnniversaryDate', () {
    test('returns today when the anniversary falls on the current day', () {
      expect(
        nextAnniversaryDate(
          DateTime(2026, 10, 21, 18, 30),
          DateTime(2020, 10, 21),
        ),
        DateTime(2026, 10, 21),
      );
    });

    test('keeps this year when the anniversary is still ahead', () {
      expect(
        nextAnniversaryDate(DateTime(2026, 10, 21, 8), DateTime(2020, 12, 1)),
        DateTime(2026, 12, 1),
      );
    });

    test('rolls to next year once the anniversary has passed', () {
      expect(
        nextAnniversaryDate(DateTime(2026, 10, 21, 8), DateTime(2020, 7, 31)),
        DateTime(2027, 7, 31),
      );
    });
  });
}
