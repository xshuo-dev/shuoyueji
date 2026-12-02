import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/search/memory_search.dart';

PlanRecord _plan({
  required String id,
  required String title,
  String? body,
  required DateTime createdAt,
  String status = 'idea',
  DateTime? deletedAt,
}) {
  return PlanRecord(
    id: id,
    coupleSpaceId: 'space-1',
    createdBy: 'user-a',
    title: title,
    body: body,
    status: status,
    createdAt: createdAt,
    updatedAt: createdAt,
    deletedAt: deletedAt,
  );
}

NoteRecord _note({
  required String id,
  required String body,
  required DateTime authoredAt,
  List<String> imagePaths = const [],
  DateTime? deletedAt,
}) {
  final shanghai = authoredAt.toUtc().add(const Duration(hours: 8));
  final localDate =
      '${shanghai.year}-${shanghai.month.toString().padLeft(2, '0')}-${shanghai.day.toString().padLeft(2, '0')}';
  return NoteRecord(
    id: id,
    coupleSpaceId: 'space-1',
    authorProfileId: 'user-a',
    body: body,
    authoredAt: authoredAt,
    authorLocalDate: localDate,
    createdAt: authoredAt,
    updatedAt: authoredAt,
    deletedAt: deletedAt,
    imagePaths: imagePaths,
  );
}

