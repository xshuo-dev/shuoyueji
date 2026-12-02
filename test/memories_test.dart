import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/models/memory_models.dart';
import 'package:between_us/features/memories/bucket_list_screen.dart';
import 'package:between_us/features/memories/bucket_photo_service.dart';
import 'package:between_us/features/memories/memories_repository.dart';
import 'package:between_us/features/memories/memory_media.dart';
import 'dart:async';
import 'package:between_us/features/memories/memory_timeline_screen.dart';
import 'package:between_us/features/memories/time_letters_screen.dart';

class _FakeMemoriesRepository implements MemoriesRepository {
  List<TimeLetter> letters = const [];
  TimeLetterSummary summary = const TimeLetterSummary(
    sealedIncoming: 0,
    readyIncoming: 0,
    opened: 0,
    sealedMine: 0,
  );
  BucketProgress progress = const BucketProgress(total: 0, completed: 0);
  List<BucketItem> items = const [];
  List<TimelineEntry> timeline = const [];

  int openCalls = 0;
  int bucketFetchCalls = 0;
  int createLetterCalls = 0;
  int updateBucketCalls = 0;
  int createBucketCalls = 0;
  int timelineCalls = 0;
  int? lastYear;
  int? lastMonth;
  bool? lastCompleted;
  String? lastPhotoPath;
  bool lastClearPhoto = false;

  @override
  Future<List<TimeLetter>> fetchLetters(String coupleSpaceId) async => letters;

  @override
  Future<TimeLetterSummary> fetchLetterSummary(String coupleSpaceId) async =>
      summary;

  @override
  Future<TimeLetter> createLetter({
    required String coupleSpaceId,
    required String body,
    required DateTime deliverAt,
    String? title,
  }) async {
    createLetterCalls++;
    return TimeLetter(
      id: 'letter-new',
      authorProfileId: 'alice',
      recipientProfileId: 'bob',
      title: title,
      body: body,
      deliverAt: deliverAt,
      isMine: true,
      sealed: true,
      revision: 1,
    );
  }

  @override
  Future<TimeLetter> openLetter(String letterId) async {
    openCalls++;
    return letters.firstWhere((letter) => letter.id == letterId);
  }

  @override
  Future<bool> deleteLetter(String letterId) async => true;

  @override
  Future<List<BucketItem>> fetchBucketItems(String coupleSpaceId) async {
    bucketFetchCalls++;
    return items;
  }

  @override
  Future<BucketProgress> fetchBucketProgress(String coupleSpaceId) async =>
      progress;

  @override
  Future<BucketItem> createBucketItem({
    required String coupleSpaceId,
    required String title,
    String? note,
  }) async {
    createBucketCalls++;
    return BucketItem(
      id: 'bucket-new',
      title: title,
      note: note,
      createdBy: 'alice',
      sortIndex: items.length + 1,
      revision: 1,
    );
  }

  @override
  Future<BucketItem> updateBucketItem({
    required String itemId,
    required int expectedRevision,
    String? title,
    String? note,
    bool? completed,
    String? photoPath,
    bool clearPhoto = false,
  }) async {
    updateBucketCalls++;
    lastCompleted = completed;
    lastPhotoPath = photoPath;
    lastClearPhoto = clearPhoto;
    final item = items.firstWhere((entry) => entry.id == itemId);
    return BucketItem(
      id: item.id,
      title: title ?? item.title,
      note: note ?? item.note,
      completedAt: completed == true ? DateTime(2026, 10, 24) : null,
      completedBy: completed == true ? 'alice' : null,
      photoPath: photoPath ?? item.photoPath,
      createdBy: item.createdBy,
      sortIndex: item.sortIndex,
      revision: item.revision + 1,
    );
  }

  @override
  Future<bool> deleteBucketItem(String itemId) async => true;

  @override
  Future<List<TimelineEntry>> fetchTimeline(
    String coupleSpaceId, {
    int? year,
    int? month,
  }) async {
    timelineCalls++;
    lastYear = year;
    lastMonth = month;
    return timeline;
  }
}

