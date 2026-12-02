import 'package:flutter/foundation.dart';

import '../../data/models/note_record.dart';
import '../../data/models/plan_record.dart';

/// Scope of a local memory search. Everything runs on device — no query text
/// ever leaves the app.
enum MemorySearchType { all, note, plan }

/// Date window presets used by the search UI.
enum MemorySearchRange { any, last7Days, last30Days, thisYear }

/// A single normalized search hit, rendered by the memory search screen.
@immutable
class MemorySearchHit {
  const MemorySearchHit({
    required this.id,
    required this.type,
    required this.title,
    required this.snippet,
    required this.date,
    this.status,
    this.hasImages = false,
  });

  final String id;
  final MemorySearchType type;
  final String title;
  final String snippet;
  final DateTime date;
  final String? status;
  final bool hasImages;

  bool get isNote => type == MemorySearchType.note;

  @override
  bool operator ==(Object other) =>
      other is MemorySearchHit && other.id == id && other.type == type;

  @override
  int get hashCode => Object.hash(id, type);
}

/// Immutable query description for [MemorySearch.run].
@immutable
class MemorySearchQuery {
  const MemorySearchQuery({
    this.keyword = '',
    this.type = MemorySearchType.all,
    this.range = MemorySearchRange.any,
    this.from,
    this.to,
  });

  final String keyword;
  final MemorySearchType type;
  final MemorySearchRange range;
  final DateTime? from;
  final DateTime? to;

  bool get hasFilters =>
      keyword.trim().isNotEmpty ||
      type != MemorySearchType.all ||
      range != MemorySearchRange.any;

  MemorySearchQuery copyWith({
    String? keyword,
    MemorySearchType? type,
    MemorySearchRange? range,
    DateTime? from,
    DateTime? to,
  }) {
    return MemorySearchQuery(
      keyword: keyword ?? this.keyword,
      type: type ?? this.type,
      range: range ?? this.range,
      from: from ?? this.from,
      to: to ?? this.to,
    );
  }
}

/// Memories that happened on the same month/day in an earlier year.
@immutable
class MemoryOnThisDay {
  const MemoryOnThisDay({required this.yearsAgo, required this.hits});

  final int yearsAgo;
  final List<MemorySearchHit> hits;

  bool get isEmpty => hits.isEmpty;
}

/// Converts an instant to the calendar day used by the product (Asia/Shanghai).
DateTime shanghaiDay(DateTime instant) {
  final shifted = instant.toUtc().add(const Duration(hours: 8));
  return DateTime(shifted.year, shifted.month, shifted.day);
}

/// Pure, dependency-free memory search used by the v0.5.0 search experience.
///
/// Notes and plans are matched on their text; the partner's private data is
/// never involved because both lists are already RLS-scoped for the active
/// couple space. Comments are intentionally out of scope in this version.
class MemorySearch {
  const MemorySearch._();

  static const int defaultLimit = 80;

