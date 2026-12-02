import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/data/backup_restore.dart';
import 'package:between_us/data/backup_restore_plan.dart';
import 'package:between_us/data/secure_backup.dart';
import 'package:between_us/features/settings/backup_restore_screen.dart';

const _password = 'correct horse battery';

SecureBackupCodec _fastCodec() => SecureBackupCodec(
  kdfFactory: () => SecureBackupKdf(
    memoryKib: 64,
    iterations: 1,
    parallelism: 1,
    salt: Uint8List.fromList(List<int>.generate(16, (i) => i)),
  ),
);

Uint8List _bytes({int notes = 2}) {
  final entries = <Map<String, Object?>>[
    for (var i = 0; i < notes; i++)
      <String, Object?>{
        'kind': 'note',
        'id': 'note-$i',
        'occurred_at': '2026-11-0${i + 1}T10:00:00.000Z',
        'body': 'note body $i',
        'author_profile_id': 'user-a',
      },
  ];
  final entriesJson = jsonEncode(entries);
  final payload = SecureBackupPayload(
    appVersion: '0.8.0',
    exportedAt: DateTime.utc(2026, 12, 1),
    spaceId: 'space-a',
    manifest: <String, Object?>{
      'checksum': <String, Object?>{
        'entries.json': sha256.convert(utf8.encode(entriesJson)).toString(),
      },
    },
    entries: entries,
    attachments: const [],
    entriesJson: entriesJson,
  );
  return _fastCodec().encrypt(password: _password, payload: payload.toJson());
}

class _RecordingSink implements RestoreSink {
  _RecordingSink({this.failOnCall});

  final int? failOnCall;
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
      throw StateError('boom');
    }
    final key = '${record.kind.name}:${record.id}';
    inserted.add(key);
    return key;
  }

  @override
  Future<void> rollback(String spaceId, List<String> createdRowIds) async {
    rolledBack.addAll(createdRowIds);
    inserted.clear();
  }
}

class _EmptyInventory implements RestoreInventory {
  @override
  Future<Set<String>> existingIds(String spaceId, RestoreKind kind) async =>
      const <String>{};
}

Widget _wrap(Widget child) {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'user-a',
    displayName: 'Me',
    partnerDisplayName: 'Partner',
    currentSpaceId: 'space-a',
    memberCount: 2,
  );
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

/// A tall surface so the whole restore form (preview + confirm button) is laid
/// out at once and the `ListView` does not lazily skip the action button.
void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

RestoreFileCandidate _file(String name) => RestoreFileCandidate(
  name: name,
  path: '/virtual/$name',
  bytes: 100,
  modifiedAt: DateTime.utc(2026, 12, 1),
);

/// Builds the screen with in-memory bytes, so no real file I/O runs inside the
/// widget test clock.
Widget _screen({
  required _RecordingSink sink,
  required Uint8List? bytes,
  String name = 'b.syjbackup',
}) {
  return BackupRestoreScreen(
    listFiles: () async => [_file(name)],
    readFile: (_) async {
      if (bytes == null) throw StateError('no bytes');
      return bytes;
    },
    restorerBuilder: () =>
        BackupRestorer(inventory: _EmptyInventory(), sink: sink),
  );
}