class _FakeBucketPhotoService implements BucketPhotoService {
  int calls = 0;

  @override
  Future<String?> pickAndUpload({
    required String coupleSpaceId,
    required String userId,
    required String itemId,
  }) async {
    calls++;
    return 'space/alice/b1/0.jpg';
  }
}

class _FakeMediaResolver implements MemoryMediaResolver {
  @override
  Future<List<String>> signedUrls({
    required MemoryMediaBucket bucket,
    required List<String> paths,
  }) async => const <String>[];
}

Widget _harness(Widget child, {String? spaceId = 'space-1'}) {
  final controller = AppController();
  controller.debugSeedLoadedProfile(userId: 'alice', currentSpaceId: spaceId);
  return AppScope(
    controller: controller,
    child: MaterialApp(theme: AppTheme.light, home: child),
  );
}

TimeLetter _letter({
  required String id,
  required bool sealed,
  bool mine = false,
  bool opened = false,
  String? body,
  int days = 10,
}) {
  final now = DateTime.now();
  return TimeLetter(
    id: id,
    authorProfileId: mine ? 'alice' : 'bob',
    recipientProfileId: mine ? 'bob' : 'alice',
    title: '标题 $id',
    body: body ?? '正文内容 $id',
    deliverAt: sealed
        ? now.add(Duration(days: days))
        : now.subtract(const Duration(days: 1)),
    openedAt: opened ? now.subtract(const Duration(hours: 1)) : null,
    isMine: mine,
    sealed: sealed,
    revision: 1,
  );
}

