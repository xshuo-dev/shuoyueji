import 'dart:async';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/features/home/home_data_source.dart';
import 'package:between_us/features/home/home_day_math.dart';
import 'package:between_us/features/home/home_screen.dart';
import 'package:between_us/features/home/home_snapshot_cache.dart';
import 'package:between_us/shared/widgets/journal_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userId = 'self-profile-id';
const _spaceId = 'test-space-id';

/// A Beijing wall clock rendered as a UTC instant, so the assertions do not
/// depend on the machine time zone.
DateTime _beijing(int year, int month, int day, int hour, int minute) =>
    DateTime.utc(year, month, day, hour, minute).subtract(
      const Duration(hours: 8),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('shanghai day math', () {
    test('23:59 and 00:01 beijing time differ by exactly one day', () {
      final start = DateTime(2026, 3, 8);
      final lateNight = _beijing(2026, 3, 8, 23, 59);
      final justAfter = _beijing(2026, 3, 9, 0, 1);

      final before = daysTogetherInShanghai(start, lateNight);
      final after = daysTogetherInShanghai(start, justAfter);

      expect(after - before, 1);
      expect(daysTogetherInShanghai(DateTime(2026, 3, 8), lateNight), 1);
    });

    test('a device in another time zone still reads the beijing day', () {
      // 2026-03-08 23:30 UTC is already 2026-03-09 07:30 in Beijing, so the
      // counter must follow Beijing rather than the device clock.
      final start = DateTime(2026, 3, 8);
      final utcEvening = DateTime.utc(2026, 3, 8, 23, 30);
      expect(daysTogetherInShanghai(start, utcEvening), 2);
    });

    test('days until an anniversary flips on the beijing midnight', () {
      final target = DateTime(2026, 11, 20);
      expect(daysUntilInShanghai(target, _beijing(2026, 11, 19, 23, 59)), 1);
      expect(daysUntilInShanghai(target, _beijing(2026, 11, 20, 0, 1)), 0);
    });
  });

  testWidgets('a response from the previous space never repaints the new one', (
    tester,
  ) async {
    _useTallSurface(tester);

    // The old space hangs; the new space answers immediately. When the old
    // request finally lands it carries different content that must be dropped.
    final oldSpace = Completer<List<Map<String, dynamic>>>();
    final source = _SpaceAwareSource(
      gatedSpaceId: 'space-1',
      gate: oldSpace,
      otherRows: _anniversaryRows('新空间的纪念日'),
    );

    final controller = _pairedController(spaceId: 'space-1');
    await tester.pumpWidget(_harness(controller: controller, source: source));
    await tester.pump();
    expect(source.calls, 1);

    _rebind(controller, 'space-2');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('新空间的纪念日'), findsOneWidget);
    expect(source.calls, 2);

    await tester.runAsync(() async {
      oldSpace.complete(_anniversaryRows('旧空间迟到的纪念日'));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('旧空间迟到的纪念日'), findsNothing);
    expect(find.text('新空间的纪念日'), findsOneWidget);
  });

  testWidgets('a timeout shows retry and a retry recovers without a spinner', (
    tester,
  ) async {
    _useTallSurface(tester);

    final source = _GatedSource()
      ..anniversariesResults = <Object>[
        const HomeRequestTimeout('anniversaries'),
        _anniversaryRows('恢复后的纪念日'),
      ];

    final controller = _pairedController();
    await tester.pumpWidget(_harness(controller: controller, source: source));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.byType(JournalStateView), findsWidgets);
    expect(find.text('恢复后的纪念日'), findsNothing);

    final retryButton = find.byKey(const ValueKey('journal-state-primary-action'));
    expect(retryButton, findsWidgets);
    await tester.tap(retryButton.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    expect(source.anniversariesCalls, 2);
    expect(find.text('恢复后的纪念日'), findsOneWidget);
  });

  testWidgets('unbinding a space clears that pair snapshot from disk', (
    tester,
  ) async {
    _useTallSurface(tester);

    final prefs = await SharedPreferences.getInstance();
    final cache = HomeSnapshotCache(prefsOverride: prefs);
    await cache.write(
      userId: _userId,
      spaceId: 'space-1',
      snapshot: HomeSnapshot(
        relationshipStartDate: DateTime(2024, 5, 20),
        recentNote: const HomeRecentSnapshot(title: '旧空间随记', dateLabel: '10.30'),
      ),
    );
    expect(await cache.read(userId: _userId, spaceId: 'space-1'), isNotNull);

    final source = _GatedSource();

    final controller = _pairedController(spaceId: 'space-1');
    await tester.pumpWidget(
      _harness(controller: controller, source: source, cache: cache),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    _rebind(controller, 'space-2');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    // Rebinding must not leave the old pair's cards for the next identity.
    expect(await cache.read(userId: _userId, spaceId: 'space-1'), isNull);
  });

  test('signing out drops the shared snapshot cache for that account', () async {
    final prefs = await SharedPreferences.getInstance();
    final cache = HomeSnapshotCache(prefsOverride: prefs);
    HomeSnapshotCache.overrideShared(cache);
    addTearDown(() => HomeSnapshotCache.overrideShared(null));

    await cache.write(
      userId: _userId,
      spaceId: _spaceId,
      snapshot: HomeSnapshot(relationshipStartDate: DateTime(2024, 5, 20)),
    );
    expect(await cache.read(userId: _userId, spaceId: _spaceId), isNotNull);

    await HomeSnapshotCache.shared.clearUser(_userId);
    expect(await cache.read(userId: _userId, spaceId: _spaceId), isNull);
  });
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _rebind(AppController controller, String spaceId) {
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: true,
    displayName: 'Xiaoman',
    gender: AppController.genderFemale,
    selfProfileId: _userId,
    currentSpaceId: spaceId,
    memberCount: 2,
    partnerDisplayName: 'Ache',
  );
}

List<Map<String, dynamic>> _anniversaryRows(String title) => [
  {'type': 'relationship_start', 'title': '在一起', 'date': '2024-05-20'},
  {'type': 'custom', 'title': title, 'date': '2027-02-14'},
];

AppController _pairedController({String spaceId = _spaceId}) {
  final controller = AppController();
  _rebind(controller, spaceId);
  return controller;
}

Widget _harness({
  required AppController controller,
  required HomeDataSource source,
  HomeSnapshotCache? cache,
}) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SafeArea(
          child: HomeScreen(
            onOpenCalendar: () {},
            onOpenPlansNotes: () {},
            onOpenUs: () {},
            onCreatePlan: () {},
            onWriteNote: () {},
            dataSource: source,
            snapshotCache: cache,
            enableLightInteractions: false,
          ),
        ),
      ),
    ),
  );
}

