import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/light_interactions.dart';
import 'light_interactions_repository.dart';

/// One "想你了" that could not reach the server yet. The client request id is
/// generated before the first attempt, so the retry is idempotent server-side.
class PendingMiss {
  const PendingMiss({
    required this.clientRequestId,
    required this.createdAt,
    this.note,
  });

  final String clientRequestId;
  final DateTime createdAt;
  final String? note;

  Map<String, dynamic> toJson() => {
    'client_request_id': clientRequestId,
    'created_at': createdAt.toIso8601String(),
    'note': note,
  };

  factory PendingMiss.fromJson(Map<String, dynamic> json) {
    return PendingMiss(
      clientRequestId: json['client_request_id'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      note: json['note'] as String?,
    );
  }
}

/// Persistence boundary for the offline miss queue; tests use an in-memory
/// implementation instead of touching platform channels.
abstract class PendingMissStore {
  /// Returns the queued misses, or `null` when the stored blob could not be
  /// read. An empty list means "genuinely nothing queued".
  Future<List<PendingMiss>?> read(String coupleSpaceId);

  Future<void> write(String coupleSpaceId, List<PendingMiss> items);
}

class PrefsPendingMissStore implements PendingMissStore {
  static const _keyPrefix = 'light_miss_queue_v1_';

  @override
  Future<List<PendingMiss>?> read(String coupleSpaceId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_keyPrefix$coupleSpaceId');
    if (raw == null || raw.isEmpty) return const <PendingMiss>[];
    try {
      final decoded = jsonDecode(raw);
      // A corrupt blob is NOT an empty queue: returning [] here would let the
      // next flush overwrite the user's queued misses with nothing.
      if (decoded is! List) return null;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PendingMiss.fromJson)
          .toList(growable: false);
    } on FormatException {
      debugPrint('[miss] unreadable queue; preserved');
      return null;
    }
  }

  @override
  Future<void> write(String coupleSpaceId, List<PendingMiss> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove('$_keyPrefix$coupleSpaceId');
      return;
    }
    await prefs.setString(
      '$_keyPrefix$coupleSpaceId',
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
  }
}

enum MissSendOutcome { sent, queued, rateLimited, notMember, failed }

enum MoodSaveOutcome { saved, notMember, dateOutOfWindow, failed }

enum AnswerSubmitOutcome {
  submitted,
  unlocked,
  alreadyUnlocked,
  notMember,
  failed,
}

/// Owns the "今日彼此" state for one couple space: loads the summary, keeps an
/// offline queue for misses, and refreshes on Realtime events.
class LightInteractionsController extends ChangeNotifier {
  LightInteractionsController(
    this._repository, {
    PendingMissStore? pendingStore,
    Uuid? uuid,
    this.realtimeEnabled = true,
    this.dayBoundaryEnabled = true,
  }) : _pendingStore = pendingStore ?? PrefsPendingMissStore(),
       _uuid = uuid ?? const Uuid();

  final LightInteractionsRepository _repository;
  final PendingMissStore _pendingStore;
  final Uuid _uuid;
  final bool realtimeEnabled;
  final bool dayBoundaryEnabled;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  String? _spaceId;
  TodayTogether? _today;
  DailyQuestion? _question;
  List<DailyQuestion> _history = const [];
  bool _loading = false;
  bool _sendingMiss = false;
  bool _savingMood = false;
  bool _submittingAnswer = false;
  bool _disposed = false;
  String? _errorMessage;
  DateTime? _lastLoadedAt;
  RealtimeChannel? _channel;
  Timer? _realtimeDebounce;
  Timer? _pendingRetry;
  Timer? _dayBoundaryTimer;
  int _pendingCount = 0;
  int _lateAnswerPendingCount = 0;
  int _lateAnswerPendingPartnerAnsweredCount = 0;
  bool _spaceReady = true;
  int _requestGeneration = 0;
  DateTime? _serverToday;
  DailyQaHistoryPage? _historyPage;
  bool _historyLoading = false;

