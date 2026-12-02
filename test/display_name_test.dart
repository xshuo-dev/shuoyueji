import 'package:between_us/shared/utils/display_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('displayInitial', () {
    test('uses the trailing capital for camel-cased Latin names', () {
      expect(displayInitial('XiaoC', fallback: '我'), 'C');
      expect(displayInitial('XiaoD', fallback: 'TA'), 'D');
    });

    test('uses the last word when a Latin name contains a space', () {
      expect(displayInitial('Xiao Chen', fallback: 'TA'), 'C');
    });

    test('keeps the first character for ordinary names', () {
      expect(displayInitial('Alice', fallback: 'TA'), 'A');
      expect(displayInitial('陈小雨', fallback: 'TA'), '陈');
    });

    test('falls back when the name is missing or blank', () {
      expect(displayInitial(null, fallback: 'TA'), 'T');
      expect(displayInitial('   ', fallback: '我'), '我');
    });
  });
}