void main() {
  group('memory models', () {
    test('parses a sealed letter without body', () {
      final letter = TimeLetter.fromJson({
        'id': 'letter-1',
        'author_profile_id': 'bob',
        'recipient_profile_id': 'alice',
        'title': null,
        'body': null,
        'deliver_at': '2027-01-01T00:00:00.000+00:00',
        'opened_at': null,
        'is_mine': false,
        'sealed': true,
        'revision': 1,
      });
      expect(letter.sealed, isTrue);
      expect(letter.body, isNull);
      expect(letter.canOpen, isFalse);
    });

    test('parses summary and progress', () {
      final summary = TimeLetterSummary.fromJson({
        'sealed_incoming': 2,
        'ready_incoming': 1,
        'opened': 3,
        'sealed_mine': 4,
      });
      expect(summary.total, 10);
      final progress = BucketProgress.fromJson({'total': 100, 'completed': 25});
      expect(progress.ratio, 0.25);
    });

    test('parses bucket item completion fields', () {
      final item = BucketItem.fromJson({
        'id': 'b1',
        'title': '一起看雪',
        'note': null,
        'completed_at': '2026-10-24T08:00:00.000+00:00',
        'completed_by': 'bob',
        'photo_path': 'space/b1.jpg',
        'created_by': 'alice',
        'sort_index': 3,
        'revision': 2,
      });
      expect(item.isCompleted, isTrue);
      expect(item.completedBy, 'bob');
      expect(item.photoPath, 'space/b1.jpg');
      expect(item.revision, 2);
    });

    test('parses timeline entries and maps kinds', () {
      final entry = TimelineEntry.fromJson({
        'id': 'n1',
        'kind': 'wish_completed',
        'occurred_on': '2026-10-24',
        'title': '一起看雪',
        'subtitle': null,
        'detail': '真的下雪了',
        'image_count': 1,
        'image_paths': ['space/b1.jpg'],
        'ref_table': 'couple_bucket_items',
      });
      expect(entry.kind, TimelineKind.wishCompleted);
      expect(entry.detail, '真的下雪了');
      expect(entry.imagePaths, ['space/b1.jpg']);
      expect(timelineKindFromWire('nope'), TimelineKind.unknown);
    });
  });

  group('memory failure mapping', () {
    test('sealed and conflict errors are classified', () {
      expect(
        memoryFailure(
          const PostgrestException(
            message: 'letter_still_sealed',
            code: 'P0001',
          ),
        ).kind,
        MemoryFailureKind.letterStillSealed,
      );
      expect(
        memoryFailure(
          const PostgrestException(message: 'bucket_conflict', code: 'P0001'),
        ).kind,
        MemoryFailureKind.bucketConflict,
      );
      expect(
        memoryFailure(
          const PostgrestException(message: 'letter_conflict', code: 'P0001'),
        ).kind,
        MemoryFailureKind.letterConflict,
      );
    });

    test('membership, invalid input and unknown are distinct', () {
      expect(
        memoryFailure(
          const PostgrestException(
            message: 'not an active couple member',
            code: '42501',
          ),
        ).kind,
        MemoryFailureKind.notMember,
      );
      expect(
        memoryFailure(
          const PostgrestException(
            message: 'letter_deliver_out_of_window',
            code: '22023',
          ),
        ).kind,
        MemoryFailureKind.invalidInput,
      );
      final unknown = memoryFailure(Exception('socket closed'));
      expect(unknown.kind, MemoryFailureKind.unknown);
      expect(unknown.isRetryable, isTrue);
    });
  });

  group('time letters screen', () {
    testWidgets('shows sealed and ready letters, opens the ready one', (
      tester,
    ) async {
      final repository = _FakeMemoriesRepository();
      repository.letters = [
        _letter(id: 'sealed', sealed: true),
        _letter(id: 'ready', sealed: false, body: '见字如面'),
      ];
      await tester.pumpWidget(
        _harness(TimeLettersScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('时光信箱'), findsOneWidget);
      expect(find.textContaining('天后开启'), findsOneWidget);
      expect(find.text('可以打开了'), findsOneWidget);
      expect(find.text('标题 ready'), findsOneWidget);

      await tester.tap(find.text('可以打开了'));
      await tester.pumpAndSettle();
      expect(repository.openCalls, 1);
      expect(find.text('见字如面'), findsWidgets);
    });

    testWidgets('composing a letter calls the repository', (tester) async {
      final repository = _FakeMemoriesRepository();
      await tester.pumpWidget(
        _harness(TimeLettersScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('letter-compose-fab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('letter-body-field')),
        '写给未来的你',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('letter-save-button')));
      await tester.pumpAndSettle();

      expect(repository.createLetterCalls, 1);
    });
  });

  group('bucket list screen', () {
    testWidgets('renders progress and toggles completion', (tester) async {
      final repository = _FakeMemoriesRepository();
      repository.items = [
        const BucketItem(
          id: 'b1',
          title: '一起看一场雪',
          createdBy: 'alice',
          sortIndex: 1,
          revision: 1,
        ),
      ];
      repository.progress = const BucketProgress(total: 1, completed: 0);
      await tester.pumpWidget(
        _harness(BucketListScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('0 / 1'), findsOneWidget);
      expect(find.text('一起看一场雪'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bucket-check-b1')));
      await tester.pumpAndSettle();
      expect(repository.updateBucketCalls, 1);
      expect(repository.lastCompleted, isTrue);
    });

    testWidgets('attaching a completion photo updates the item', (
      tester,
    ) async {
      final repository = _FakeMemoriesRepository();
      final photoService = _FakeBucketPhotoService();
      repository.items = [
        const BucketItem(
          id: 'b1',
          title: '一起看一场雪',
          createdBy: 'alice',
          sortIndex: 1,
          revision: 2,
        ),
      ];
      repository.progress = const BucketProgress(total: 1, completed: 0);
      await tester.pumpWidget(
        _harness(
          BucketListScreen(
            repository: repository,
            photoService: photoService,
            mediaResolver: _FakeMediaResolver(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('bucket-item-b1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bucket-add-photo-b1')));
      await tester.pumpAndSettle();

      expect(photoService.calls, 1);
      expect(repository.lastPhotoPath, 'space/alice/b1/0.jpg');
      expect(repository.updateBucketCalls, 1);
      expect(find.text('照片已保存'), findsOneWidget);
    });

    testWidgets('realtime change reloads the shared list', (tester) async {
      final repository = _FakeMemoriesRepository();
      repository.items = [
        const BucketItem(
          id: 'b1',
          title: '一起看一场雪',
          createdBy: 'alice',
          sortIndex: 1,
          revision: 1,
        ),
      ];
      repository.progress = const BucketProgress(total: 1, completed: 0);
      final changes = StreamController<void>.broadcast();
      addTearDown(changes.close);
      await tester.pumpWidget(
        _harness(
          BucketListScreen(
            repository: repository,
            mediaResolver: _FakeMediaResolver(),
            changes: changes.stream,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.bucketFetchCalls, 1);

      changes.add(null);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(repository.bucketFetchCalls, 2);
    });

    testWidgets('adds an item from the dialog', (tester) async {
      final repository = _FakeMemoriesRepository();
      await tester.pumpWidget(
        _harness(BucketListScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('bucket-add-fab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('bucket-add-field')),
        '一起去看海',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(repository.createBucketCalls, 1);
    });
  });

  group('timeline screen', () {
    testWidgets('photo entries fall back to a cover-album label', (
      tester,
    ) async {
      final repository = _FakeMemoriesRepository();
      repository.timeline = [
        TimelineEntry(
          id: 'p1',
          kind: TimelineKind.photo,
          occurredOn: DateTime(2026, 10, 24),
          imageCount: 1,
          imagePaths: const ['space/cover-1.jpg'],
          refTable: 'couple_cover_photos',
        ),
      ];
      await tester.pumpWidget(
        _harness(
          MemoryTimelineScreen(
            repository: repository,
            mediaResolver: _FakeMediaResolver(),
            changes: const Stream<void>.empty(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('封面相册照片'), findsOneWidget);
    });

    testWidgets('realtime change reloads the timeline', (tester) async {
      final repository = _FakeMemoriesRepository();
      final changes = StreamController<void>.broadcast();
      addTearDown(changes.close);
      await tester.pumpWidget(
        _harness(
          MemoryTimelineScreen(
            repository: repository,
            mediaResolver: _FakeMediaResolver(),
            changes: changes.stream,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.timelineCalls, 1);

      changes.add(null);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(repository.timelineCalls, 2);
    });

    testWidgets('entry detail shows the signed image strip', (tester) async {
      final repository = _FakeMemoriesRepository();
      repository.timeline = [
        TimelineEntry(
          id: 'n1',
          kind: TimelineKind.note,
          occurredOn: DateTime(2026, 10, 24),
          title: '有照片的随记',
          detail: '今天拍到了晚霞',
          imageCount: 1,
          imagePaths: const ['space/alice/n1/0.jpg'],
          refTable: 'notes',
        ),
      ];
      await tester.pumpWidget(
        _harness(
          MemoryTimelineScreen(
            repository: repository,
            mediaResolver: _FakeMediaResolver(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('timeline-n1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('timeline-images-n1')), findsOneWidget);
      expect(find.text('今天拍到了晚霞'), findsOneWidget);
    });

    testWidgets('renders grouped entries and filters by year', (tester) async {
      final repository = _FakeMemoriesRepository();
      repository.timeline = [
        TimelineEntry(
          id: 'n1',
          kind: TimelineKind.note,
          occurredOn: DateTime(2026, 10, 24),
          title: '今天风很温柔',
          detail: '今天风很温柔，想你了',
          imageCount: 0,
          imagePaths: const [],
          refTable: 'notes',
        ),
        TimelineEntry(
          id: 'a1',
          kind: TimelineKind.anniversary,
          occurredOn: DateTime(2026, 10, 20),
          title: '相识纪念日',
          imageCount: 0,
          imagePaths: const [],
          refTable: 'anniversaries',
        ),
      ];
      await tester.pumpWidget(
        _harness(MemoryTimelineScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('我们的时光轴'), findsOneWidget);
      expect(find.text('2026 年 10 月'), findsOneWidget);
      expect(find.text('今天风很温柔'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('timeline-year-2026')));
      await tester.pumpAndSettle();
      expect(repository.lastYear, 2026);
    });
  });
}
