import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/longterm_models.dart';
import 'package:between_us/features/longterm/annual_report_screen.dart';
import 'package:between_us/features/longterm/festival_screen.dart';
import 'package:between_us/features/longterm/longterm_repository.dart';
import 'package:between_us/features/longterm/memory_export_screen.dart';

class _FakeLongTermRepository implements LongTermRepository {
  AnnualReportData report = AnnualReportData(
    year: 2026,
    notesCount: 3,
    notesCharacters: 120,
    photosCount: 5,
    eventsCount: 2,
    datePlansCount: 1,
    completedWishesCount: 1,
    openWishesCount: 2,
    lettersWrittenCount: 1,
    openedLettersCount: 0,
    anniversaries: [
      ReportAnniversary(
        type: 'relationship_start',
        title: '恋爱纪念日',
        date: DateTime(2026, 10, 20),
      ),
    ],
    months: const {10: 6, 7: 2},
    recentCompletedWishes: const ['一起看雪'],
    latestNote: '今天风很温柔',
    daysTogether: 5,
  );
  List<CoupleFestival> festivals = [
    CoupleFestival(
      title: '圣诞节',
      date: DateTime(2026, 12, 25),
      source: FestivalSource.festival,
      daysUntil: 62,
    ),
  ];
  MemoryExportBundle bundle = MemoryExportBundle(
    schemaVersion: 'v0.3.0',
    generatedAt: DateTime(2026, 10, 24, 8),
    checksumSha256: 'a' * 64,
    payload: const {'notes': []},
  );
  int reportCalls = 0;
  int festivalCalls = 0;
  int exportCalls = 0;
  int? lastYear;

  @override
  Future<AnnualReportData> fetchAnnualReport(
    String coupleSpaceId, {
    int? year,
  }) async {
    reportCalls++;
    lastYear = year;
    return report;
  }

  @override
  Future<List<CoupleFestival>> fetchUpcomingFestivals(
    String coupleSpaceId, {
    int days = 60,
  }) async {
    festivalCalls++;
    return festivals;
  }

  @override
  Future<MemoryExportBundle> exportMemoryBundle(String coupleSpaceId) async {
    exportCalls++;
    return bundle;
  }
}

class _FakeWriter extends MemoryExportWriter {
  int writes = 0;

  @override
  Future<String> write(MemoryExportBundle bundle) async {
    writes++;
    return '/tmp/shuoyueji_memories_test.json';
  }
}

Widget _harness(Widget child) {
  final controller = AppController();
  controller.debugSeedLoadedProfile(userId: 'alice', currentSpaceId: 'space-1');
  return AppScope(
    controller: controller,
    child: MaterialApp(theme: AppTheme.light, home: child),
  );
}