void main() {
  testWidgets('says there is no backup when the folder is empty', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        BackupRestoreScreen(
          listFiles: () async => const [],
          restorerBuilder: () => BackupRestorer(
            inventory: _EmptyInventory(),
            sink: _RecordingSink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(BackupRestoreScreen.previewKey), findsNothing);
    expect(find.textContaining('没有'), findsWidgets);
  });

  testWidgets('selecting an unreadable file never reaches the preview', (
    tester,
  ) async {
    final sink = _RecordingSink();
    _useTallSurface(tester);
    await tester.pumpWidget(
      _wrap(_screen(sink: sink, bytes: null)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('b.syjbackup'));
    await tester.pumpAndSettle();

    expect(find.byKey(BackupRestoreScreen.errorKey), findsOneWidget);
    expect(find.byKey(BackupRestoreScreen.previewKey), findsNothing);
    expect(sink.calls, 0);
  });

  testWidgets('a corrupt payload is rejected with a clear message', (
    tester,
  ) async {
    final sink = _RecordingSink();
    await tester.pumpWidget(
      _wrap(
        _screen(
          sink: sink,
          bytes: Uint8List.fromList(utf8.encode('not a backup at all')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('b.syjbackup'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('restore-password-input')),
      _password,
    );
    await tester.tap(find.byKey(const ValueKey('restore-decrypt')));
    await tester.pumpAndSettle();

    expect(find.byKey(BackupRestoreScreen.errorKey), findsOneWidget);
    expect(find.byKey(BackupRestoreScreen.previewKey), findsNothing);
    expect(sink.calls, 0);
  });

  testWidgets('a wrong password is rejected, nothing is written', (
    tester,
  ) async {
    final sink = _RecordingSink();
    _useTallSurface(tester);
    await tester.pumpWidget(
      _wrap(_screen(sink: sink, bytes: _bytes(notes: 1))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('b.syjbackup'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('restore-password-input')),
      'definitely the wrong password',
    );
    await tester.tap(find.byKey(const ValueKey('restore-decrypt')));
    await tester.pumpAndSettle();

    expect(find.byKey(BackupRestoreScreen.errorKey), findsOneWidget);
    expect(find.byKey(BackupRestoreScreen.previewKey), findsNothing);
    expect(sink.calls, 0);
  });

  testWidgets('preview requires explicit confirmation before writing', (
    tester,
  ) async {
    final sink = _RecordingSink();
    _useTallSurface(tester);
    await tester.pumpWidget(
      _wrap(_screen(sink: sink, bytes: _bytes(notes: 3))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('b.syjbackup'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('restore-password-input')),
      _password,
    );
    await tester.tap(find.byKey(const ValueKey('restore-decrypt')));
    await tester.pumpAndSettle();

    expect(find.byKey(BackupRestoreScreen.previewKey), findsOneWidget);
    expect(sink.calls, 0);

    await tester.tap(find.byKey(BackupRestoreScreen.startKey));
    await tester.pumpAndSettle();
    expect(find.byKey(BackupRestoreScreen.confirmKey), findsOneWidget);
    expect(sink.calls, 0);

    await tester.tap(find.byKey(BackupRestoreScreen.confirmKey));
    await tester.pumpAndSettle();

    expect(sink.inserted, hasLength(3));
    expect(find.byKey(BackupRestoreScreen.resultKey), findsOneWidget);
  });

  testWidgets('cancelling at the confirm dialog writes nothing', (
    tester,
  ) async {
    final sink = _RecordingSink();
    _useTallSurface(tester);
    await tester.pumpWidget(
      _wrap(_screen(sink: sink, bytes: _bytes(notes: 2))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('b.syjbackup'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('restore-password-input')),
      _password,
    );
    await tester.tap(find.byKey(const ValueKey('restore-decrypt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(BackupRestoreScreen.startKey));
    await tester.pumpAndSettle();

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(sink.calls, 0);
    expect(find.byKey(BackupRestoreScreen.resultKey), findsNothing);
  });

  testWidgets('a failed run shows rollback wording and no success card', (
    tester,
  ) async {
    final sink = _RecordingSink(failOnCall: 2);
    _useTallSurface(tester);
    await tester.pumpWidget(
      _wrap(_screen(sink: sink, bytes: _bytes(notes: 3))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('b.syjbackup'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('restore-password-input')),
      _password,
    );
    await tester.tap(find.byKey(const ValueKey('restore-decrypt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(BackupRestoreScreen.startKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(BackupRestoreScreen.confirmKey));
    await tester.pumpAndSettle();

    expect(find.byKey(BackupRestoreScreen.resultKey), findsNothing);
    expect(find.byKey(BackupRestoreScreen.errorKey), findsOneWidget);
    expect(sink.rolledBack, hasLength(1));
    expect(sink.inserted, isEmpty);
  });
}
