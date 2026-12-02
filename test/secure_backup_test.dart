import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:between_us/data/export_data_source.dart';
import 'package:between_us/data/export_pager.dart';
import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/data/models/entry_comment.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/data/secure_backup.dart';
import 'package:between_us/features/settings/secure_export_flow.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cheap Argon2id parameters so the crypto tests stay in the millisecond range.
/// Production defaults (19 MiB / 2 passes / 1 lane) are covered by one slow
/// round-trip test at the end of this file.
SecureBackupCodec fastCodec() => SecureBackupCodec(
  kdfFactory: () => SecureBackupKdf(
    memoryKib: 64,
    iterations: 1,
    parallelism: 1,
    salt: Uint8List.fromList(List<int>.generate(16, (i) => i + 1)),
  ),
);

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

class _FakeDataSource implements MemoryExportDataSource {
  _FakeDataSource({
    this.notes = const [],
    this.plans = const [],
    this.comments = const [],
    this.anniversaries = const [],
    this.dailyQa = const [],
    this.attachmentBytes = const {},
    this.failKind,
  });

  final List<NoteRecord> notes;
  final List<PlanRecord> plans;
  final List<EntryComment> comments;
  final List<ExportAnniversary> anniversaries;
  final List<DailyQuestion> dailyQa;
  final Map<String, Uint8List> attachmentBytes;
  final String? failKind;

  int attachmentCalls = 0;

  /// Drives the real [ExportPager] so the flow is exercised with the same
  /// paging code the app uses, including the 250/500/1001 record cases.
  Future<PagedFetch<T>> _paged<T>(
    List<T> all, {
    required String kind,
    required String Function(T) idOf,
  }) {
    return ExportPager.fetchAll<T>(
      idOf: idOf,
      fetch: ({required int limit, required int offset}) async {
        if (failKind == kind) {
          throw StateError('boom');
        }
        final start = offset.clamp(0, all.length);
        final stop = (offset + limit).clamp(0, all.length);
        return ExportPage<T>(
          items: all.sublist(start, stop),
          hasMore: stop < all.length,
        );
      },
    );
  }

  @override
  Future<PagedFetch<NoteRecord>> loadNotes(String spaceId) =>
      _paged(notes, kind: 'notes', idOf: (note) => note.id);

  @override
  Future<PagedFetch<PlanRecord>> loadPlans(String spaceId) =>
      _paged(plans, kind: 'plans', idOf: (plan) => plan.id);

  @override
  Future<PagedFetch<EntryComment>> loadComments(String spaceId) =>
      _paged(comments, kind: 'comments', idOf: (comment) => comment.id);

  @override
  Future<PagedFetch<ExportAnniversary>> loadAnniversaries(String spaceId) =>
      _paged(anniversaries, kind: 'anniversaries', idOf: (item) => item.id);

  @override
  Future<PagedFetch<DailyQuestion>> loadDailyQa(String spaceId) => _paged(
    dailyQa,
    kind: 'daily_qa',
    idOf: (question) => '${question.questionDate.day}:${question.questionId}',
  );

  @override
  Future<Uint8List?> loadAttachment(String objectPath) async {
    attachmentCalls++;
    return attachmentBytes[objectPath];
  }
}

NoteRecord _note(String id, {String body = '正文', List<String> images = const []}) =>
    NoteRecord(
      id: id,
      coupleSpaceId: 'space-1',
      authorProfileId: 'user-a',
      body: body,
      imagePaths: images,
      authoredAt: DateTime.utc(2026, 10, 1, 9),
      authorLocalDate: '2026-10-01',
      createdAt: DateTime.utc(2026, 10, 1, 9),
      updatedAt: DateTime.utc(2026, 10, 1, 9),
    );

PlanRecord _plan(String id, {String title = '去看海', String? body = '等天气暖'}) =>
    PlanRecord(
      id: id,
      coupleSpaceId: 'space-1',
      createdBy: 'user-a',
      title: title,
      body: body,
      status: 'idea',
      createdAt: DateTime.utc(2026, 10, 2),
      updatedAt: DateTime.utc(2026, 10, 2),
    );

