import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/data_export.dart';
import 'package:between_us/data/export_data_source.dart';
import 'package:between_us/data/export_pager.dart';
import 'package:between_us/data/models/entry_comment.dart';
import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/features/settings/export_flow.dart';

NoteRecord _note({
  required String id,
  String body = '写点什么',
  List<String> images = const [],
  DateTime? authoredAt,
  DateTime? deletedAt,
  String spaceId = 'space-1',
  String authorId = 'user-a',
}) {
  final at = authoredAt ?? DateTime.utc(2026, 10, 1, 9);
  return NoteRecord(
    id: id,
    coupleSpaceId: spaceId,
    authorProfileId: authorId,
    body: body,
    imagePaths: images,
    authoredAt: at,
    authorLocalDate: '2026-10-01',
    createdAt: at,
    updatedAt: at,
    deletedAt: deletedAt,
  );
}

PlanRecord _plan({
  required String id,
  required String title,
  String body = '',
  DateTime? createdAt,
  DateTime? deletedAt,
  String spaceId = 'space-1',
  String authorId = 'user-a',
}) {
  final at = createdAt ?? DateTime.utc(2026, 10, 2, 9);
  return PlanRecord(
    id: id,
    coupleSpaceId: spaceId,
    createdBy: authorId,
    title: title,
    body: body,
    status: 'idea',
    createdAt: at,
    updatedAt: at,
    deletedAt: deletedAt,
  );
}

EntryComment _comment({
  required String id,
  required String body,
  String? parentId,
  DateTime? deletedAt,
}) {
  return EntryComment(
    id: id,
    coupleSpaceId: 'space-1',
    entryType: 'plan',
    entryId: 'plan-1',
    authorProfileId: 'user-a',
    body: body,
    createdAt: DateTime.utc(2026, 10, 3, 9),
    parentCommentId: parentId,
    deletedAt: deletedAt,
  );
}

ExportAnniversary _anniversary({required String id, required String title}) {
  return ExportAnniversary(
    id: id,
    type: 'anniversary',
    title: title,
    date: DateTime(2025, 5, 20),
    isCustom: true,
    createdAt: DateTime.utc(2025, 5, 1),
    updatedAt: DateTime.utc(2025, 5, 2),
  );
}

DailyQuestion _question({
  required String questionId,
  required DateTime date,
  String? myAnswer,
  String? partnerAnswer,
  bool unlocked = false,
}) {
  return DailyQuestion(
    questionDate: date,
    questionId: questionId,
    prompt: '今天有哪个瞬间，让你突然想起了我？',
    myAnswer: myAnswer,
    partnerAnswer: partnerAnswer,
    unlocked: unlocked,
    answeredCount: partnerAnswer == null ? 1 : 2,
  );
}

/// Paged data source that mimics PostgREST `range()` semantics.
class _PagingDataSource implements MemoryExportDataSource {
  _PagingDataSource({
    this.notes = const [],
    this.plans = const [],
    this.comments = const [],
    this.anniversaries = const [],
    this.dailyQa = const [],
    this.attachmentBytes = const {},
    this.pageSize = ExportPager.defaultPageSize,
    this.failNotesAtCall,
  });

  final List<NoteRecord> notes;
  final List<PlanRecord> plans;
  final List<EntryComment> comments;
  final List<ExportAnniversary> anniversaries;
  final List<DailyQuestion> dailyQa;
  final Map<String, List<int>> attachmentBytes;
  final int pageSize;
  final int? failNotesAtCall;

  int notePageCalls = 0;
  int planPageCalls = 0;
  int attachmentCalls = 0;

  ExportPage<T> _slice<T>(List<T> all, int limit, int offset) {
    if (offset >= all.length) {
      return const ExportPage(items: [], hasMore: false);
    }
    final end = (offset + limit) > all.length ? all.length : offset + limit;
    return ExportPage(items: all.sublist(offset, end), hasMore: end < all.length);
  }