/// Gated source: anniversaries answers from a queue (an exception rethrows
/// like the real timeout), the recent sections can be held open on demand.
class _GatedSource implements HomeDataSource {
  List<Object> anniversariesResults = const [];
  int anniversariesCalls = 0;
  Completer<List<Map<String, dynamic>>>? recentNotesGate;
  Completer<List<Map<String, dynamic>>>? recentPlansGate;

  @override
  Future<List<Map<String, dynamic>>> fetchAnniversaries(String spaceId) {
    final index = anniversariesCalls;
    anniversariesCalls += 1;
    if (index < anniversariesResults.length) {
      final result = anniversariesResults[index];
      if (result is List<Map<String, dynamic>>) return Future.value(result);
      return Future<List<Map<String, dynamic>>>.error(result);
    }
    return Future.value(const <Map<String, dynamic>>[]);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentNotes(String spaceId) {
    final gate = recentNotesGate;
    if (gate != null) return gate.future;
    return Future.value(const <Map<String, dynamic>>[]);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentPlans(String spaceId) {
    final gate = recentPlansGate;
    if (gate != null) return gate.future;
    return Future.value(const <Map<String, dynamic>>[]);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerPlans({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerNotes({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerComments({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) async => const [];

  @override
  Future<String?> signNoteImage(String objectPath) async => null;
}

class _SpaceAwareSource implements HomeDataSource {
  _SpaceAwareSource({
    required this.gatedSpaceId,
    required this.gate,
    required this.otherRows,
  });

  final String gatedSpaceId;
  final Completer<List<Map<String, dynamic>>> gate;
  final List<Map<String, dynamic>> otherRows;
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchAnniversaries(String spaceId) {
    calls += 1;
    if (spaceId == gatedSpaceId) return gate.future;
    return Future.value(otherRows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentNotes(String spaceId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> fetchRecentPlans(String spaceId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerPlans({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerNotes({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerComments({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) async => const [];

  @override
  Future<String?> signNoteImage(String objectPath) async => null;
}