void main() {
  final now = DateTime.utc(2026, 11, 2, 6); // 2026-11-02 14:00 Asia/Shanghai

  final notes = [
    _note(
      id: 'n1',
      body: '海边的日落很好看，我们下次还要去。',
      authoredAt: DateTime.utc(2026, 10, 20, 4),
    ),
    _note(
      id: 'n2',
      body: '今天做了一顿番茄炖牛腩，你说比外面好吃。',
      authoredAt: DateTime.utc(2026, 10, 31, 12),
      imagePaths: const ['space-1/u/a.jpg'],
    ),
    _note(
      id: 'n3',
      body: '删除掉的随记不该出现在搜索结果里（海边）',
      authoredAt: DateTime.utc(2026, 10, 25, 4),
      deletedAt: DateTime.utc(2026, 10, 26, 4),
    ),
    _note(
      id: 'n-last-year',
      body: '去年的今天我们在海边散步。',
      authoredAt: DateTime.utc(2025, 11, 2, 5),
    ),
    _note(
      id: 'n-leap',
      body: '闰年那天的海边。',
      authoredAt: DateTime.utc(2024, 2, 29, 5),
    ),
  ];

  final plans = [
    _plan(
      id: 'p1',
      title: '去海边过周年',
      body: '订一间能看到海的民宿',
      createdAt: DateTime.utc(2026, 10, 28, 2),
    ),
    _plan(
      id: 'p2',
      title: '学做三道菜',
      body: '番茄牛腩、蒜香排骨、奶油蘑菇汤',
      createdAt: DateTime.utc(2026, 9, 12, 2),
    ),
    _plan(
      id: 'p3',
      title: '已归档的海边计划',
      createdAt: DateTime.utc(2026, 10, 1, 2),
      deletedAt: DateTime.utc(2026, 10, 2, 2),
    ),
  ];

  group('shanghaiDay', () {
    test('uses the Asia/Shanghai calendar day', () {
      // 2026-11-01T17:30Z is 2026-11-02 01:30 in Shanghai.
      expect(
        shanghaiDay(DateTime.utc(2026, 11, 1, 17, 30)),
        DateTime(2026, 11, 2),
      );
    });
  });

  group('keyword search', () {
    test('matches note bodies and plan titles/bodies', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(keyword: '海边'),
        now: now,
      );

      expect(hits.map((hit) => hit.id), containsAll(<String>['n1', 'p1']));
      // Deleted records never surface.
      expect(hits.map((hit) => hit.id), isNot(contains('n3')));
      expect(hits.map((hit) => hit.id), isNot(contains('p3')));
    });

    test('is case insensitive and ANDs multiple tokens', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(keyword: '牛腩 番茄'),
        now: now,
      );

      expect(hits.map((hit) => hit.id), containsAll(<String>['n2', 'p2']));
    });

    test('returns nothing when one token is missing', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(keyword: '海边 排骨'),
        now: now,
      );

      expect(hits, isEmpty);
    });

    test('ranks earlier matches first', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(keyword: '海边'),
        now: now,
      );

      expect(hits.first.isNote, isTrue);
      expect(hits.first.id, 'n1');
    });

    test('empty query lists everything that is not deleted', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(),
        now: now,
      );

      expect(hits.length, 6); // 4 notes + 2 plans
      expect(hits.map((hit) => hit.id), isNot(contains('n3')));
      expect(hits.map((hit) => hit.id), isNot(contains('p3')));
    });

    test('respects the limit', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(),
        now: now,
        limit: 2,
      );

      expect(hits.length, 2);
    });

    test('carries image metadata for notes', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(keyword: '番茄'),
        now: now,
      );

      expect(hits.firstWhere((hit) => hit.id == 'n2').hasImages, isTrue);
    });
  });

  group('filters', () {
    test('type filter hides the other kind', () {
      final notesOnly = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(type: MemorySearchType.note),
        now: now,
      );
      final plansOnly = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(type: MemorySearchType.plan),
        now: now,
      );

      expect(notesOnly.every((hit) => hit.isNote), isTrue);
      expect(plansOnly.every((hit) => !hit.isNote), isTrue);
      expect(notesOnly.length, 4);
      expect(plansOnly.length, 2);
    });

    test('last 7 days window keeps only recent entries', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(range: MemorySearchRange.last7Days),
        now: now,
      );

      // Window is 2026-10-27..2026-11-02: the note from 10-31 and the plan
      // created on 10-28 both fall inside it, newest first.
      expect(hits.map((hit) => hit.id), <String>['n2', 'p1']);
    });

    test('this year window drops last year and leap-day entries', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: const MemorySearchQuery(range: MemorySearchRange.thisYear),
        now: now,
      );

      final ids = hits.map((hit) => hit.id).toList();
      expect(ids, containsAll(<String>['n1', 'n2', 'p1', 'p2']));
      expect(ids, isNot(contains('n-last-year')));
      expect(ids, isNot(contains('n-leap')));
    });

    test('explicit from/to bounds are inclusive', () {
      final hits = MemorySearch.run(
        notes: notes,
        plans: plans,
        query: MemorySearchQuery(
          from: DateTime(2026, 9, 1),
          to: DateTime(2026, 9, 30),
        ),
        now: now,
      );

      expect(hits.map((hit) => hit.id), <String>['p2']);
    });
  });

  group('onThisDay', () {
    test('groups same month/day memories by years ago', () {
      final groups = MemorySearch.onThisDay(
        notes: notes,
        plans: plans,
        now: now,
      );

      expect(groups, hasLength(1));
      expect(groups.single.yearsAgo, 1);
      expect(groups.single.hits.single.id, 'n-last-year');
    });

    test('skips leap day when the target year has none', () {
      // 2028 is a leap year; look back from 2025 so 2024-02-29 is 1 year ago.
      final groups = MemorySearch.onThisDay(
        notes: notes,
        plans: plans,
        now: DateTime.utc(2025, 2, 28, 6),
      );

      // 2025-02-28 has no memories, and 2024-02-29 is not "Feb 28 last year",
      // so nothing is grouped — the important part is that it does not throw.
      expect(groups, isEmpty);

      final leapGroups = MemorySearch.onThisDay(
        notes: notes,
        plans: plans,
        now: DateTime.utc(2024, 2, 29, 6),
      );
      expect(leapGroups, isEmpty); // no earlier leap-day memory in range
    });
  });

  group('aroundAnniversary', () {
    test('finds memories within the window, including the year wrap', () {
      final newYear = _plan(
        id: 'p-ny',
        title: '跨年看烟花',
        createdAt: DateTime.utc(2025, 12, 31, 14),
      );
      final hits = MemorySearch.aroundAnniversary(
        notes: const [],
        plans: [newYear],
        anniversary: DateTime(2000, 1, 2),
        now: now,
      );

      expect(hits.map((hit) => hit.id), contains('p-ny'));
    });

    test('excludes memories outside the window', () {
      final hits = MemorySearch.aroundAnniversary(
        notes: notes,
        plans: plans,
        anniversary: DateTime(2000, 6, 15),
        now: now,
        windowDays: 3,
      );

      expect(hits, isEmpty);
    });

    test('sorts newest first', () {
      final hits = MemorySearch.aroundAnniversary(
        notes: notes,
        plans: plans,
        anniversary: DateTime(2000, 11, 2),
        now: now,
        windowDays: 7,
      );

      expect(hits.first.date.isAfter(hits.last.date) || hits.length == 1, isTrue);
    });
  });
}