  @override
  Future<PagedFetch<NoteRecord>> loadNotes(String spaceId) {
    return ExportPager.fetchAll<NoteRecord>(
      pageSize: pageSize,
      idOf: (note) => note.id,
      fetch: ({required limit, required offset}) async {
        notePageCalls += 1;
        if (failNotesAtCall != null && notePageCalls >= failNotesAtCall!) {
          throw StateError('network down');
        }
        return _slice(notes, limit, offset);
      },
    );
  }

  @override
  Future<PagedFetch<PlanRecord>> loadPlans(String spaceId) {
    return ExportPager.fetchAll<PlanRecord>(
      pageSize: pageSize,
      idOf: (plan) => plan.id,
      fetch: ({required limit, required offset}) async {
        planPageCalls += 1;
        return _slice(plans, limit, offset);
      },
    );
  }

  @override
  Future<PagedFetch<EntryComment>> loadComments(String spaceId) async {
    return PagedFetch<EntryComment>(
      items: List<EntryComment>.unmodifiable(comments),
      pages: 1,
      stop: ExportPagingStop.end,
      duplicates: 0,
    );
  }

  @override
  Future<PagedFetch<ExportAnniversary>> loadAnniversaries(String spaceId) async {
    return PagedFetch<ExportAnniversary>(
      items: List<ExportAnniversary>.unmodifiable(anniversaries),
      pages: 1,
      stop: ExportPagingStop.end,
      duplicates: 0,
    );
  }

  @override
  Future<PagedFetch<DailyQuestion>> loadDailyQa(String spaceId) async {
    return PagedFetch<DailyQuestion>(
      items: List<DailyQuestion>.unmodifiable(dailyQa),
      pages: 1,
      stop: ExportPagingStop.end,
      duplicates: 0,
    );
  }

  @override
  Future<Uint8List?> loadAttachment(String objectPath) async {
    attachmentCalls += 1;
    final bytes = attachmentBytes[objectPath];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }
}

List<NoteRecord> _notes(int count) {
  return List<NoteRecord>.generate(
    count,
    (index) => _note(id: 'note-$index', body: '第 $index 条随记'),
  );
}

