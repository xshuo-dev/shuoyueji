import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/models/memory_models.dart';
import 'package:between_us/features/memories/on_this_day.dart';

TimelineEntry _entry({
  required String id,
  required DateTime on,
  String? title,
  String? detail,
  int imageCount = 0,
}) {
  return TimelineEntry(
    id: id,
    kind: TimelineKind.note,
    occurredOn: on,
    imageCount: imageCount,
    imagePaths: imageCount == 0
        ? const []
        : List.generate(imageCount, (i) => 'space-1/$id-$i.jpg'),
    refTable: 'notes',
    title: title,
    detail: detail,
  );
}

void main() {
  final today = DateTime(2026, 11, 2);

  group('groupOnThisDay', () {
    test('groups entries that share the month/day of earlier years', () {
      final groups = groupOnThisDay(
        [
          _entry(id: 'a', on: DateTime(2025, 11, 2), title: '去年今天写的'),
          _entry(id: 'b', on: DateTime(2024, 11, 2), title: '两年前'),
          _entry(id: 'c', on: DateTime(2025, 11, 3), title: '差一天'),
          _entry(id: 'd', on: DateTime(2026, 11, 2), title: '今天'),
        ],
        today: today,
      );

      expect(groups.map((group) => group.yearsAgo), <int>[1, 2]);
      expect(groups.first.entries.single.id, 'a');
      expect(groups.last.entries.single.id, 'b');
    });

    test('returns nothing when there is no memory on that day', () {
      final groups = groupOnThisDay(
        [_entry(id: 'a', on: DateTime(2025, 3, 3))],
        today: today,
      );

      expect(groups, isEmpty);
    });

    test('ignores entries older than maxYears', () {
      final groups = groupOnThisDay(
        [
          _entry(id: 'a', on: DateTime(2020, 11, 2)),
          _entry(id: 'b', on: DateTime(2023, 11, 2)),
        ],
        today: today,
        maxYears: 3,
      );

      expect(groups.single.yearsAgo, 3);
      expect(groups.single.entries.single.id, 'b');
    });

    test('sorts multiple entries for the same year newest first', () {
      final groups = groupOnThisDay(
        [
          _entry(
            id: 'morning',
            on: DateTime(2025, 11, 2, 1),
            title: '早上的',
          ),
          _entry(
            id: 'night',
            on: DateTime(2025, 11, 2, 14),
            title: '晚上的',
          ),
        ],
        today: today,
      );

      expect(groups.single.entries.map((e) => e.id), <String>['night', 'morning']);
    });

    test('skips February 29 in non-leap years instead of folding it', () {
      // 2025 is not a leap year, so looking back from 2028-02-29 must skip 2025.
      final groups = groupOnThisDay(
        [
          _entry(id: 'leap', on: DateTime(2024, 2, 29), title: '闰年'),
          _entry(id: 'fold', on: DateTime(2025, 2, 28), title: '不该被折叠'),
        ],
        today: DateTime(2028, 2, 29),
      );

      expect(groups.map((group) => group.yearsAgo), <int>[4]);
      expect(groups.single.entries.single.id, 'leap');
    });

    test('handles an empty timeline', () {
      expect(groupOnThisDay(const [], today: today), isEmpty);
    });
  });

  group('entriesAroundDate', () {
    final anniversaries = [
      _entry(id: 'anniv', on: DateTime(2023, 3, 14), title: '纪念日'),
      _entry(id: 'before', on: DateTime(2024, 3, 10), title: '三天前'),
      _entry(id: 'same', on: DateTime(2025, 3, 14), title: '同一天'),
      _entry(id: 'far', on: DateTime(2025, 6, 1), title: '很远'),
    ];

    test('keeps entries inside the window across years', () {
      final related = entriesAroundDate(
        anniversaries,
        anchor: DateTime(2023, 3, 14),
        excludeId: 'anniv',
      );

      expect(related.map((e) => e.id), containsAll(<String>['before', 'same']));
      expect(related.map((e) => e.id), isNot(contains('far')));
      expect(related.map((e) => e.id), isNot(contains('anniv')));
    });

    test('narrows with a smaller window', () {
      final related = entriesAroundDate(
        anniversaries,
        anchor: DateTime(2023, 3, 14),
        excludeId: 'anniv',
        windowDays: 1,
      );

      expect(related.map((e) => e.id), <String>['same']);
    });

    test('wraps across the new year boundary', () {
      final wrapped = entriesAroundDate(
        [_entry(id: 'ny', on: DateTime(2024, 1, 2), title: '跨年')],
        anchor: DateTime(2023, 12, 30),
        excludeId: 'none',
        windowDays: 4,
      );

      expect(wrapped.map((e) => e.id), <String>['ny']);
    });

    test('handles an empty list', () {
      expect(
        entriesAroundDate(
          const [],
          anchor: DateTime(2023, 3, 14),
          excludeId: 'x',
        ),
        isEmpty,
      );
    });
  });

  group('OnThisDayCard', () {
    testWidgets('renders one row per entry and reports taps', (tester) async {
      final opened = <String>[];
      final groups = groupOnThisDay(
        [
          _entry(id: 'a', on: DateTime(2025, 11, 2), title: '海边'),
          _entry(id: 'b', on: DateTime(2025, 11, 2), title: '火锅', imageCount: 2),
        ],
        today: today,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OnThisDayCard(
              groups: groups,
              titleFor: (group) => '去年的今天',
              onOpen: (entry) => opened.add(entry.id),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('memory-on-this-day')), findsOneWidget);
      expect(find.text('去年的今天'), findsOneWidget);
      expect(find.text('海边'), findsOneWidget);
      expect(find.text('火锅'), findsOneWidget);
      expect(find.byIcon(Icons.photo_outlined), findsOneWidget);

      await tester.tap(find.text('海边'));
      expect(opened, <String>['a']);
    });

    testWidgets('renders nothing when there are no groups', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OnThisDayCard(
              groups: const [],
              titleFor: (group) => 'x',
              onOpen: (_) {},
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('memory-on-this-day')), findsNothing);
    });
  });
}