  static List<MemorySearchHit> run({
    required Iterable<NoteRecord> notes,
    required Iterable<PlanRecord> plans,
    required MemorySearchQuery query,
    required DateTime now,
    int limit = defaultLimit,
  }) {
    final window = _window(query, now);
    final tokens = _tokens(query.keyword);
    final hits = <MemorySearchHit>[];

    if (query.type != MemorySearchType.plan) {
      for (final note in notes) {
        if (note.deletedAt != null) continue;
        final day = shanghaiDay(note.authoredAt);
        if (!_inWindow(day, window)) continue;
        final score = _score(tokens, note.body);
        if (score == 0) continue;
        hits.add(
          MemorySearchHit(
            id: note.id,
            type: MemorySearchType.note,
            title: _firstLine(note.body, fallback: '随记'),
            snippet: _snippet(note.body, tokens),
            date: day,
            hasImages: note.imagePaths.isNotEmpty,
            status: '$score',
          ),
        );
      }
    }

    if (query.type != MemorySearchType.note) {
      for (final plan in plans) {
        if (plan.deletedAt != null) continue;
        final day = shanghaiDay(plan.createdAt);
        if (!_inWindow(day, window)) continue;
        final haystack = '${plan.title}\n${plan.body ?? ''}';
        final score = _score(tokens, haystack);
        if (score == 0) continue;
        hits.add(
          MemorySearchHit(
            id: plan.id,
            type: MemorySearchType.plan,
            title: plan.title,
            snippet: _snippet(plan.body ?? plan.title, tokens),
            date: day,
            status: '$score',
          ),
        );
      }
    }

    hits.sort((a, b) {
      final byScore = _scoreOf(b).compareTo(_scoreOf(a));
      if (byScore != 0) return byScore;
      return b.date.compareTo(a.date);
    });
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  /// Notes/plans created on the same month/day 1..[maxYears] years ago.
  static List<MemoryOnThisDay> onThisDay({
    required Iterable<NoteRecord> notes,
    required Iterable<PlanRecord> plans,
    required DateTime now,
    int maxYears = 5,
  }) {
    final today = shanghaiDay(now);
    final all = run(
      notes: notes,
      plans: plans,
      query: const MemorySearchQuery(),
      now: now,
      limit: 500,
    );
    final result = <MemoryOnThisDay>[];
    for (var back = 1; back <= maxYears; back++) {
      final year = today.year - back;
      final target = _sameDayInYear(today.month, today.day, year);
      if (target == null) continue;
      final hits = all.where((hit) => isSameDay(hit.date, target)).toList();
      if (hits.isEmpty) continue;
      result.add(MemoryOnThisDay(yearsAgo: back, hits: hits));
    }
    return result;
  }

  /// Memories near an anniversary day (same month/day, ±[windowDays], all years).
  static List<MemorySearchHit> aroundAnniversary({
    required Iterable<NoteRecord> notes,
    required Iterable<PlanRecord> plans,
    required DateTime anniversary,
    required DateTime now,
    int windowDays = 7,
  }) {
    final anchor = DateTime(2000, anniversary.month, anniversary.day);
    final all = run(
      notes: notes,
      plans: plans,
      query: const MemorySearchQuery(),
      now: now,
      limit: 500,
    );
    final matches = all.where((hit) {
      final candidate = DateTime(2000, hit.date.month, hit.date.day);
      final raw = candidate.difference(anchor).inDays.abs();
      final wrapped = raw > 180 ? 365 - raw : raw;
      return wrapped <= windowDays;
    }).toList();
    matches.sort((a, b) => b.date.compareTo(a.date));
    return matches;
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  // ── internals ──────────────────────────────────────────────────────────

  static int _scoreOf(MemorySearchHit hit) =>
      int.tryParse(hit.status ?? '') ?? 0;

  static List<String> _tokens(String keyword) {
    final normalized = keyword.trim().toLowerCase();
    if (normalized.isEmpty) return const [];
    return normalized
        .split(RegExp(r'[\s,，。;；]+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);
  }

  /// 0 means "no match"; an empty query matches everything with score 1.
  static int _score(List<String> tokens, String haystack) {
    if (tokens.isEmpty) return 1;
    final lower = haystack.toLowerCase();
    var score = 0;
    for (final token in tokens) {
      final at = lower.indexOf(token);
      if (at < 0) return 0;
      // Earlier matches score higher, so the list feels relevance-ordered.
      score += at == 0 ? 400 : (1000 - at).clamp(1, 399);
    }
    return score;
  }

  static ({DateTime? from, DateTime? to}) _window(
    MemorySearchQuery query,
    DateTime now,
  ) {
    if (query.range == MemorySearchRange.any) {
      return (from: query.from, to: query.to);
    }
    final today = shanghaiDay(now);
    switch (query.range) {
      case MemorySearchRange.last7Days:
        return (from: today.subtract(const Duration(days: 6)), to: today);
      case MemorySearchRange.last30Days:
        return (from: today.subtract(const Duration(days: 29)), to: today);
      case MemorySearchRange.thisYear:
        return (from: DateTime(today.year, 1, 1), to: today);
      case MemorySearchRange.any:
        return (from: query.from, to: query.to);
    }
  }

  static bool _inWindow(DateTime day, ({DateTime? from, DateTime? to}) window) {
    final from = window.from;
    final to = window.to;
    if (from != null &&
        day.isBefore(DateTime(from.year, from.month, from.day))) {
      return false;
    }
    if (to != null && day.isAfter(DateTime(to.year, to.month, to.day))) {
      return false;
    }
    return true;
  }

  static DateTime? _sameDayInYear(int month, int day, int year) {
    final lastDay = DateTime(year, month + 1, 0).day;
    if (day > lastDay) return null; // Feb 29 in a non-leap year.
    return DateTime(year, month, day);
  }

  static String _firstLine(String body, {required String fallback}) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return fallback;
    final idx = trimmed.indexOf('\n');
    final line = idx < 0 ? trimmed : trimmed.substring(0, idx);
    return line.length <= 28 ? line : '${line.substring(0, 28)}…';
  }

  static String _snippet(String body, List<String> tokens) {
    final flat = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return '';
    if (tokens.isEmpty) {
      return flat.length <= 60 ? flat : '${flat.substring(0, 60)}…';
    }
    final lower = flat.toLowerCase();
    var index = -1;
    for (final token in tokens) {
      index = lower.indexOf(token);
      if (index >= 0) break;
    }
    if (index < 0) {
      return flat.length <= 60 ? flat : '${flat.substring(0, 60)}…';
    }
    final start = (index - 18).clamp(0, flat.length);
    final end = (start + 64).clamp(0, flat.length);
    final prefix = start > 0 ? '…' : '';
    final suffix = end < flat.length ? '…' : '';
    return '$prefix${flat.substring(start, end)}$suffix';
  }
}
