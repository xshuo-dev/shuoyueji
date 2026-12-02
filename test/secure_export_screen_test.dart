import 'dart:io';
import 'dart:typed_data';

import 'package:between_us/data/export_data_source.dart';
import 'package:between_us/data/export_pager.dart';
import 'package:between_us/data/models/entry_comment.dart' show EntryComment;
import 'package:between_us/data/models/light_interactions.dart';
import 'package:between_us/data/models/note_record.dart';
import 'package:between_us/data/models/plan_record.dart';
import 'package:between_us/data/secure_backup.dart';
import 'package:between_us/features/settings/secure_export_flow.dart';
import 'package:between_us/features/settings/secure_export_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';

class _EmptySource implements MemoryExportDataSource {
  Future<PagedFetch<T>> _done<T>(List<T> items, String Function(T) idOf) =>
      ExportPager.fetchAll<T>(
        idOf: idOf,
        fetch: ({required int limit, required int offset}) async =>
            ExportPage<T>(items: offset == 0 ? items : const [], hasMore: false),
      );

  @override
  Future<PagedFetch<NoteRecord>> loadNotes(String spaceId) =>
      _done<NoteRecord>(const [], (note) => note.id);

  @override
  Future<PagedFetch<PlanRecord>> loadPlans(String spaceId) =>
      _done<PlanRecord>(const [], (plan) => plan.id);

  @override
  Future<PagedFetch<EntryComment>> loadComments(String spaceId) =>
      _done<EntryComment>(const [], (comment) => comment.id);

  @override
  Future<PagedFetch<ExportAnniversary>> loadAnniversaries(String spaceId) =>
      _done<ExportAnniversary>(const [], (item) => item.id);

  @override
  Future<PagedFetch<DailyQuestion>> loadDailyQa(String spaceId) =>
      _done<DailyQuestion>(const [], (question) => question.questionId);

  @override
  Future<Uint8List?> loadAttachment(String objectPath) async => null;
}

Widget _wrap(Widget child) {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'user-a',
    displayName: 'XiaoC',
    partnerDisplayName: 'XiaoD',
    currentSpaceId: 'space-1',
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

void main() {
  testWidgets('a short password is rejected before any file is written', (
    tester,
  ) async {
    late Directory root;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('syj-screen');
    });

    final flow = EncryptedExportFlow(
      dataSource: _EmptySource(),
      codec: SecureBackupCodec(
        kdfFactory: () => SecureBackupKdf(
          memoryKib: 64,
          iterations: 1,
          parallelism: 1,
          salt: Uint8List.fromList(const [
            1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
          ]),
        ),
      ),
      root: root,
    );

    await tester.pumpWidget(_wrap(SecureExportScreen(flow: flow)));

    await tester.enterText(
      find.byKey(const ValueKey('secure-export-password-field')),
      'short',
    );
    await tester.enterText(
      find.byKey(const ValueKey('secure-export-confirm-field')),
      'short',
    );
    await tester.tap(find.byKey(SecureExportScreen.startKey));
    await tester.pump();

    expect(find.byKey(SecureExportScreen.errorKey), findsOneWidget);
    expect(
      find.textContaining('$kMinBackupPasswordLength'),
      findsWidgets,
    );
    expect(find.byKey(SecureExportScreen.resultKey), findsNothing);

    // Nothing may be written for a rejected password.
    final written = root.existsSync()
        ? root.listSync(recursive: true).whereType<File>().toList()
        : <File>[];
    expect(written, isEmpty);

    await tester.runAsync(() async {
      if (root.existsSync()) await root.delete(recursive: true);
    });
  });

  testWidgets('mismatched confirmation is reported without starting a run', (
    tester,
  ) async {
    late Directory root;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('syj-screen2');
    });
    final flow = EncryptedExportFlow(
      dataSource: _EmptySource(),
      codec: SecureBackupCodec(
        kdfFactory: () => SecureBackupKdf(
          memoryKib: 64,
          iterations: 1,
          parallelism: 1,
          salt: Uint8List.fromList(const [
            16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1,
          ]),
        ),
      ),
      root: root,
    );

    await tester.pumpWidget(_wrap(SecureExportScreen(flow: flow)));
    await tester.enterText(
      find.byKey(const ValueKey('secure-export-password-field')),
      'correct horse battery',
    );
    await tester.enterText(
      find.byKey(const ValueKey('secure-export-confirm-field')),
      'correct horse batteru',
    );
    await tester.tap(find.byKey(SecureExportScreen.startKey));
    await tester.pump();

    expect(find.byKey(SecureExportScreen.errorKey), findsOneWidget);
    expect(find.textContaining('不一致'), findsOneWidget);
    final written = root.existsSync()
        ? root.listSync(recursive: true).whereType<File>().toList()
        : <File>[];
    expect(written, isEmpty);

    await tester.runAsync(() async {
      if (root.existsSync()) await root.delete(recursive: true);
    });
  });
}