  TodayTogether? get today => _today;
  DailyQuestion? get question => _question;
  List<DailyQuestion> get history => _history;
  bool get loading => _loading;
  bool get sendingMiss => _sendingMiss;
  bool get savingMood => _savingMood;
  bool get submittingAnswer => _submittingAnswer;
  String? get errorMessage => _errorMessage;
  int get pendingMissCount => _pendingCount;

  /// Stored past question days where I have not answered yet.
  int get lateAnswerPendingCount => _lateAnswerPendingCount;
  int get lateAnswerPendingPartnerAnsweredCount =>
      _lateAnswerPendingPartnerAnsweredCount;
  bool get spaceReady => _spaceReady;
  bool get hasLateAnswerPending => _lateAnswerPendingCount > 0;
  DateTime? get lastLoadedAt => _lastLoadedAt;
  bool get hasData => _today != null;
  DateTime? get serverToday => _serverToday;
  DailyQaHistoryPage? get historyPage => _historyPage;
  bool get historyLoading => _historyLoading;
  bool get historyHasMore => _historyPage?.hasMore ?? false;

  Future<void> load(String coupleSpaceId, {bool force = false}) async {
    if (_spaceId != coupleSpaceId) {
      _spaceId = coupleSpaceId;
      _today = null;
      _question = null;
      _history = const [];
      _pendingCount = 0;
      _lateAnswerPendingCount = 0;
      _lateAnswerPendingPartnerAnsweredCount = 0;
      _spaceReady = true;
      _stopRealtime();
    }
    if (!force &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) <
            const Duration(minutes: 2) &&
        _today != null) {
      return;
    }
    final generation = ++_requestGeneration;
    _loading = true;
    _notify();
    await _flushPending(spaceId: coupleSpaceId);
    try {
      final today = await _repository.fetchTodayTogether(coupleSpaceId);
      if (!_disposed && generation == _requestGeneration) {
        _today = today;
        _serverToday = today.serverToday ?? _serverToday;
        _question = today.dailyQuestion ?? _question;
        _lateAnswerPendingCount = today.dailyQaPendingCount;
        _lateAnswerPendingPartnerAnsweredCount =
            today.dailyQaPendingPartnerAnsweredCount;
        _spaceReady = today.spaceReady;
        _errorMessage = null;
      }
    } on LightInteractionException catch (error) {
      if (generation == _requestGeneration) {
        if (error.kind == LightInteractionFailureKind.notMember) {
          _today = null;
          _errorMessage = null;
        } else {
          _errorMessage = 'load';
        }
      }
    } finally {
      _lastLoadedAt = DateTime.now();
      _loading = false;
      _startRealtime();
      _schedulePendingRetry();
      _scheduleDayBoundary();
      _notify();
    }
  }

  /// Asia/Shanghai has no DST, so its midnight is always 16:00 UTC. The server
  /// remains authoritative; this only makes a long-running app refetch at the
  /// boundary instead of keeping yesterday's card until another refresh.
  static DateTime nextShanghaiMidnight(DateTime now) {
    final utc = now.toUtc();
    var next = DateTime.utc(utc.year, utc.month, utc.day, 16);
    if (!next.isAfter(utc)) {
      next = next.add(const Duration(days: 1));
    }
    return next;
  }

  void _scheduleDayBoundary() {
    if (_disposed || !dayBoundaryEnabled) return;
    _dayBoundaryTimer?.cancel();
    final now = DateTime.now().toUtc();
    final next = nextShanghaiMidnight(now);
    final delay = next.difference(now) + const Duration(seconds: 1);
    _dayBoundaryTimer = Timer(delay, () {
      _dayBoundaryTimer = null;
      if (_disposed) return;
      unawaited(refresh());
    });
  }

  /// Pull-to-refresh entry point shared by the home screen.
  Future<void> refresh() async {
    final spaceId = _spaceId;
    if (spaceId == null) return;
    await load(spaceId, force: true);
  }

  Future<MissSendOutcome> sendMiss({String? note}) async {
    final spaceId = _spaceId;
    if (spaceId == null) return MissSendOutcome.failed;
    if (_sendingMiss) return MissSendOutcome.failed;
    _sendingMiss = true;
    _notify();
    final requestId = _uuid.v4();
    final pending = PendingMiss(
      clientRequestId: requestId,
      createdAt: DateTime.now(),
      note: note,
    );
    try {
      await _repository.sendMiss(
        coupleSpaceId: spaceId,
        clientRequestId: requestId,
        note: note,
      );
      _spawnRealtimeRefresh();
      return MissSendOutcome.sent;
    } on LightInteractionException catch (error) {
      switch (error.kind) {
        case LightInteractionFailureKind.rateLimited:
          return MissSendOutcome.rateLimited;
        case LightInteractionFailureKind.notMember:
          return MissSendOutcome.notMember;
        case LightInteractionFailureKind.partnerNotJoined:
          return MissSendOutcome.notMember;
        case LightInteractionFailureKind.answersLocked:
        case LightInteractionFailureKind.dateOutOfWindow:
        case LightInteractionFailureKind.questionNotFound:
        case LightInteractionFailureKind.spaceNotReady:
        case LightInteractionFailureKind.unknown:
          await _enqueue(spaceId, pending);
          return MissSendOutcome.queued;
      }
    } catch (_) {
      await _enqueue(spaceId, pending);
      return MissSendOutcome.queued;
    } finally {
      _sendingMiss = false;
      _notify();
    }
  }

  Future<void> markMissesSeen() async {
    final spaceId = _spaceId;
    if (spaceId == null) return;
    try {
      final marked = await _repository.markMissesSeen(spaceId);
      if (marked > 0 && _today != null) {
        _today = TodayTogether(
          date: _today!.date,
          unreadMisses: 0,
          missesSentLastDay: _today!.missesSentLastDay,
          myMood: _today!.myMood,
          partnerMood: _today!.partnerMood,
          dailyQuestion: _today!.dailyQuestion,
        );
        _notify();
      }
    } on LightInteractionException catch (error) {
      if (error.isRetryable) {
        _errorMessage = 'load';
        _notify();
      }
    }
  }

  Future<MoodSaveOutcome> setMood({
    required CoupleMoodKey moodKey,
    CoupleMoodVisibility visibility = CoupleMoodVisibility.shared,
    String? note,
  }) async {
    final spaceId = _spaceId;
    if (spaceId == null) return MoodSaveOutcome.failed;
    if (_savingMood) return MoodSaveOutcome.failed;
    _savingMood = true;
    _notify();
    try {
      final mood = await _repository.setMood(
        coupleSpaceId: spaceId,
        moodDate: DateTime.now(),
        moodKey: moodKey,
        visibility: visibility,
        note: note,
      );
      final today =
          _today ??
          TodayTogether(
            date: DateTime.now(),
            unreadMisses: 0,
            missesSentLastDay: 0,
          );
      _today = TodayTogether(
        date: today.date,
        unreadMisses: today.unreadMisses,
        missesSentLastDay: today.missesSentLastDay,
        myMood: mood,
        partnerMood: today.partnerMood,
        dailyQuestion: today.dailyQuestion,
      );
      _spawnRealtimeRefresh();
      return MoodSaveOutcome.saved;
    } on LightInteractionException catch (error) {
      switch (error.kind) {
        case LightInteractionFailureKind.notMember:
          return MoodSaveOutcome.notMember;
        case LightInteractionFailureKind.dateOutOfWindow:
          return MoodSaveOutcome.dateOutOfWindow;
        default:
          return MoodSaveOutcome.failed;
      }
    } finally {
      _savingMood = false;
      _notify();
    }
  }

  Future<bool> withdrawMood() async {
    final spaceId = _spaceId;
    if (spaceId == null) return false;
    _savingMood = true;
    _notify();
    try {
      final removed = await _repository.withdrawMood(
        coupleSpaceId: spaceId,
        moodDate: DateTime.now(),
      );
      if (removed && _today != null) {
        _today = TodayTogether(
          date: _today!.date,
          unreadMisses: _today!.unreadMisses,
          missesSentLastDay: _today!.missesSentLastDay,
          partnerMood: _today!.partnerMood,
          dailyQuestion: _today!.dailyQuestion,
        );
        _spawnRealtimeRefresh();
      }
      return removed;
    } on LightInteractionException {
      return false;
    } finally {
      _savingMood = false;
      _notify();
    }
  }

  Future<DailyQuestion?> fetchQuestion({DateTime? onDate}) async {
    final spaceId = _spaceId;
    if (spaceId == null) return null;
    try {
      final question = await _repository.fetchDailyQuestion(
        spaceId,
        onDate: onDate,
      );
      if (_disposed) return null;
      _serverToday = question.serverToday ?? _serverToday;
      final today = _today;
      if (today != null) {
        final existing = today.dailyQuestion;
        if (existing == null ||
            !question.questionDate.isBefore(existing.questionDate)) {
          // 首页日期与服务端「今天」同源，设备时区不再参与判断。
          final serverDay = question.serverToday ?? question.questionDate;
          final nextDate =
              serverDay.isAfter(today.date) ? serverDay : today.date;
          _today = today.copyWith(
            date: nextDate,
            dailyQuestion: question,
            serverToday: _serverToday,
          );
        }
      }
      _question = question;
      _notify();
      return question;
    } on LightInteractionException catch (error) {
      _errorMessage = error.isRetryable ? 'load' : null;
      _notify();
      return null;
    }
  }

  Future<AnswerSubmitOutcome> submitAnswer(String answer) async {
    final spaceId = _spaceId;
    final question = _question;
    if (spaceId == null || question == null) {
      return AnswerSubmitOutcome.failed;
    }
    if (_submittingAnswer) return AnswerSubmitOutcome.failed;
    _submittingAnswer = true;
    _notify();
    try {
      final result = await _repository.submitAnswer(
        coupleSpaceId: spaceId,
        questionDate: question.questionDate,
        answer: answer,
      );
      // 提交响应已带回 answered_count / unlocked / server_today，
      // 不再无条件 fetchQuestion + realtime 刷新（原来一次提交最多 3 次读写）。
      _serverToday = result.serverToday ?? _serverToday;
      final current = _question;
      final sameDay = current != null &&
          current.dateKey == lightInteractionDateKey(result.questionDate);
      if (current != null && sameDay) {
        if (result.unlocked && !current.unlocked) {
          // 只有「刚刚双双作答解锁」这一刻才需要取回伴侣的答案。
          await fetchQuestion(onDate: current.questionDate);
        } else {
          final mine = DailyQuestion(
            questionDate: current.questionDate,
            questionId: current.questionId,
            prompt: current.prompt,
            myAnswer: answer,
            partnerAnswer: current.partnerAnswer,
            unlocked: current.unlocked,
            answeredCount: result.answeredCount,
            serverToday: _serverToday,
            isToday: current.isToday,
            canAnswer: current.canAnswer,
            canEdit: true,
            spaceReady: current.spaceReady,
            hasQuestion: current.hasQuestion,
            commentCount: current.commentCount,
            hasComments: current.hasComments,
          );
          _question = mine;
          final today = _today;
          if (today != null) {
            _today = today.copyWith(
              dailyQuestion: mine,
              serverToday: _serverToday,
            );
          }
        }
      }
      if (result.dateStale) {
        // 跨过了上海的日界：下次刷新会给出新一天的题目。
        unawaited(refresh());
      }
      return result.unlocked
          ? AnswerSubmitOutcome.unlocked
          : AnswerSubmitOutcome.submitted;
    } on LightInteractionException catch (error) {
      switch (error.kind) {
        case LightInteractionFailureKind.answersLocked:
          return AnswerSubmitOutcome.alreadyUnlocked;
        case LightInteractionFailureKind.notMember:
          return AnswerSubmitOutcome.notMember;
        default:
          return AnswerSubmitOutcome.failed;
      }
    } finally {
      _submittingAnswer = false;
      _notify();
    }
  }

  /// Submits an answer for an explicit date (late answers and edits).
  ///
  /// The caller is responsible for refreshing the day/home state afterwards;
  /// this updates the authoritative server date so the UI can detect a
  /// midnight crossing.
  Future<DailyAnswerResult?> submitAnswerForDate({
    required DateTime questionDate,
    required String answer,
  }) async {
    final spaceId = _spaceId;
    if (spaceId == null) return null;
    if (_submittingAnswer) return null;
    _submittingAnswer = true;
    _notify();
    try {
      final result = await _repository.submitAnswer(
        coupleSpaceId: spaceId,
        questionDate: questionDate,
        answer: answer,
      );
      _serverToday = result.serverToday ?? _serverToday;
      if (result.dateStale) {
        unawaited(refresh());
      }
      return result;
    } finally {
      _submittingAnswer = false;
      _notify();
    }
  }

  Future<List<DailyQuestion>> loadHistory({int limit = 20}) async {
    final spaceId = _spaceId;
    if (spaceId == null) return const <DailyQuestion>[];
    try {
      final history = await _repository.fetchHistory(spaceId, limit: limit);
      _history = history;
      _notify();
      return history;
    } on LightInteractionException {
      return _history;
    }
  }

  /// 往期分页：服务端游标，合并时按日期去重，首页（`before == null`）重置。
  Future<DailyQaHistoryPage?> loadHistoryPage({
    DateTime? before,
    int limit = 20,
    bool pendingOnly = false,
  }) async {
    final spaceId = _spaceId;
    if (spaceId == null) return null;
    final generation = _requestGeneration;
    _historyLoading = true;
    _notify();
    try {
      final page = await _repository.fetchHistoryPage(
        spaceId,
        beforeDate: before,
        limit: limit,
        pendingOnly: pendingOnly,
      );
      if (_disposed || generation != _requestGeneration) return _historyPage;
      final previous = before == null ? const <DailyQuestion>[] : _history;
      final merged = before == null
          ? page.items
          : <DailyQuestion>[
              ...previous,
              ...page.items.where(
                (item) => !previous.any((seen) => seen.dateKey == item.dateKey),
              ),
            ];
      final next = DailyQaHistoryPage(
        items: merged,
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
        pageSize: page.pageSize,
        serverToday: page.serverToday ?? _serverToday,
        pendingCount: page.pendingCount,
        spaceReady: page.spaceReady,
      );
      _historyPage = next;
      _history = merged;
      _serverToday = page.serverToday ?? _serverToday;
      _lateAnswerPendingCount = page.pendingCount;
      _spaceReady = page.spaceReady;
      _errorMessage = null;
      return next;
    } on LightInteractionException catch (error) {
      _errorMessage = error.isRetryable ? 'history' : null;
      return _historyPage;
    } finally {
      _historyLoading = false;
      _notify();
    }
  }

  /// 单日详情（含往期与评论可用性）。
  Future<DailyQaDay?> loadDay(DateTime date) async {
    final spaceId = _spaceId;
    if (spaceId == null) return null;
    try {
      final day = await _repository.fetchDay(spaceId, date);
      if (_disposed) return null;
      _serverToday = day.serverToday ?? _serverToday;
      return day;
    } on LightInteractionException catch (error) {
      _errorMessage = error.isRetryable ? 'history' : null;
      _notify();
      return null;
    }
  }

  /// 月份概览（日期浏览用）。
  Future<DailyQaMonth?> loadMonth({DateTime? monthStart}) async {
    final spaceId = _spaceId;
    if (spaceId == null) return null;
    try {
      final month = await _repository.fetchMonth(
        spaceId,
        monthStart: monthStart,
      );
      if (_disposed) return null;
      _serverToday = month.serverToday ?? _serverToday;
      return month;
    } on LightInteractionException catch (error) {
      _errorMessage = error.isRetryable ? 'history' : null;
      _notify();
      return null;
    }
  }

  /// 回到前台时核对服务端日期：超过 60 秒没刷新过才真的发请求。
  Future<void> onAppForeground() async {
    if (_spaceId == null || _disposed) return;
    final last = _lastLoadedAt;
    if (last == null ||
        DateTime.now().difference(last) > const Duration(seconds: 60)) {
      await refresh();
    }
  }

  // ── offline queue ────────────────────────────────────────────────────
  Future<void> _enqueue(String spaceId, PendingMiss miss) async {
    final items = await _pendingStore.read(spaceId);
    if (items == null) {
      // The queued blob is unreadable. Do not overwrite it with just this miss;
      // surface the failure instead of silently destroying earlier misses.
      debugPrint('[miss] enqueue skipped: stored queue unreadable');
      return;
    }
    if (items.any((item) => item.clientRequestId == miss.clientRequestId)) {
      return;
    }
    final next = [...items, miss];
    await _pendingStore.write(spaceId, next);
    _pendingCount = next.length;
    _schedulePendingRetry();
    _notify();
  }

  Future<void> _flushPending({String? spaceId}) async {
    final target = spaceId ?? _spaceId;
    if (target == null) return;
    final items = await _pendingStore.read(target);
    if (items == null) {
      // Unreadable queue: leave the stored bytes exactly as they are.
      debugPrint('[miss] flush skipped: stored queue unreadable');
      return;
    }
    if (items.isEmpty) {
      _pendingCount = 0;
      return;
    }
    final remaining = <PendingMiss>[];
    for (final item in items) {
      try {
        await _repository.sendMiss(
          coupleSpaceId: target,
          clientRequestId: item.clientRequestId,
          note: item.note,
        );
      } on LightInteractionException catch (error) {
        if (error.kind == LightInteractionFailureKind.rateLimited) {
          // A previous attempt reached the server; drop the duplicate.
          continue;
        }
        remaining.add(item);
      } catch (_) {
        remaining.add(item);
      }
    }
    await _pendingStore.write(target, remaining);
    _pendingCount = remaining.length;
    if (remaining.isNotEmpty) _schedulePendingRetry();
    _notify();
  }

  void _schedulePendingRetry() {
    if (_pendingRetry != null || _pendingCount == 0) return;
    _pendingRetry = Timer(const Duration(seconds: 30), () async {
      _pendingRetry = null;
      await _flushPending();
    });
  }

  // ── realtime ─────────────────────────────────────────────────────────
  void _startRealtime() {
    if (!realtimeEnabled || _spaceId == null || _channel != null) return;
    if (!_supabaseReady) return;
    try {
      final spaceId = _spaceId!;
      _channel = Supabase.instance.client
          .channel('light-interactions-$spaceId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'couple_misses',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'couple_space_id',
              value: spaceId,
            ),
            callback: (_) => _spawnRealtimeRefresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'couple_moods',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'couple_space_id',
              value: spaceId,
            ),
            callback: (_) => _spawnRealtimeRefresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'couple_qa_events',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'couple_space_id',
              value: spaceId,
            ),
            callback: (_) => _spawnRealtimeRefresh(),
          )
          .subscribe();
    } catch (_) {
      _channel = null;
    }
  }

  bool get _supabaseReady {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  void _stopRealtime() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        Supabase.instance.client.removeChannel(channel);
      } catch (_) {}
    }
  }

  void _spawnRealtimeRefresh() {
    if (_disposed || !realtimeEnabled) return;
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 400), () {
      final spaceId = _spaceId;
      if (spaceId != null) {
        load(spaceId, force: true);
      }
    });
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  void dispose() {
    _disposed = true;
    _realtimeDebounce?.cancel();
    _pendingRetry?.cancel();
    _dayBoundaryTimer?.cancel();
    _stopRealtime();
    _changes.close();
    super.dispose();
  }
}