void main() {
  group('export builder', () {
    test('counts every kind and skips deleted rows', () {
      final bundle = MemoryExportBuilder.build(
        spaceId: 'space-1',
        exportedAt: DateTime.utc(2026, 11, 2, 12),
        notes: [
          _note(id: 'n1'),
          _note(id: 'n2', deletedAt: DateTime.utc(2026, 10, 5)),
        ],
        plans: [
          _plan(id: 'p1', title: '去看海'),
          _plan(id: 'p2', title: '旧的', deletedAt: DateTime.utc(2026, 10, 5)),
        ],
        comments: [
          _comment(id: 'c1', body: '好耶'),
          _comment(id: 'c2', body: '[deleted]', deletedAt: DateTime.utc(2026, 10, 4)),
        ],
        anniversaries: [_anniversary(id: 'a1', title: '在一起')],
        dailyQa: [
          _question(
            questionId: 'q1',
            date: DateTime(2026, 10, 26),
            myAnswer: '想起你笑',
          ),
        ],
      );

      expect(bundle.noteCount, 1);
      expect(bundle.planCount, 1);
      expect(bundle.commentCount, 1);
      expect(bundle.anniversaryCount, 1);
      expect(bundle.dailyQaCount, 1);
      expect(bundle.countsByKind.keys, containsAll(kExportKinds));
    });

    test('keeps reply relations and image references', () {
      final bundle = MemoryExportBuilder.build(
        spaceId: 'space-1',
        exportedAt: DateTime.utc(2026, 11, 2, 12),
        notes: [
          _note(id: 'n1', images: ['space-1/a.jpg', 'space-1/b.jpg']),
          _note(id: 'n2', images: ['space-1/b.jpg']),
        ],
        comments: [_comment(id: 'c2', body: '回复', parentId: 'c1')],
      );

      expect(bundle.imageReferenceCount, 2, reason: 'unique paths only');
      final entries = (jsonDecode(bundle.entriesJson) as List).cast<Map>();
      final reply = entries.firstWhere((entry) => entry['id'] == 'c2');
      expect(reply['parent_comment_id'], 'c1');
      expect(entries.map((entry) => entry['kind']), contains('note'));
      expect(bundle.entriesJson, isNot(contains('https://')));
    });

    test('never writes a locked partner answer', () {
      final bundle = MemoryExportBuilder.build(
        spaceId: 'space-1',
        exportedAt: DateTime.utc(2026, 11, 2, 12),
        dailyQa: [
          _question(
            questionId: 'q1',
            date: DateTime(2026, 10, 26),
            myAnswer: '我的答案',
            partnerAnswer: '对方答案',
            unlocked: false,
          ),
          _question(
            questionId: 'q2',
            date: DateTime(2026, 10, 25),
            myAnswer: '我的答案',
            partnerAnswer: '对方答案',
            unlocked: true,
          ),
        ],
      );

      final entries = (jsonDecode(bundle.entriesJson) as List).cast<Map>();
      final locked = entries.firstWhere(
        (entry) => (entry['question_date'] as String).endsWith('10-26'),
      );
      final unlocked = entries.firstWhere(
        (entry) => (entry['question_date'] as String).endsWith('10-25'),
      );
      expect(locked['unlocked'], isFalse);
      expect(locked.containsKey('partner_answer'), isFalse);
      expect(unlocked['unlocked'], isTrue);
      expect(unlocked['partner_answer'], '对方答案');
    });

    test('sorts newest first and emits valid JSON', () {
      final bundle = MemoryExportBuilder.build(
        spaceId: 'space-1',
        exportedAt: DateTime.utc(2026, 11, 2, 12),
        notes: [
          _note(id: 'old', authoredAt: DateTime.utc(2026, 9, 1)),
          _note(id: 'new', authoredAt: DateTime.utc(2026, 10, 20)),
        ],
      );
      final entries = (jsonDecode(bundle.entriesJson) as List).cast<Map>();
      expect(entries.first['id'], 'new');
      expect(entries.last['id'], 'old');
    });
  });

  group('export writer', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('export-v2-test');
    });

    tearDown(() async {
      if (root.existsSync()) {
        await root.delete(recursive: true);
      }
    });

    test('writes entries, real image bytes and a sha256 manifest', () async {
      final dataSource = _PagingDataSource(
        notes: [_note(id: 'n1', images: ['space-1/a.jpg'])],
        attachmentBytes: {
          'space-1/a.jpg': utf8.encode('fake-jpeg-bytes'),
        },
      );
      final flow = MemoryExportFlow(
        dataSource: dataSource,
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final outcome = await flow.run(spaceId: 'space-1');

      expect(outcome.isSuccess, isTrue, reason: outcome.error);
      expect(outcome.isComplete, isTrue, reason: outcome.problems.join(','));
      final result = outcome.result!;
      expect(result.attachments, hasLength(1));
      expect(result.completeness.complete, isTrue);

      final entriesFile = File(result.entriesPath);
      final entriesText = await entriesFile.readAsString();
      expect(
        sha256.convert(utf8.encode(entriesText)).toString(),
        result.entriesSha256,
      );

      final manifest =
          jsonDecode(await File(result.manifestPath).readAsString())
              as Map<String, dynamic>;
      expect(manifest['format_version'], '2.0');
      expect(manifest['checksum_algorithm'], 'sha256');
      expect(manifest['counts']['note'], 1);
      expect((manifest['completeness'] as Map)['complete'], isTrue);
      // The manifest describes the payload it ships with (entries + attachment);
      // it cannot hash itself, so its own digest lives in `result.files`.
      expect((manifest['files'] as List), hasLength(2));
      expect(result.files, hasLength(3));
      expect(result.files.last.path, 'manifest.json');
      expect(
        manifest['checksum']['entries.json'],
        result.entriesSha256,
      );

      final attachment = result.attachments.single;
      final attachmentFile = File(
        '${result.directory}${Platform.pathSeparator}${attachment.file}',
      );
      expect(attachmentFile.existsSync(), isTrue);
      expect(await attachmentFile.readAsBytes(), utf8.encode('fake-jpeg-bytes'));
      expect(attachment.sha256, hasLength(64));
      expect(manifest['attachments'], hasLength(1));
    });

    test('reports a missing attachment and refuses to call it complete', () async {
      final flow = MemoryExportFlow(
        dataSource: _PagingDataSource(
          notes: [_note(id: 'n1', images: ['space-1/gone.jpg'])],
        ),
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final outcome = await flow.run(spaceId: 'space-1');

      expect(outcome.isSuccess, isTrue);
      expect(outcome.isComplete, isFalse);
      expect(outcome.problems, contains('attachments:missing:1'));
      final manifest =
          jsonDecode(await File(outcome.result!.manifestPath).readAsString())
              as Map<String, dynamic>;
      expect((manifest['completeness'] as Map)['complete'], isFalse);
      expect(
        (manifest['completeness'] as Map)['missing_attachments'],
        ['space-1/gone.jpg'],
      );
    });
  });

  group('export paging', () {
    Future<ExportOutcome> runWith(int count) async {
      final root = await Directory.systemTemp.createTemp('export-page-test');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final dataSource = _PagingDataSource(notes: _notes(count));
      final flow = MemoryExportFlow(
        dataSource: dataSource,
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );
      final outcome = await flow.run(spaceId: 'space-1');
      expect(dataSource.notePageCalls, greaterThan(1));
      return outcome;
    }

    test('exports 250 notes without truncating at 200', () async {
      final outcome = await runWith(250);
      expect(outcome.isSuccess, isTrue, reason: outcome.error);
      expect(outcome.bundle!.noteCount, 250);
      expect(outcome.result!.completeness.pageCounts['notes'], 2);
      expect(outcome.isComplete, isTrue);
    });

    test('exports 500 notes', () async {
      final outcome = await runWith(500);
      expect(outcome.bundle!.noteCount, 500);
      expect(outcome.result!.completeness.pageCounts['notes'], 3);
      expect(outcome.isComplete, isTrue);
    });

    test('exports 1001 notes', () async {
      final outcome = await runWith(1001);
      expect(outcome.bundle!.noteCount, 1001);
      expect(outcome.result!.completeness.pageCounts['notes'], 6);
      expect(outcome.isComplete, isTrue);
      final manifest =
          jsonDecode(await File(outcome.result!.manifestPath).readAsString())
              as Map<String, dynamic>;
      expect(manifest['counts']['note'], 1001);
    });

    test('a mid-way failure is reported, never silently complete', () async {
      final root = await Directory.systemTemp.createTemp('export-fail-test');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final flow = MemoryExportFlow(
        dataSource: _PagingDataSource(
          notes: _notes(500),
          failNotesAtCall: 2,
        ),
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final outcome = await flow.run(spaceId: 'space-1');

      expect(outcome.isSuccess, isTrue);
      expect(outcome.isComplete, isFalse);
      expect(outcome.problems, contains('notes:failure'));
      final manifest =
          jsonDecode(await File(outcome.result!.manifestPath).readAsString())
              as Map<String, dynamic>;
      expect((manifest['completeness'] as Map)['complete'], isFalse);
      expect(
        (manifest['completeness'] as Map)['problems'],
        contains('notes:failure'),
      );
      expect(manifest['counts']['note'], 200, reason: 'first page only');
    });

    test('duplicate ids are exported once and counted', () async {
      final root = await Directory.systemTemp.createTemp('export-dup-test');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final duplicated = [
        _note(id: 'n1'),
        _note(id: 'n1'),
        _note(id: 'n2'),
      ];
      final flow = MemoryExportFlow(
        dataSource: _PagingDataSource(notes: duplicated),
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final outcome = await flow.run(spaceId: 'space-1');

      expect(outcome.bundle!.noteCount, 2);
      expect(outcome.result!.completeness.duplicateCounts['notes'], 1);
      expect(outcome.isComplete, isTrue);
    });
  });

  group('export coverage', () {
    test('carries comments, anniversaries and daily questions', () async {
      final root = await Directory.systemTemp.createTemp('export-cover-test');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final flow = MemoryExportFlow(
        dataSource: _PagingDataSource(
          notes: [_note(id: 'n1')],
          comments: [_comment(id: 'c1', body: '好耶')],
          anniversaries: [_anniversary(id: 'a1', title: '在一起')],
          dailyQa: [
            _question(
              questionId: 'q1',
              date: DateTime(2026, 10, 26),
              myAnswer: '我的答案',
            ),
          ],
        ),
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final outcome = await flow.run(spaceId: 'space-1');

      expect(outcome.isComplete, isTrue, reason: outcome.problems.join(','));
      final kinds = outcome.bundle!.countsByKind;
      expect(kinds['comment'], 1);
      expect(kinds['anniversary'], 1);
      expect(kinds['daily_qa'], 1);
      final manifest =
          jsonDecode(await File(outcome.result!.manifestPath).readAsString())
              as Map<String, dynamic>;
      expect(manifest['counts']['comment'], 1);
      expect(manifest['counts']['anniversary'], 1);
      expect(manifest['counts']['daily_qa'], 1);
    });

    test('page size is configurable without dropping rows', () async {
      final root = await Directory.systemTemp.createTemp('export-pagesize-test');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      final dataSource = _PagingDataSource(notes: _notes(250), pageSize: 50);
      final flow = MemoryExportFlow(
        dataSource: dataSource,
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final outcome = await flow.run(spaceId: 'space-1');

      expect(outcome.bundle!.noteCount, 250);
      // 250 / 50 = exactly five full pages; the last page already reports
      // hasMore: false, so no extra empty round-trip is needed.
      expect(dataSource.notePageCalls, 5);
      expect(outcome.result!.completeness.pageCounts['notes'], 5);
      expect(outcome.isComplete, isTrue);
    });
  });

  group('export flow guards', () {
    test('checksums are stable for identical payloads', () async {
      final root = await Directory.systemTemp.createTemp('export-sha-test');
      addTearDown(() async {
        if (root.existsSync()) await root.delete(recursive: true);
      });
      MemoryExportFlow build() => MemoryExportFlow(
        dataSource: _PagingDataSource(
          notes: [_note(id: 'n1')],
          plans: [_plan(id: 'p1', title: 't')],
        ),
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );

      final first = await build().run(spaceId: 'space-1');
      final second = await build().run(spaceId: 'space-1');
      expect(first.result!.entriesSha256, second.result!.entriesSha256);
      expect(first.result!.entriesSha256, hasLength(64));
    });

    test('missing space fails instead of throwing', () async {
      final flow = MemoryExportFlow(dataSource: _PagingDataSource());
      final outcome = await flow.run(spaceId: '');
      expect(outcome.isSuccess, isFalse);
      expect(outcome.error, 'missing_couple_space');
    });

    test('writes a restorable sample export for offline verification', () async {
      final target = Platform.environment['EXPORT_SAMPLE_DIR'];
      if (target == null || target.isEmpty) {
        markTestSkipped('EXPORT_SAMPLE_DIR not set');
        return;
      }
      final root = Directory(target);
      await root.create(recursive: true);

      // The isolated restore check needs a space, two members and a question
      // bank row that really exist in the test database. All are injectable so
      // the sample stays reproducible outside this repo.
      final sampleSpace =
          Platform.environment['EXPORT_SAMPLE_SPACE'] ?? 'space-1';
      final sampleAuthor =
          Platform.environment['EXPORT_SAMPLE_AUTHOR'] ?? 'user-a';
      final samplePartner =
          Platform.environment['EXPORT_SAMPLE_PARTNER'] ?? 'user-b';
      final sampleQuestion =
          Platform.environment['EXPORT_SAMPLE_QUESTION'] ?? 'question-1';

      // Real, decodable JPEG/PNG files (checked into test/fixtures) so the
      // restore pass can prove attachment bytes survive the round trip.
      final jpg = await File(
        'test/fixtures/export_images/couple-sunset.jpg',
      ).readAsBytes();
      final png = await File(
        'test/fixtures/export_images/couple-ornament.png',
      ).readAsBytes();
      expect(jpg.length, greaterThan(1000));
      expect(png.length, greaterThan(1000));

      const planId = 'aaaaaaaa-0000-4000-8000-000000000003';
      const rootCommentId = 'aaaaaaaa-0000-4000-8000-000000000004';
      final jpgPath = '$sampleSpace/notes/couple-sunset.jpg';
      final pngPath = '$sampleSpace/notes/couple-ornament.png';

      final flow = MemoryExportFlow(
        dataSource: _PagingDataSource(
          notes: [
            _note(
              id: 'aaaaaaaa-0000-4000-8000-000000000001',
              body: '今天傍晚的光很好看',
              images: [jpgPath, pngPath],
              spaceId: sampleSpace,
              authorId: sampleAuthor,
            ),
            _note(
              id: 'aaaaaaaa-0000-4000-8000-000000000002',
              body: '海边的一天',
              spaceId: sampleSpace,
              authorId: samplePartner,
            ),
          ],
          plans: [
            _plan(
              id: planId,
              title: '去看海',
              body: '等天气暖一点',
              spaceId: sampleSpace,
              authorId: sampleAuthor,
            ),
          ],
          comments: [
            EntryComment(
              id: rootCommentId,
              coupleSpaceId: sampleSpace,
              entryType: 'plan',
              entryId: planId,
              authorProfileId: samplePartner,
              body: '这个计划我喜欢',
              createdAt: DateTime.utc(2026, 10, 2, 10),
            ),
            EntryComment(
              id: 'aaaaaaaa-0000-4000-8000-000000000014',
              coupleSpaceId: sampleSpace,
              entryType: 'plan',
              entryId: planId,
              authorProfileId: sampleAuthor,
              body: '那我订车票',
              createdAt: DateTime.utc(2026, 10, 2, 11),
              parentCommentId: rootCommentId,
              replyToProfileId: samplePartner,
            ),
          ],
          anniversaries: [
            ExportAnniversary(
              id: 'aaaaaaaa-0000-4000-8000-000000000005',
              type: 'custom',
              title: '我们的纪念日',
              date: DateTime(2025, 5, 20),
              isCustom: true,
              createdAt: DateTime.utc(2025, 5, 1),
              updatedAt: DateTime.utc(2025, 5, 2),
            ),
          ],
          dailyQa: [
            DailyQuestion(
              questionDate: DateTime(2026, 10, 30),
              questionId: sampleQuestion,
              prompt: '今天有哪个瞬间，让你突然想起了我？',
              myAnswer: '今天也很喜欢你',
              unlocked: false,
              answeredCount: 1,
            ),
          ],
          attachmentBytes: {jpgPath: jpg, pngPath: png},
        ),
        clock: () => DateTime.utc(2026, 11, 2, 12, 30),
        root: root,
      );
      final outcome = await flow.run(
        spaceId: sampleSpace,
        selfProfileId: sampleAuthor,
      );
      expect(outcome.isSuccess, isTrue, reason: outcome.error);
      expect(outcome.isComplete, isTrue, reason: outcome.problems.join(','));
      expect(outcome.bundle!.countsByKind['note'], 2);
      expect(outcome.bundle!.countsByKind['comment'], 2);
      expect(outcome.result!.attachments.length, 2);

      // The daily answer must carry its owner, otherwise the isolated restore
      // cannot insert it into couple_daily_answers (author_profile_id is
      // NOT NULL).
      final written = (jsonDecode(
                File(outcome.result!.entriesPath).readAsStringSync(),
              )
              as List<Object?>)
          .cast<Map<String, dynamic>>();
      final dailyQaEntry = written.firstWhere(
        (entry) => entry['kind'] == 'daily_qa',
      );
      expect(dailyQaEntry['author_profile_id'], sampleAuthor);

      // ignore: avoid_print
      print('EXPORT_SAMPLE=${outcome.result!.directory}');
      expect(File(outcome.result!.manifestPath).existsSync(), isTrue);
    });
  });
}
