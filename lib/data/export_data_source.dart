import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/supabase_config.dart';
import 'export_pager.dart';
import 'media_cache.dart';
import 'models/entry_comment.dart';
import 'models/light_interactions.dart';
import 'models/note_record.dart';
import 'models/plan_record.dart';
import 'note_image_storage.dart';

/// One anniversary row, reduced to what an export needs.
@immutable
class ExportAnniversary {
  const ExportAnniversary({
    required this.id,
    required this.type,
    required this.title,
    required this.date,
    required this.isCustom,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String type;
  final String title;
  final DateTime date;
  final bool isCustom;
  final DateTime createdAt;
  final DateTime updatedAt;

  static ExportAnniversary? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final title = json['title'] as String?;
    final date = DateTime.tryParse(json['date'] as String? ?? '');
    if (id == null || title == null || date == null) return null;
    return ExportAnniversary(
      id: id,
      type: json['type'] as String? ?? 'custom',
      title: title,
      date: DateTime(date.year, date.month, date.day),
      isCustom: json['is_custom'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Read side of an export: every table the app is allowed to read for the
/// current account and couple space, paged to the end.
///
/// Implementations must respect RLS — the export never widens what the signed
/// in user can already see, and it never touches the daily-question answer
/// table directly (the RPC hides a partner's answer while it is locked).
abstract class MemoryExportDataSource {
  Future<PagedFetch<NoteRecord>> loadNotes(String spaceId);

  Future<PagedFetch<PlanRecord>> loadPlans(String spaceId);

  Future<PagedFetch<EntryComment>> loadComments(String spaceId);

  Future<PagedFetch<ExportAnniversary>> loadAnniversaries(String spaceId);

  Future<PagedFetch<DailyQuestion>> loadDailyQa(String spaceId);

  /// Downloads the bytes of one Storage object. Returns null when the object is
  /// gone or the signed URL could not be minted.
  Future<Uint8List?> loadAttachment(String objectPath);
}

/// Supabase-backed data source used by the app.
class SupabaseMemoryExportDataSource implements MemoryExportDataSource {
  SupabaseMemoryExportDataSource({
    SupabaseClient? client,
    this.pageSize = ExportPager.defaultPageSize,
    this.attachmentBucket = NoteImageStorage.bucket,
    MediaCache? mediaCache,
  }) : _client = client ?? Supabase.instance.client,
       _mediaCache = mediaCache ?? MediaCache.shared;

  final SupabaseClient _client;
  final int pageSize;
  final String attachmentBucket;
  final MediaCache _mediaCache;

  @override
  Future<PagedFetch<NoteRecord>> loadNotes(String spaceId) {
    return ExportPager.fetchAll<NoteRecord>(
      pageSize: pageSize,
      idOf: (note) => note.id,
      fetch: ({required int limit, required int offset}) async {
        final rows = await _client
            .from('notes')
            .select()
            .eq('couple_space_id', spaceId)
            .isFilter('deleted_at', null)
            .order('authored_at', ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + limit);
        final list = (rows as List).cast<Map<String, dynamic>>();
        return ExportPage<NoteRecord>(
          items: list
              .take(limit)
              .map(NoteRecord.fromJson)
              .toList(),
          hasMore: list.length > limit,
        );
      },
    );
  }

  @override
  Future<PagedFetch<PlanRecord>> loadPlans(String spaceId) {
    return ExportPager.fetchAll<PlanRecord>(
      pageSize: pageSize,
      idOf: (plan) => plan.id,
      fetch: ({required int limit, required int offset}) async {
        final rows = await _client
            .from('plans')
            .select()
            .eq('couple_space_id', spaceId)
            .isFilter('deleted_at', null)
            .order('created_at', ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + limit);
        final list = (rows as List).cast<Map<String, dynamic>>();
        return ExportPage<PlanRecord>(
          items: list
              .take(limit)
              .map(PlanRecord.fromJson)
              .toList(),
          hasMore: list.length > limit,
        );
      },
    );
  }

  @override
  Future<PagedFetch<EntryComment>> loadComments(String spaceId) {
    return ExportPager.fetchAll<EntryComment>(
      pageSize: pageSize,
      idOf: (comment) => comment.id,
      fetch: ({required int limit, required int offset}) async {
        final rows = await _client
            .from('entry_comments')
            .select()
            .eq('couple_space_id', spaceId)
            .isFilter('deleted_at', null)
            .order('created_at', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + limit);
        final list = (rows as List).cast<Map<String, dynamic>>();
        return ExportPage<EntryComment>(
          items: list.take(limit).map(EntryComment.fromJson).toList(),
          hasMore: list.length > limit,
        );
      },
    );
  }

  @override
  Future<PagedFetch<ExportAnniversary>> loadAnniversaries(String spaceId) {
    return ExportPager.fetchAll<ExportAnniversary>(
      pageSize: pageSize,
      idOf: (row) => row.id,
      fetch: ({required int limit, required int offset}) async {
        final rows = await _client
            .from('anniversaries')
            .select()
            .eq('couple_space_id', spaceId)
            .order('date', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + limit);
        final list = (rows as List).cast<Map<String, dynamic>>();
        return ExportPage<ExportAnniversary>(
          items: list
              .take(limit)
              .map(ExportAnniversary.fromJson)
              .whereType<ExportAnniversary>()
              .toList(),
          hasMore: list.length > limit,
        );
      },
    );
  }

  /// The daily Q&A history comes from the RPC, which already restricts a
  /// partner's answer to unlocked days. Paging uses the RPC's own cursor rather
  /// than an offset, so a row inserted by the other phone cannot shift the page.
  @override
  Future<PagedFetch<DailyQuestion>> loadDailyQa(String spaceId) async {
    final items = <DailyQuestion>[];
    final seen = <String>{};
    var pages = 0;
    var duplicates = 0;
    DateTime? cursor;

    while (pages < ExportPager.defaultMaxPages) {
      Map<String, dynamic> page;
      try {
        final response = await _client.rpc<dynamic>(
          'list_daily_qa_history_page',
          params: {
            'p_couple_space_id': spaceId,
            'p_before_date': cursor == null
                ? null
                : '${cursor.year.toString().padLeft(4, '0')}-'
                    '${cursor.month.toString().padLeft(2, '0')}-'
                    '${cursor.day.toString().padLeft(2, '0')}',
            'p_limit': 60,
          },
        );
        page = (response as Map).cast<String, dynamic>();
      } catch (error) {
        return PagedFetch<DailyQuestion>(
          items: List<DailyQuestion>.unmodifiable(items),
          pages: pages,
          stop: ExportPagingStop.failure,
          duplicates: duplicates,
          failure: error,
        );
      }
      pages += 1;

      final rawItems = (page['items'] as List?) ?? const [];
      var added = 0;
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final json = raw.cast<String, dynamic>();
        final question = DailyQuestion.fromHistoryJson(json);
        if (seen.add(
          '${question.questionDate.year}-${question.questionDate.month}-'
          '${question.questionDate.day}',
        )) {
          items.add(question);
          added += 1;
        } else {
          duplicates += 1;
        }
      }

      final nextCursor = DateTime.tryParse(page['next_cursor'] as String? ?? '');
      final hasMore = page['has_more'] as bool? ?? false;
      if (!hasMore || nextCursor == null) {
        return PagedFetch<DailyQuestion>(
          items: List<DailyQuestion>.unmodifiable(items),
          pages: pages,
          stop: ExportPagingStop.end,
          duplicates: duplicates,
        );
      }
      if (added == 0 && rawItems.isNotEmpty) {
        return PagedFetch<DailyQuestion>(
          items: List<DailyQuestion>.unmodifiable(items),
          pages: pages,
          stop: ExportPagingStop.noProgress,
          duplicates: duplicates,
        );
      }
      cursor = nextCursor;
    }

    return PagedFetch<DailyQuestion>(
      items: List<DailyQuestion>.unmodifiable(items),
      pages: pages,
      stop: ExportPagingStop.maxPages,
      duplicates: duplicates,
    );
  }

  @override
  Future<Uint8List?> loadAttachment(String objectPath) async {
    try {
      return await _mediaCache.bytes(
        bucket: attachmentBucket,
        objectPath: objectPath,
      );
    } catch (error) {
      debugPrint('[export] attachment failed: ${error.runtimeType}');
      return null;
    }
  }

  /// Kept so a future diagnostics screen can show which project an export read.
  String get projectUrl => SupabaseConfig.url;
}
