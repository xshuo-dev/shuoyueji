import 'dart:async';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_strings.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/features/home/home_data_source.dart';
import 'package:between_us/features/home/home_screen.dart';
import 'package:between_us/features/home/home_snapshot_cache.dart';
import 'package:between_us/shared/widgets/journal_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userId = 'self-profile-id';
const _spaceId = 'test-space-id';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // A tall surface keeps the recent-entries section inside the built range of
  // the home ListView, so assertions do not depend on scroll caching.
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('a cached snapshot paints the days card before any request', (
    tester,
  ) async {
    useTallSurface(tester);
    final prefs = await SharedPreferences.getInstance();
    final cache = HomeSnapshotCache(prefsOverride: prefs);
    await cache.write(
      userId: _userId,
      spaceId: _spaceId,
      snapshot: HomeSnapshot(
        relationshipStartDate: DateTime(2024, 5, 20),
        nextAnniversary: HomeAnniversarySnapshot(
          title: '我们的纪念日',
          date: DateTime(2026, 11, 20),
        ),
        recentNote: const HomeRecentSnapshot(
          title: '缓存里的随记',
          dateLabel: '10.30',
        ),
        recentPlan: const HomeRecentSnapshot(
          title: '缓存里的计划',
          dateLabel: '10.29',
        ),
      ),
    );

    // Neither section is allowed to answer: everything visible must come from
    // the cache.
    final source = _FakeHomeDataSource()
      ..anniversariesGate = Completer<List<Map<String, dynamic>>>()
      ..recentNotesGate = Completer<List<Map<String, dynamic>>>()
      ..recentPlansGate = Completer<List<Map<String, dynamic>>>();

    await tester.pumpWidget(
      _harness(controller: _pairedController(), source: source, cache: cache),
    );
    // Only the first frame: no request has completed yet.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('home-hero-days')), findsOneWidget);
    expect(find.text('我们的纪念日'), findsOneWidget);
    // The recent-entries strip still resolves over the network, so it keeps its
    // skeleton while the cached header cards are already readable.
    expect(find.text('缓存里的随记'), findsNothing);

    await tester.runAsync(() async {
      source.anniversariesGate!.complete(const []);
      source.recentNotesGate!.complete(const []);
      source.recentPlansGate!.complete(const []);
    });
    await tester.pumpAndSettle();
  });

  testWidgets('a slow anniversaries request only keeps the days area loading', (
    tester,
  ) async {
    useTallSurface(tester);
    final source = _FakeHomeDataSource()
      ..anniversariesGate = Completer<List<Map<String, dynamic>>>()
      ..recentNoteRows = const [
        {'id': 'n1', 'body': '刚写的随记', 'authored_at': '2026-10-30T10:00:00Z'},
      ]
      ..recentPlanRows = const [
        {'id': 'p1', 'title': '周末计划', 'created_at': '2026-10-29T10:00:00Z'},
      ];

    await tester.pumpWidget(
      _harness(controller: _pairedController(), source: source),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    // Recents resolved while anniversaries is still in flight.
    expect(find.text('刚写的随记'), findsOneWidget);
    expect(find.text('周末计划'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-hero-days')), findsNothing);

    await tester.runAsync(() async {
      source.anniversariesGate!.complete(const [
        {
          'type': 'relationship_start',
          'title': '在一起',
          'date': '2024-05-20',
        },
      ]);
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-hero-days')), findsOneWidget);
  });

  testWidgets('a timed-out anniversaries request shows retry, not a spinner', (
    tester,
  ) async {
    useTallSurface(tester);
    final source = _FakeHomeDataSource()
      ..anniversariesFailOnce = true
      ..anniversariesRows = const [
        {
          'type': 'relationship_start',
          'title': '在一起',
          'date': '2024-05-20',
        },
      ];

    await tester.pumpWidget(
      _harness(controller: _pairedController(), source: source),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(HomeScreen));
    final strings = AppStrings.of(context);

    expect(source.anniversariesCalls, 1);
    expect(find.byType(JournalStateView), findsWidgets);
    expect(find.text(strings.authRetryLabel), findsWidgets);
    expect(find.byKey(const ValueKey('home-hero-days')), findsNothing);

    await tester.tap(find.text(strings.authRetryLabel).first);
    await tester.pumpAndSettle();

    expect(source.anniversariesCalls, 2);
    expect(find.byKey(const ValueKey('home-hero-days')), findsOneWidget);
  });

  testWidgets('a rebuild does not refetch sections that already loaded', (
    tester,
  ) async {
    useTallSurface(tester);
    final source = _FakeHomeDataSource()
      ..anniversariesRows = const [
        {
          'type': 'relationship_start',
          'title': '在一起',
          'date': '2024-05-20',
        },
      ];

    await tester.pumpWidget(
      _harness(controller: _pairedController(), source: source),
    );
    await tester.pumpAndSettle();

    expect(source.anniversariesCalls, 1);
    expect(source.recentNotesCalls, 1);
    expect(source.recentPlansCalls, 1);

    tester.element(find.byType(HomeScreen)).markNeedsBuild();
    await tester.pumpAndSettle();

    expect(source.anniversariesCalls, 1);
    expect(source.recentNotesCalls, 1);
  });

  testWidgets('switching space drops the previous cache and refetches', (
    tester,
  ) async {
    useTallSurface(tester);
    final prefs = await SharedPreferences.getInstance();
    final cache = HomeSnapshotCache(prefsOverride: prefs);
    await cache.write(
      userId: _userId,
      spaceId: _spaceId,
      snapshot: HomeSnapshot(
        relationshipStartDate: DateTime(2024, 5, 20),
        recentNote: const HomeRecentSnapshot(title: '旧空间随记', dateLabel: '10.30'),
      ),
    );

    final source = _FakeHomeDataSource()
      ..anniversariesGate = Completer<List<Map<String, dynamic>>>()
      ..recentNotesGate = Completer<List<Map<String, dynamic>>>()
      ..recentPlansGate = Completer<List<Map<String, dynamic>>>();

    final controller = _pairedController(spaceId: 'another-space');
    await tester.pumpWidget(
      _harness(controller: controller, source: source, cache: cache),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Nothing from the other space may paint.
    expect(find.text('旧空间随记'), findsNothing);
    expect(find.byKey(const ValueKey('home-hero-days')), findsNothing);
    expect(source.anniversariesCalls, 1);

    await tester.runAsync(() async {
      source.anniversariesGate!.complete(const []);
      source.recentNotesGate!.complete(const []);
      source.recentPlansGate!.complete(const []);
    });
    await tester.pumpAndSettle();
  });

  test('the snapshot cache is scoped per user and space', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final cache = HomeSnapshotCache(prefsOverride: prefs);

    await cache.write(
      userId: _userId,
      spaceId: _spaceId,
      snapshot: HomeSnapshot(relationshipStartDate: DateTime(2024, 5, 20)),
    );

    final hit = await cache.read(userId: _userId, spaceId: _spaceId);
    expect(hit?.relationshipStartDate, DateTime(2024, 5, 20));

    expect(await cache.read(userId: 'other', spaceId: _spaceId), isNull);
    expect(await cache.read(userId: _userId, spaceId: 'other'), isNull);

    await cache.clearUser(_userId);
    expect(await cache.read(userId: _userId, spaceId: _spaceId), isNull);
  });
}

AppController _pairedController({String spaceId = _spaceId}) {
  final controller = AppController();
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

class _FakeHomeDataSource implements HomeDataSource {
  int anniversariesCalls = 0;
  int recentNotesCalls = 0;
  int recentPlansCalls = 0;

  Completer<List<Map<String, dynamic>>>? anniversariesGate;
  Completer<List<Map<String, dynamic>>>? recentNotesGate;
  Completer<List<Map<String, dynamic>>>? recentPlansGate;

  List<Map<String, dynamic>> anniversariesRows = const [];
  List<Map<String, dynamic>> recentNoteRows = const [];
  List<Map<String, dynamic>> recentPlanRows = const [];

  bool anniversariesFailOnce = false;
  bool _anniversariesFailed = false;

  @override
  Future<List<Map<String, dynamic>>> fetchAnniversaries(String spaceId) {
    anniversariesCalls += 1;
    if (anniversariesFailOnce && !_anniversariesFailed) {
      _anniversariesFailed = true;
      return Future<List<Map<String, dynamic>>>.error(
        const HomeRequestTimeout('anniversaries'),
      );
    }
    final gate = anniversariesGate;
    if (gate != null) return gate.future;
    return Future.value(anniversariesRows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentNotes(String spaceId) {
    recentNotesCalls += 1;
    final gate = recentNotesGate;
    if (gate != null) return gate.future;
    return Future.value(recentNoteRows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentPlans(String spaceId) {
    recentPlansCalls += 1;
    final gate = recentPlansGate;
    if (gate != null) return gate.future;
    return Future.value(recentPlanRows);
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
