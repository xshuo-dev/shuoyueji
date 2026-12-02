import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/backup_restore.dart';
import 'package:between_us/data/backup_restore_plan.dart';
import 'package:between_us/data/secure_backup.dart';

/// Fast KDF params so round trips stay instant.
SecureBackupCodec _fastCodec() => SecureBackupCodec(
  kdfFactory: () => SecureBackupKdf(
    memoryKib: 64,
    iterations: 1,
    parallelism: 1,
    salt: Uint8List.fromList(List<int>.generate(16, (i) => i)),
  ),
);

const _password = 'correct horse battery';

Map<String, Object?> _noteJson(String id, {String body = '随手写下的一段话'}) =>
    <String, Object?>{
      'kind': 'note',
      'id': id,
      'occurred_at': '2026-11-01T10:00:00.000Z',
      'body': body,
      'author_profile_id': 'user-a',
      'images': <String>['space/note/$id/0.jpg'],
      'author_local_date': '2026-11-01',
    };

Map<String, Object?> _planJson(String id, {String title = '周末去看海'}) =>
    <String, Object?>{
      'kind': 'plan',
      'id': id,
      'occurred_at': '2026-11-02T09:00:00.000Z',
      'title': title,
      'body': '带上相机',
      'author_profile_id': 'user-a',
      'status': 'idea',
    };

Map<String, Object?> _commentJson(String id) => <String, Object?>{
  'kind': 'comment',
  'id': id,
  'occurred_at': '2026-11-03T09:00:00.000Z',
  'body': '好呀',
  'author_profile_id': 'user-b',
  'entry_type': 'plan',
  'entry_id': 'plan-1',
};

Map<String, Object?> _anniversaryJson() => <String, Object?>{
  'kind': 'anniversary',
  'id': 'anniv-1',
  'occurred_at': '2026-11-04T00:00:00.000Z',
  'title': '在一起',
  'type': 'relationship_start',
  'date': '2025-05-20',
  'is_custom': false,
};

Map<String, Object?> _dailyQaJson() => <String, Object?>{
  'kind': 'daily_qa',
  'id': '2026-11-05:q-1',
  'occurred_at': '2026-11-05T00:00:00.000Z',
  'title': '今天最想对 TA 说什么？',
  'body': '谢谢你',
  'author_profile_id': 'user-a',
  'status': 'unlocked',
  'question_date': '2026-11-05',
  'question_id': 'q-1',
  'unlocked': true,
  'answered_count': 2,
};

SecureBackupAttachment _attachment({
  String path = 'note/0.jpg',
  bool valid = true,
}) {
  final bytes = Uint8List.fromList(utf8.encode('fake-jpeg-bytes'));
  return SecureBackupAttachment(
    path: path,
    sha256: valid ? sha256.convert(bytes).toString() : 'deadbeef',
    bytes: bytes,
  );
}

SecureBackupPayload _payload({
  required List<Map<String, Object?>> entries,
  String spaceId = 'space-1',
  List<SecureBackupAttachment> attachments = const [],
}) {
  final entriesJson = jsonEncode(entries);
  return SecureBackupPayload(
    appVersion: '0.8.0',
    exportedAt: DateTime.utc(2026, 12, 1),
    spaceId: spaceId,
    manifest: <String, Object?>{
      'checksum': <String, Object?>{
        'entries.json': sha256.convert(utf8.encode(entriesJson)).toString(),
      },
    },
    entries: entries,
    attachments: attachments,
    entriesJson: entriesJson,
  );
}

Uint8List _encrypt(SecureBackupPayload payload, {String? password}) {
  return _fastCodec().encrypt(
    password: password ?? _password,
    payload: payload.toJson(),
  );
}

class _FakeInventory implements RestoreInventory {
  _FakeInventory({Map<RestoreKind, Set<String>>? ids, this.throwOnRead = false})
    : _ids = ids ?? <RestoreKind, Set<String>>{};

  final Map<RestoreKind, Set<String>> _ids;
  bool throwOnRead;

  @override
  Future<Set<String>> existingIds(String spaceId, RestoreKind kind) async {
    if (throwOnRead) throw StateError('inventory offline');
    return _ids[kind] ?? const <String>{};
  }
}