void main() {
  group('long-term models', () {
    test('parses annual report numbers and months', () {
      final report = AnnualReportData.fromJson({
        'year': 2026,
        'notes_count': 4,
        'notes_characters': 200,
        'photos_count': 5,
        'events_count': 2,
        'date_plans_count': 1,
        'completed_wishes_count': 3,
        'open_wishes_count': 2,
        'letters_written_count': 1,
        'opened_letters_count': 1,
        'months': {'10': 6, '7': 2},
        'anniversaries': [
          {
            'type': 'relationship_start',
            'title': '恋爱纪念日',
            'date': '2026-10-20',
          },
        ],
        'recent_completed_wishes': ['一起看雪'],
        'latest_note': '今天风很温柔',
        'first_record_date': '2026-07-31',
        'days_together': 85,
      });
      expect(report.year, 2026);
      expect(report.totalMemories, 4 + 5 + 2 + 3);
      expect(report.months[10], 6);
      expect(report.mostActiveMonth, 10);
      expect(report.daysTogether, 85);
      expect(report.firstRecordDate, DateTime(2026, 7, 31));
      expect(report.anniversaries.single.title, '恋爱纪念日');
      expect(report.recentCompletedWishes.single, '一起看雪');
    });

    test('parses festivals and their source', () {
      final festival = CoupleFestival.fromJson({
        'title': '情人节',
        'date': '2027-02-14',
        'source': 'festival',
        'days_until': 113,
        'ref_id': null,
      });
      expect(festival.date, DateTime(2027, 2, 14));
      expect(festival.source, FestivalSource.festival);
      expect(festival.daysUntil, 113);
      expect(festivalSourceFromWire('birthday'), FestivalSource.birthday);
      expect(festivalSourceFromWire('nope'), FestivalSource.unknown);
    });

    test('export bundle keeps payload and checksum in the file json', () {
      final bundle = MemoryExportBundle.fromJson({
        'schema_version': 'v0.3.0',
        'generated_at': '2026-10-24T08:00:00.000+00:00',
        'checksum_sha256': 'f' * 64,
        'payload': {'notes': [], 'timeline': []},
      });
      final json = bundle.toFileJson();
      expect(json['checksum_sha256'], 'f' * 64);
      expect(json['schema_version'], 'v0.3.0');
      expect((json['payload'] as Map)['timeline'], isEmpty);
    });
  });

  group('memory export writer', () {
    test('writes a readable json file with checksum', () async {
      final directory = await Directory.systemTemp.createTemp('between_us_');
      addTearDown(() => directory.delete(recursive: true));
      final writer = MemoryExportWriter(
        directoryLoader: () async => directory,
        clock: () => DateTime.utc(2026, 10, 24, 8, 30),
      );
      final bundle = MemoryExportBundle(
        schemaVersion: 'v0.3.0',
        generatedAt: DateTime.utc(2026, 10, 24, 8, 30),
        checksumSha256: 'b' * 64,
        payload: const {'notes': []},
      );
      final path = await writer.write(bundle);
      final file = File(path);
      expect(await file.exists(), isTrue);
      final decoded =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect(decoded['checksum_sha256'], 'b' * 64);
      expect(decoded['schema_version'], 'v0.3.0');
    });
  });

  group('annual report screen', () {
    testWidgets('shows real numbers, anniversaries and latest note', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _FakeLongTermRepository();
      await tester.pumpWidget(
        _harness(AnnualReportScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('年度报告'), findsOneWidget);
      expect(find.text('我们的 2026 年'), findsOneWidget);
      expect(find.text('5'), findsWidgets);
      expect(find.text('今天风很温柔'), findsOneWidget);
      expect(find.text('恋爱纪念日'), findsOneWidget);
      expect(find.text('一起看雪'), findsOneWidget);
      expect(repository.lastYear, DateTime.now().year);
    });
  });

  group('festival screen', () {
    testWidgets('lists upcoming days with countdown and source', (
      tester,
    ) async {
      final repository = _FakeLongTermRepository();
      await tester.pumpWidget(_harness(FestivalScreen(repository: repository)));
      await tester.pumpAndSettle();

      expect(find.text('节日惊喜'), findsOneWidget);
      expect(find.text('圣诞节'), findsOneWidget);
      expect(find.text('62 天后'), findsOneWidget);
      expect(find.textContaining('节日'), findsWidgets);
    });
  });

  group('festival blessing', () {
    testWidgets('a festival today shows the blessing card and dialog', (
      tester,
    ) async {
      final repository = _FakeLongTermRepository();
      repository.festivals = [
        CoupleFestival(
          title: '情人节',
          date: DateTime(2026, 10, 24),
          source: FestivalSource.festival,
          daysUntil: 0,
        ),
      ];
      await tester.pumpWidget(_harness(FestivalScreen(repository: repository)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('festival-today-card')), findsOneWidget);
      expect(find.text('今天是 情人节'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('festival-bless-button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('festival-blessing-dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('情人节快乐'), findsWidgets);
    });
  });

  group('memory export screen', () {
    testWidgets('generates a file and shows path and checksum', (tester) async {
      final repository = _FakeLongTermRepository();
      final writer = _FakeWriter();
      await tester.pumpWidget(
        _harness(MemoryExportScreen(repository: repository, writer: writer)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('export-generate-button')));
      await tester.pumpAndSettle();

      expect(repository.exportCalls, 1);
      expect(writer.writes, 1);
      expect(find.text('/tmp/shuoyueji_memories_test.json'), findsOneWidget);
      expect(find.text('a' * 64), findsOneWidget);
    });
  });
}
