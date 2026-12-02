import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/widgets/page_states.dart';
import 'package:between_us/features/settings/sync_health.dart';
import 'package:between_us/features/settings/sync_health_screen.dart';

Widget _wrap(Widget child) {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    selfProfileId: 'me',
    displayName: 'XiaoC',
    partnerDisplayName: 'XiaoD',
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

void main() {
  group('sync health summary', () {
    test('reports a clean state when nothing is queued', () {
      final summary = buildSyncHealthSummary(
        const SyncHealthInput(now: null),
        isChinese: false,
      );
      expect(summary.needsAttention, isFalse);
      expect(summary.headline, contains('in sync'));
      expect(summary.valueOf('pending-writes'), '0');
      expect(summary.valueOf('failed-writes'), '0');
      expect(summary.valueOf('last-sync'), 'Not synced this session');
    });

    test('flags pending writes as waiting, not failing', () {
      final summary = buildSyncHealthSummary(
        const SyncHealthInput(pendingWrites: 3, unsentDrafts: 1),
        isChinese: false,
      );
      expect(summary.headline, contains('waiting for the network'));
      expect(summary.needsAttention, isTrue);
      expect(summary.valueOf('pending-writes'), '3');
      expect(summary.valueOf('failed-writes'), '0');
      expect(summary.valueOf('drafts'), '1');
    });

    test('flags repeated failures and image failures', () {
      final summary = buildSyncHealthSummary(
        const SyncHealthInput(
          pendingWrites: 2,
          failedWrites: 2,
          pendingImageUploads: 1,
          failedImageUploads: 1,
        ),
        isChinese: false,
      );
      expect(summary.headline, contains('failed repeatedly'));
      expect(summary.valueOf('image-uploads'), '1 pending / 1 failed');
      expect(
        summary.rows.firstWhere((row) => row.key == 'image-uploads').tone,
        SyncHealthTone.warning,
      );
    });

    test('renders a relative last-sync time without leaking record data', () {
      final now = DateTime.utc(2026, 11, 2, 12);
      final summary = buildSyncHealthSummary(
        SyncHealthInput(lastSyncedAt: now.subtract(const Duration(minutes: 5)), now: now),
        isChinese: false,
      );
      expect(summary.valueOf('last-sync'), '5 min ago');
      final serialized = summary.rows
          .map((row) => '${row.label}=${row.value}')
          .join('|');
      expect(serialized.contains('@'), isFalse);
      expect(serialized.contains('eyJ'), isFalse);
    });
  });

  group('sync health screen', () {
    testWidgets('renders the queue counters from the local stores', (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        _wrap(
          SyncHealthScreen(
            inputBuilder: (_) async => const SyncHealthInput(
              pendingWrites: 4,
              failedWrites: 1,
              pendingImageUploads: 2,
            ),
            retryHook: (spaceId) async => retried++,
            now: () => DateTime.utc(2026, 11, 2, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sync-health-headline')), findsOneWidget);
      expect(find.byKey(const ValueKey('sync-health-pending-writes')), findsOneWidget);
      expect(find.byKey(const ValueKey('sync-health-failed-writes')), findsOneWidget);
      expect(find.byKey(const ValueKey('sync-health-image-uploads')), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byKey(const ValueKey('sync-health-retry')), findsOneWidget);
      expect(retried, 0);
    });

    testWidgets('shows the loading state before counters arrive', (tester) async {
      final gate = Completer<SyncHealthInput>();
      await tester.pumpWidget(
        _wrap(
          SyncHealthScreen(inputBuilder: (_) => gate.future),
        ),
      );
      await tester.pump();
      expect(find.byType(LoadingState), findsOneWidget);

      gate.complete(const SyncHealthInput(pendingWrites: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sync-health-pending-writes')), findsOneWidget);
    });
  });
}