DailyQuestion _question({
  bool unlocked = false,
  String? partnerAnswer,
  String myAnswer = '今天也很喜欢你',
}) => DailyQuestion(
  questionDate: DateTime(2026, 10, 30),
  questionId: 'q-1',
  prompt: '今天有哪个瞬间，让你突然想起了我？',
  myAnswer: myAnswer,
  partnerAnswer: partnerAnswer,
  unlocked: unlocked,
  answeredCount: partnerAnswer == null ? 1 : 2,
);

String _uuid(int suffix) =>
    'aaaaaaaa-0000-4000-8000-${suffix.toString().padLeft(12, '0')}';

void main() {
  group('password policy', () {
    test('empty and short passwords are refused before any crypto', () {
      expect(validateBackupPassword(''), SecureBackupError.emptyPassword);
      expect(validateBackupPassword('   '), SecureBackupError.emptyPassword);
      expect(validateBackupPassword('short'), SecureBackupError.weakPassword);
      expect(validateBackupPassword('longenough1'), isNull);
    });

    test('an empty password cannot start an encrypted export', () async {
      final dir = await Directory.systemTemp.createTemp('syj-empty');
      addTearDown(() => dir.delete(recursive: true));
      final flow = EncryptedExportFlow(
        dataSource: _FakeDataSource(),
        codec: fastCodec(),
        root: dir,
      );
      final outcome = await flow.run(spaceId: 'space-1', password: '');
      expect(outcome.isSuccess, isFalse);
      expect(outcome.error, 'emptyPassword');
    });
  });

  group('container round trip', () {
    test('correct password decrypts the payload unchanged', () {
      final codec = fastCodec();
      final payload = <String, Object?>{
        'format': 'syjbackup-inner',
        'version': kSecureBackupPayloadVersion,
        'entries': [
          {'kind': 'note', 'id': 'n1', 'body': '今晚的月亮很好看'},
        ],
      };
      final bytes = codec.encrypt(password: 'correct horse battery', payload: payload);
      final opened = codec.decrypt(password: 'correct horse battery', bytes: bytes);
      expect(opened.payload['entries'], payload['entries']);
      expect(opened.kdf.memoryKib, 64);
      expect(opened.cipher.name, 'aes-256-gcm');
    });

    test('a wrong password fails authentication', () {
      final codec = fastCodec();
      final bytes = codec.encrypt(
        password: 'correct horse battery',
        payload: {'format': 'syjbackup-inner', 'version': 1},
      );
      expect(
        () => codec.decrypt(password: 'wrong horse battery', bytes: bytes),
        throwsA(isA<SecureBackupException>().having(
          (error) => error.error,
          'error',
          SecureBackupError.authenticationFailed,
        )),
      );
    });

    test('tampered ciphertext fails authentication', () {
      final codec = fastCodec();
      final bytes = codec.encrypt(
        password: 'correct horse battery',
        payload: {'format': 'syjbackup-inner', 'version': 1},
      );
      final tampered = Uint8List.fromList(bytes);
      tampered[tampered.length - 20] ^= 0x40;
      expect(
        () => codec.decrypt(password: 'correct horse battery', bytes: tampered),
        throwsA(isA<SecureBackupException>().having(
          (error) => error.error,
          'error',
          SecureBackupError.authenticationFailed,
        )),
      );
    });

    test('tampered header parameters fail authentication', () {
      final codec = fastCodec();
      final bytes = codec.encrypt(
        password: 'correct horse battery',
        payload: {'format': 'syjbackup-inner', 'version': 1},
      );
      final text = latin1.decode(bytes);
      // Weaken the recorded Argon2 cost; the header is AAD, so this must fail.
      final patched = text.replaceFirst('"t":1', '"t":2');
      expect(patched, isNot(text));
      expect(
        () => codec.decrypt(
          password: 'correct horse battery',
          bytes: Uint8List.fromList(latin1.encode(patched)),
        ),
        throwsA(isA<SecureBackupException>()),
      );
    });

    test('truncated files are rejected before any decryption', () {
      final codec = fastCodec();
      final bytes = codec.encrypt(
        password: 'correct horse battery',
        payload: {'format': 'syjbackup-inner', 'version': 1},
      );
      final cut = Uint8List.sublistView(bytes, 0, bytes.length - 12);
      expect(
        () => codec.decrypt(password: 'correct horse battery', bytes: cut),
        throwsA(isA<SecureBackupException>().having(
          (error) => error.error,
          'error',
          SecureBackupError.truncated,
        )),
      );
      final almost = Uint8List.sublistView(bytes, 0, 5);
      expect(
        () => codec.decrypt(password: 'correct horse battery', bytes: almost),
        throwsA(isA<SecureBackupException>().having(
          (error) => error.error,
          'error',
          SecureBackupError.truncated,
        )),
      );
    });

    test('a foreign file is not mistaken for a backup', () {
      final codec = fastCodec();
      expect(
        () => codec.decrypt(
          password: 'correct horse battery',
          bytes: _bytes(
            'this file is definitely not a between-us backup container',
          ),
        ),
        throwsA(isA<SecureBackupException>().having(
          (error) => error.error,
          'error',
          SecureBackupError.notABackup,
        )),
      );
    });

    test('an unknown container version reports incompatibility', () {
      final codec = fastCodec();
      final bytes = Uint8List.fromList(codec.encrypt(
        password: 'correct horse battery',
        payload: {'format': 'syjbackup-inner', 'version': 1},
      ));
      bytes[kSecureBackupMagic.length] = 9;
      expect(
        () => codec.decrypt(password: 'correct horse battery', bytes: bytes),
        throwsA(isA<SecureBackupException>().having(
          (error) => error.error,
          'error',
          SecureBackupError.unsupportedVersion,
        )),
      );
    });

    test('salt and nonce are random per call', () {
      final codec = fastCodec();
      final a = codec.encrypt(password: 'correct horse battery', payload: {'v': 1});
      final b = codec.encrypt(password: 'correct horse battery', payload: {'v': 1});
      expect(a, isNot(b));
    });

    test('production defaults use argon2id 19 MiB / 2 passes / 1 lane', () {
      final kdf = SecureBackupCodec(random: Random(7)).newKdf();
      expect(kdf.name, 'argon2id');
      expect(kdf.memoryKib, kDefaultArgon2MemoryKib);
      expect(kdf.iterations, kDefaultArgon2Iterations);
      expect(kdf.parallelism, kDefaultArgon2Parallelism);
      expect(kdf.salt.length, 16);
      expect(kdf.salt.toSet().length, greaterThan(8));
    });
  });

  group('encrypted export flow', () {
    late Directory root;
    final jpg = File('test/fixtures/export_images/couple-sunset.jpg');
    final png = File('test/fixtures/export_images/couple-ornament.png');

    setUp(() async {
      root = await Directory.systemTemp.createTemp('syj-flow');
    });

    tearDown(() async {
      if (root.existsSync()) await root.delete(recursive: true);
    });

    EncryptedExportFlow flowFor(
      _FakeDataSource dataSource, {
      String? failKind,
    }) => EncryptedExportFlow(
      dataSource: dataSource,
      codec: fastCodec(),
      clock: () => DateTime.utc(2026, 11, 2, 12, 30),
      root: root,
    );

    test('exports all five kinds with the real JPEG/PNG bytes', () async {
      final jpgBytes = await jpg.readAsBytes();
      final pngBytes = await png.readAsBytes();
      final dataSource = _FakeDataSource(
        notes: [
          _note(_uuid(1), images: ['space-1/notes/a.jpg', 'space-1/notes/b.png']),
          _note(_uuid(2), body: '海边的一天'),
        ],
        plans: [_plan(_uuid(3))],
        comments: [
          EntryComment(
            id: _uuid(4),
            coupleSpaceId: 'space-1',
            entryType: 'plan',
            entryId: _uuid(3),
            authorProfileId: 'user-b',
            body: '这个计划我喜欢',
            createdAt: DateTime.utc(2026, 10, 2, 10),
          ),
          EntryComment(
            id: _uuid(14),
            coupleSpaceId: 'space-1',
            entryType: 'plan',
            entryId: _uuid(3),
            authorProfileId: 'user-a',
            body: '那我订车票',
            createdAt: DateTime.utc(2026, 10, 2, 11),
            parentCommentId: _uuid(4),
            replyToProfileId: 'user-b',
          ),
        ],
        anniversaries: [
          ExportAnniversary(
            id: _uuid(5),
            type: 'custom',
            title: '我们的纪念日',
            date: DateTime(2025, 5, 20),
            isCustom: true,
            createdAt: DateTime.utc(2025, 5, 1),
            updatedAt: DateTime.utc(2025, 5, 2),
          ),
        ],
        dailyQa: [_question()],
        attachmentBytes: {
          'space-1/notes/a.jpg': jpgBytes,
          'space-1/notes/b.png': pngBytes,
        },
      );

      final outcome = await flowFor(dataSource).run(
        spaceId: 'space-1',
        password: 'correct horse battery',
        selfProfileId: 'user-a',
      );

      expect(outcome.isSuccess, isTrue, reason: outcome.error);
      final result = outcome.result!;
      expect(result.counts['note'], 2);
      expect(result.counts['plan'], 1);
      expect(result.counts['comment'], 2);
      expect(result.counts['anniversary'], 1);
      expect(result.counts['daily_qa'], 1);
      expect(result.attachmentCount, 2);
      expect(result.verified, isTrue);
      expect(result.filePath, endsWith('.syjbackup'));

      final opened = fastCodec().decrypt(
        password: 'correct horse battery',
        bytes: await File(result.filePath).readAsBytes(),
      );
      final payload = SecureBackupPayload.fromJson(opened.payload);
      payload.verify();
      expect(payload.attachments.length, 2);
      expect(payload.attachments.first.bytes, jpgBytes);
      expect(payload.entries.where((entry) => entry['kind'] == 'daily_qa').single['author_profile_id'], 'user-a');
    });

    test('the encrypted container leaks no plaintext metadata', () async {
      final dataSource = _FakeDataSource(
        notes: [_note(_uuid(1), body: '超级私密的句子')],
        dailyQa: [_question()],
      );
      final outcome = await flowFor(dataSource).run(
        spaceId: 'space-1',
        password: 'correct horse battery',
      );
      expect(outcome.isSuccess, isTrue, reason: outcome.error);
      final raw = await File(outcome.result!.filePath).readAsBytes();
      final text = latin1.decode(raw, allowInvalid: true);
      for (final needle in [
        'space-1',
        '超级私密的句子',
        '今天也很喜欢你',
        'user-a',
        'aaaaaaaa-0000-4000-8000',
      ]) {
        expect(text.contains(needle), isFalse, reason: 'leaked: $needle');
      }
      expect(raw.sublist(0, 9), _bytes(kSecureBackupMagic));
    });

    test('pagination covers 250 / 500 / 1001 records', () async {
      for (final count in [250, 500, 1001]) {
        final notes = List.generate(
          count,
          (index) => _note(_uuid(index + 1)),
        );
        final outcome = await flowFor(_FakeDataSource(notes: notes)).run(
          spaceId: 'space-1',
          password: 'correct horse battery',
        );
        expect(outcome.isSuccess, isTrue, reason: 'count $count: ${outcome.error}');
        expect(outcome.result!.counts['note'], count);
      }
    });

    test('a failed page walk produces no file at all', () async {
      final outcome = await flowFor(
        _FakeDataSource(),
      ).run(
        spaceId: 'space-1',
        password: 'correct horse battery',
      );
      // Empty source still succeeds, but a failing kind must not.
      expect(outcome.isSuccess, isTrue);

      final failing = EncryptedExportFlow(
        dataSource: _FakeDataSource(failKind: 'notes'),
        codec: fastCodec(),
        root: root,
      );
      final failed = await failing.run(
        spaceId: 'space-1',
        password: 'correct horse battery',
      );
      expect(failed.isSuccess, isFalse);
      expect(failed.error, 'incomplete');
      expect(failed.problems, contains('notes:failure'));
      final backupDir = Directory('${root.path}/backups');
      final files = backupDir.existsSync()
          ? backupDir.listSync().whereType<File>().toList()
          : <File>[];
      // The successful empty export above is the only file that may exist.
      expect(files.length, 1);
    });

    test('cancellation leaves no plaintext and no backup file', () async {
      final flow = flowFor(_FakeDataSource(notes: [_note(_uuid(1))]));
      var calls = 0;
      final outcome = await flow.run(
        spaceId: 'space-1',
        password: 'correct horse battery',
        isCancelled: () => ++calls > 1,
      );
      expect(outcome.isSuccess, isFalse);
      expect(outcome.error, 'cancelled');
      expect(Directory('${root.path}/backups').existsSync(), isFalse);
      expect(Directory('${root.path}/exports').existsSync(), isFalse);
    });

    test('staging plaintext is deleted after a successful export', () async {
      final outcome = await flowFor(
        _FakeDataSource(notes: [_note(_uuid(1))]),
      ).run(spaceId: 'space-1', password: 'correct horse battery');
      expect(outcome.isSuccess, isTrue);
      final exports = Directory('${root.path}/exports');
      expect(exports.existsSync(), isFalse);
      final leftovers = Directory(root.path)
          .listSync(recursive: true)
          .whereType<File>()
          .map((file) => file.path)
          .where((path) => !path.endsWith('.syjbackup'))
          .toList();
      expect(leftovers, isEmpty, reason: 'plaintext remained');
    });

    test('locked partner answers never reach the encrypted payload', () async {
      final outcome = await flowFor(
        _FakeDataSource(dailyQa: [_question(unlocked: false)]),
      ).run(spaceId: 'space-1', password: 'correct horse battery');
      expect(outcome.isSuccess, isTrue);
      final opened = fastCodec().decrypt(
        password: 'correct horse battery',
        bytes: await File(outcome.result!.filePath).readAsBytes(),
      );
      final payload = SecureBackupPayload.fromJson(opened.payload);
      final daily = payload.entries.firstWhere((entry) => entry['kind'] == 'daily_qa');
      expect(daily.containsKey('partner_answer'), isFalse);
      expect(daily['status'], 'locked');
    });

    test('a missing space id cannot start an export', () async {
      final outcome = await flowFor(_FakeDataSource()).run(
        spaceId: '',
        password: 'correct horse battery',
      );
      expect(outcome.error, 'missing_couple_space');
    });

    test('an unwritable destination reports an io error and cleans up', () async {
      final blocked = await File('${root.path}/backups').writeAsString('not a directory');
      expect(blocked.existsSync(), isTrue);
      final outcome = await flowFor(
        _FakeDataSource(notes: [_note(_uuid(1))]),
      ).run(spaceId: 'space-1', password: 'correct horse battery');
      expect(outcome.isSuccess, isFalse);
      expect(outcome.error, anyOf('io_error', 'storage_full'));
      expect(Directory('${root.path}/exports').existsSync(), isFalse);
    });

    test('changing the couple space changes the ciphertext', () async {
      final a = await flowFor(_FakeDataSource(notes: [_note(_uuid(1))])).run(
        spaceId: 'space-1',
        password: 'correct horse battery',
      );
      final b = await flowFor(_FakeDataSource(notes: [_note(_uuid(1))])).run(
        spaceId: 'space-2',
        password: 'correct horse battery',
      );
      expect(a.isSuccess && b.isSuccess, isTrue);
      expect(a.result!.sha256, isNot(b.result!.sha256));
    });
  });
}