class _FakeSink implements RestoreSink {
  _FakeSink({this.failOnCall, this.preexisting = const <String>{}});

  final int? failOnCall;
  final Set<String> preexisting;

  final List<String> inserted = <String>[];
  final List<String> rolledBack = <String>[];
  int calls = 0;

  @override
  Future<String?> insert({
    required String spaceId,
    required String selfProfileId,
    required BackupRecord record,
  }) async {
    calls++;
    if (failOnCall != null && calls == failOnCall) {
      throw StateError('insert blew up');
    }
    final key = '${record.kind.name}:${record.id}';
    if (preexisting.contains(key)) return null;
    inserted.add(key);
    return key;
  }

  @override
  Future<void> rollback(String spaceId, List<String> createdRowIds) async {
    rolledBack.addAll(createdRowIds);
    inserted.clear();
  }
}

void main() {
  group('BackupReader · container integrity', () {
    test('a correct password decrypts and previews every kind', () {
      final payload = _payload(
        entries: [
          _noteJson('note-1'),
          _planJson('plan-1'),
          _commentJson('comment-1'),
          _anniversaryJson(),
          _dailyQaJson(),
        ],
        attachments: [_attachment()],
      );
      final bytes = _encrypt(payload);

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: bytes,
      );

      expect(result.isSuccess, isTrue, reason: result.errorCode);
      final candidate = result.candidate!;
      expect(candidate.entries, hasLength(5));
      expect(candidate.countsByKind[RestoreKind.note], 1);
      expect(candidate.countsByKind[RestoreKind.plan], 1);
      expect(candidate.countsByKind[RestoreKind.comment], 1);
      expect(candidate.countsByKind[RestoreKind.anniversary], 1);
      expect(candidate.countsByKind[RestoreKind.dailyQa], 1);
      expect(candidate.attachments, hasLength(1));
      expect(candidate.exportedSpaceId, 'space-1');
      expect(result.invalidEntries, 0);
    });

    test('a wrong password is rejected and yields no candidate', () {
      final bytes = _encrypt(_payload(entries: [_noteJson('note-1')]));

      final result = BackupReader(codec: _fastCodec()).load(
        password: 'wrong password',
        bytes: bytes,
      );

      expect(result.isSuccess, isFalse);
      expect(result.candidate, isNull);
      expect(result.errorCode, SecureBackupError.authenticationFailed.name);
    });

    test('a tampered ciphertext is rejected', () {
      final bytes = _encrypt(_payload(entries: [_noteJson('note-1')]));
      final tampered = Uint8List.fromList(bytes);
      tampered[tampered.length - 1] ^= 0xFF;

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: tampered,
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorCode, SecureBackupError.authenticationFailed.name);
    });

    test('a truncated file is rejected', () {
      final bytes = _encrypt(_payload(entries: [_noteJson('note-1')]));
      final cut = Uint8List.sublistView(bytes, 0, bytes.length - 12);

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: Uint8List.fromList(cut),
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorCode, SecureBackupError.truncated.name);
    });

    test('a non-backup file is rejected', () {
      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: Uint8List.fromList(
          utf8.encode('just a text file, not a backup'),
        ),
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorCode, SecureBackupError.notABackup.name);
    });

    test('an empty password is rejected before any decryption', () {
      final result = BackupReader(codec: _fastCodec()).load(
        password: '',
        bytes: Uint8List(0),
      );
      expect(result.errorCode, SecureBackupError.emptyPassword.name);
    });

    test('a newer container version is refused, not guessed at', () {
      final bytes = _encrypt(_payload(entries: [_noteJson('note-1')]));
      final bumped = Uint8List.fromList(bytes);
      // Version byte sits right after the 9-byte magic.
      bumped[9] = 9;

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: bumped,
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorCode, SecureBackupError.unsupportedVersion.name);
    });

    test('a modified entries digest fails the payload checksum', () {
      final payload = _payload(entries: [_noteJson('note-1')]);
      final corrupted = SecureBackupPayload(
        appVersion: payload.appVersion,
        exportedAt: payload.exportedAt,
        spaceId: payload.spaceId,
        manifest: <String, Object?>{
          'checksum': <String, Object?>{'entries.json': 'not-the-real-digest'},
        },
        entries: payload.entries,
        attachments: const [],
        entriesJson: payload.entriesJson,
      );

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: _encrypt(corrupted),
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorCode, SecureBackupError.checksumMismatch.name);
    });

    test('old-version inner payloads are refused with a clear code', () {
      final payload = _payload(entries: [_noteJson('note-1')]).toJson();
      payload['version'] = 0;
      final bytes = _fastCodec().encrypt(password: _password, payload: payload);

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: bytes,
      );

      expect(result.isSuccess, isFalse);
      expect(result.errorCode, SecureBackupError.unsupportedVersion.name);
    });
  });

  group('BackupReader · record validation', () {
    test('malformed entries are dropped and counted, not written', () {
      final payload = _payload(
        entries: [
          _noteJson('note-ok'),
          <String, Object?>{'kind': 'note', 'id': 'no-date'},
          <String, Object?>{'id': 'no-kind', 'occurred_at': '2026-11-01'},
          _planJson('plan-ok'),
        ],
      );

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: _encrypt(payload),
      );

      expect(result.isSuccess, isTrue);
      // `no-date` is a known kind missing its timestamp -> invalid.
      expect(result.invalidEntries, 1);
      // `no-kind` has no usable kind -> counted as unknown, never guessed.
      expect(result.candidate!.unknownKinds['null'], 1);
      expect(result.candidate!.entries.map((e) => e.id), <String>[
        'note-ok',
        'plan-ok',
      ]);
    });

    test('unknown kinds are counted instead of silently ignored', () {
      final payload = _payload(
        entries: [
          _noteJson('note-1'),
          <String, Object?>{
            'kind': 'mood',
            'id': 'mood-1',
            'occurred_at': '2026-11-01T00:00:00.000Z',
          },
        ],
      );

      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: _encrypt(payload),
      );

      expect(result.candidate!.unknownKinds['mood'], 1);
      expect(result.candidate!.entries, hasLength(1));
    });
  });

  group('BackupRestorePlan · preview', () {
    Future<BackupRestorePlan> planFor({
      required RestoreInventory inventory,
      RestoreSink? sink,
      List<Map<String, Object?>>? entries,
      List<SecureBackupAttachment> attachments = const [],
      String spaceId = 'space-1',
    }) async {
      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: _encrypt(
          _payload(
            entries: entries ?? [_noteJson('note-1'), _planJson('plan-1')],
            attachments: attachments,
            spaceId: spaceId,
          ),
        ),
      );
      return BackupRestorer(
        inventory: inventory,
        sink: sink ?? _FakeSink(),
      ).buildPlan(
        spaceId: 'space-1',
        candidate: result.candidate!,
        invalidEntries: result.invalidEntries,
      );
    }

    test('a fresh restore plans every record', () async {
      final plan = await planFor(inventory: _FakeInventory());

      expect(plan.totalToInsert, 2);
      expect(plan.totalAlreadyPresent, 0);
      expect(plan.records, hasLength(2));
      expect(plan.isForeignSpace, isFalse);
      expect(plan.warnings, isEmpty);
    });

    test('records already present are skipped, never overwritten', () async {
      final plan = await planFor(
        inventory: _FakeInventory(
          ids: <RestoreKind, Set<String>>{
            RestoreKind.note: {'note-1'},
          },
        ),
      );

      expect(plan.totalAlreadyPresent, 1);
      expect(plan.totalToInsert, 1);
      expect(plan.records.single.id, 'plan-1');
    });

    test('a repeated import becomes a no-op (nothing to write)', () async {
      final all = {
        RestoreKind.note: {'note-1'},
        RestoreKind.plan: {'plan-1'},
      };
      final plan = await planFor(inventory: _FakeInventory(ids: all));

      expect(plan.hasAnythingToWrite, isFalse);
      expect(plan.totalAlreadyPresent, 2);
    });

    test('a foreign space is flagged as a warning', () async {
      final plan = await planFor(
        inventory: _FakeInventory(),
        spaceId: 'other-space',
      );

      expect(plan.isForeignSpace, isTrue);
      expect(plan.warnings, contains('foreign_space'));
    });

    test('an unreadable inventory assumes everything is present', () async {
      final plan = await planFor(inventory: _FakeInventory(throwOnRead: true));

      // Safety: we cannot prove absence, so we write nothing rather than risk
      // duplicating a row.
      expect(plan.totalToInsert, 0);
      expect(plan.totalAlreadyPresent, 2);
    });

    test(
      'a bad attachment digest blocks the whole load (never partial)',
      () async {
        final result = BackupReader(codec: _fastCodec()).load(
          password: _password,
          bytes: _encrypt(
            _payload(
              entries: [_noteJson('note-1')],
              attachments: [_attachment(valid: false)],
            ),
          ),
        );

        // Payload.verify() checks every attachment digest before a candidate
        // exists, so a corrupt attachment can never reach the write path.
        expect(result.isSuccess, isFalse);
        expect(result.errorCode, SecureBackupError.checksumMismatch.name);
      },
    );
  });

  group('BackupRestorePlan · execution and rollback', () {
    Future<BackupRestorePlan> simplePlan({RestoreSink? sink}) async {
      final result = BackupReader(codec: _fastCodec()).load(
        password: _password,
        bytes: _encrypt(
          _payload(
            entries: [
              _noteJson('note-1'),
              _planJson('plan-1'),
              _noteJson('note-2'),
            ],
          ),
        ),
      );
      return BackupRestorer(
        inventory: _FakeInventory(),
        sink: sink ?? _FakeSink(),
      ).buildPlan(spaceId: 'space-1', candidate: result.candidate!);
    }

    test('a successful restore inserts every record', () async {
      final sink = _FakeSink();
      final plan = await simplePlan(sink: sink);
      final restorer = BackupRestorer(inventory: _FakeInventory(), sink: sink);

      final report = await restorer.execute(
        plan: plan,
        selfProfileId: 'user-a',
      );

      expect(report.isSuccess, isTrue);
      expect(report.insertedTotal, 3);
      expect(report.failedTotal, 0);
      expect(sink.inserted, hasLength(3));
    });

    test('a mid-run failure rolls back exactly what this run created', () async {
      final sink = _FakeSink(failOnCall: 2);
      final plan = await simplePlan(sink: sink);
      final restorer = BackupRestorer(inventory: _FakeInventory(), sink: sink);

      final report = await restorer.execute(
        plan: plan,
        selfProfileId: 'user-a',
      );

      expect(report.outcome, RestoreOutcome.rolledBack);
      expect(report.isSuccess, isFalse);
      expect(report.errorCode, 'insert_failed');
      // Only the first row had landed; rollback must cover exactly that one.
      expect(sink.rolledBack, hasLength(1));
      expect(sink.rolledBack.single, 'note:note-1');
      expect(sink.inserted, isEmpty);
    });

    test('a failure on the first row leaves nothing to roll back', () async {
      final sink = _FakeSink(failOnCall: 1);
      final plan = await simplePlan(sink: sink);
      final restorer = BackupRestorer(inventory: _FakeInventory(), sink: sink);

      final report = await restorer.execute(
        plan: plan,
        selfProfileId: 'user-a',
      );

      expect(report.outcome, RestoreOutcome.rolledBack);
      expect(report.insertedTotal, 0);
      expect(sink.rolledBack, isEmpty);
    });

    test('rows the sink reports as already present are not counted', () async {
      final sink = _FakeSink(preexisting: {'note:note-1'});
      final plan = await simplePlan(sink: sink);
      final restorer = BackupRestorer(inventory: _FakeInventory(), sink: sink);

      final report = await restorer.execute(
        plan: plan,
        selfProfileId: 'user-a',
      );

      expect(report.isSuccess, isTrue);
      expect(report.insertedTotal, 2);
    });

    test('progress callbacks walk the whole plan', () async {
      final sink = _FakeSink();
      final plan = await simplePlan(sink: sink);
      final restorer = BackupRestorer(inventory: _FakeInventory(), sink: sink);
      final seen = <int>[];

      await restorer.execute(
        plan: plan,
        selfProfileId: 'user-a',
        onProgress: (done, total) => seen.add(done),
      );

      expect(seen, <int>[1, 2, 3]);
    });
  });
}
