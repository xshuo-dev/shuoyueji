import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/data_export.dart';
import '../../data/export_data_source.dart';
import '../../data/export_pager.dart';
import '../../data/models/entry_comment.dart';
import '../../data/models/light_interactions.dart';
import '../../data/models/note_record.dart';
import '../../data/models/plan_record.dart';

enum ExportStatus { success, failed }

/// Outcome of one user-triggered export run.
///
/// A run only counts as success when every table was read to its end, every
/// attachment was written and the manifest says `complete: true`. A partial run
/// still returns whatever was written (so the user can inspect it) but
/// [isComplete] stays false and [ExportOutcome.problems] says why.
@immutable
class ExportOutcome {
  const ExportOutcome._({
    required this.status,
    this.bundle,
    this.result,
    this.error,
    this.problems = const [],
  });

  const ExportOutcome.success(
    ExportBundle bundle,
    ExportResult result, {
    List<String> problems = const [],
  }) : this._(
         status: ExportStatus.success,
         bundle: bundle,
         result: result,
         problems: problems,
       );

  const ExportOutcome.failed(String error)
    : this._(status: ExportStatus.failed, error: error);

  final ExportStatus status;
  final ExportBundle? bundle;
  final ExportResult? result;
  final String? error;

  /// Machine-readable reasons the bundle is not the whole story, e.g.
  /// `notes:failure`, `daily_qa:maxPages`, `attachments:missing:2`.
  final List<String> problems;

  bool get isSuccess => status == ExportStatus.success;

  bool get isComplete =>
      isSuccess && (result?.completeness.complete ?? false) && problems.isEmpty;
}

/// Reads every kind of record the couple owns (paged to the end), downloads the
/// note images, and writes one private export folder.
///
/// What it deliberately does *not* do:
/// * read `couple_daily_answers` directly — the daily-QA history comes from the
///   RPC, so a locked partner answer never leaves the database;
/// * write anything back — the app has no restore path;
/// * copy bytes into a public directory — everything lands under the app's
///   private documents directory, and the manifest says so in plain words.
class MemoryExportFlow {
  MemoryExportFlow({
    MemoryExportDataSource? dataSource,
    DateTime Function()? clock,
    this.root,
  }) : _dataSource = dataSource ?? SupabaseMemoryExportDataSource(),
       _clock = clock ?? DateTime.now;

  final MemoryExportDataSource _dataSource;
  final DateTime Function() _clock;
  final Directory? root;

  Future<ExportOutcome> run({required String spaceId, String? selfProfileId}) async {
    if (spaceId.isEmpty) {
      return const ExportOutcome.failed('missing_couple_space');
    }

    final problems = <String>[];
    final exportedCounts = <String, int>{};
    final pageCounts = <String, int>{};
    final duplicateCounts = <String, int>{};

    Future<PagedFetch<T>?> read<T>(
      String kind,
      Future<PagedFetch<T>> Function(String spaceId) load,
    ) async {
      try {
        final fetch = await load(spaceId);
        pageCounts[kind] = fetch.pages;
        exportedCounts[kind] = fetch.count;
        if (fetch.duplicates > 0) duplicateCounts[kind] = fetch.duplicates;
        if (!fetch.complete) {
          problems.add('$kind:${fetch.stop.name}');
        }
        return fetch;
      } catch (error) {
        problems.add('$kind:failed');
        debugPrint('[export] $kind failed: ${error.runtimeType}');
        return null;
      }
    }

    try {
      final notesFetch = await read<NoteRecord>('notes', _dataSource.loadNotes);
      final plansFetch = await read<PlanRecord>('plans', _dataSource.loadPlans);
      final commentsFetch = await read<EntryComment>(
        'comments',
        _dataSource.loadComments,
      );
      final anniversariesFetch = await read<ExportAnniversary>(
        'anniversaries',
        _dataSource.loadAnniversaries,
      );
      final dailyQaFetch = await read<DailyQuestion>(
        'daily_qa',
        _dataSource.loadDailyQa,
      );

      final completeness = ExportCompleteness(
        complete: problems.isEmpty,
        problems: List<String>.unmodifiable(problems),
        exportedCounts: Map<String, int>.unmodifiable(exportedCounts),
        pageCounts: Map<String, int>.unmodifiable(pageCounts),
        duplicateCounts: Map<String, int>.unmodifiable(duplicateCounts),
      );

      final bundle = MemoryExportBuilder.build(
        spaceId: spaceId,
        exportedAt: _clock(),
        notes: notesFetch?.items ?? const <NoteRecord>[],
        plans: plansFetch?.items ?? const <PlanRecord>[],
        comments: commentsFetch?.items ?? const <EntryComment>[],
        anniversaries:
            anniversariesFetch?.items ?? const <ExportAnniversary>[],
        dailyQa: dailyQaFetch?.items ?? const <DailyQuestion>[],
        dailyQaAuthorId: selfProfileId,
        completeness: completeness,
      );

      final result = await MemoryExportBuilder.write(
        bundle: bundle,
        root: root,
        loadAttachment: _dataSource.loadAttachment,
      );

      return ExportOutcome.success(
        bundle,
        result,
        problems: List<String>.unmodifiable(result.completeness.problems),
      );
    } catch (error) {
      debugPrint('[export] failed: ${error.runtimeType}');
      return const ExportOutcome.failed('export_failed');
    }
  }
}
