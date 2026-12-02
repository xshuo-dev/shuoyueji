import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backup_restore.dart';
import 'backup_restore_plan.dart';

/// The Supabase table a restore writes into, mapped from [RestoreKind].
String? restoreTableFor(RestoreKind kind) => switch (kind) {
  RestoreKind.note => 'notes',
  RestoreKind.plan => 'plans',
  RestoreKind.comment => 'entry_comments',
  RestoreKind.anniversary => 'anniversaries',
  // Daily-question rows are anchored to a server-chosen question per day. A
  // restore cannot recreate that anchor without risking a duplicate day, so
  // this kind is reported instead of being written or faked.
  RestoreKind.dailyQa => null,
  RestoreKind.unknown => null,
};

/// Reads which ids already exist so a restore is idempotent and never
/// overwrites a live row.
class SupabaseRestoreInventory implements RestoreInventory {
  SupabaseRestoreInventory({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const int _page = 1000;

  @override
  Future<Set<String>> existingIds(String spaceId, RestoreKind kind) async {
    final table = restoreTableFor(kind);
    if (table == null) return const <String>{};

    final ids = <String>{};
    var offset = 0;
    while (true) {
      final rows = await _client
          .from(table)
          .select('id')
          .eq('couple_space_id', spaceId)
          .range(offset, offset + _page - 1);
      final page = (rows as List).cast<Map<String, dynamic>>();
      for (final row in page) {
        final id = row['id'];
        if (id is String) ids.add(id);
      }
      if (page.length < _page) break;
      offset += _page;
    }
    return ids;
  }
}

/// Writes a restore into Supabase and can undo the rows it created.
///
/// Every insert is scoped to the active couple space and the signed-in profile
/// and is idempotent: a `23505` means "already there" and counts as skipped,
/// never as a failure.
///
/// Rollback note: the shared tables grant **no DELETE policy** (the product
/// deletes softly). So [rollback] stamps `deleted_at` on the rows this run
/// created, which is the only mechanism the schema allows. It removes them from
/// every read path; the rows stay as tombstones until the existing
/// `destroy_deleted_entry_content` job clears their content.
class SupabaseRestoreSink implements RestoreSink {
  SupabaseRestoreSink({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<String?> insert({
    required String spaceId,
    required String selfProfileId,
    required BackupRecord record,
  }) async {
    final table = restoreTableFor(record.kind);
    if (table == null) return null;
    final payload = _payloadFor(
      spaceId: spaceId,
      selfProfileId: selfProfileId,
      record: record,
    );
    if (payload == null) return null;

    try {
      final rows = await _client.from(table).insert(payload).select('id');
      final list = (rows as List).cast<Map<String, dynamic>>();
      if (list.isEmpty) return null;
      final rowId = list.first['id'];
      if (rowId is! String) return null;
      return '${record.kind.name}:$rowId';
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        // Already present: a repeated import is a no-op, not a failure.
        debugPrint('[restore] ${record.kind.name} already present');
        return null;
      }
      rethrow;
    }
  }

  /// Builds the row for one kind, or null when the record cannot be written
  /// safely (a required column is missing).
  Map<String, dynamic>? _payloadFor({
    required String spaceId,
    required String selfProfileId,
    required BackupRecord record,
  }) {
    switch (record.kind) {
      case RestoreKind.note:
        final body = record.body;
        if (body == null) return null;
        return <String, dynamic>{
          'id': record.id,
          'couple_space_id': spaceId,
          'author_profile_id': record.authorProfileId ?? selfProfileId,
          'body': body,
          'authored_at': record.occurredAt.toIso8601String(),
          'author_local_date': _dateOnly(record.occurredAt),
          'image_paths': record.images,
        };
      case RestoreKind.plan:
        final title = record.title;
        if (title == null || title.trim().isEmpty) return null;
        return <String, dynamic>{
          'id': record.id,
          'couple_space_id': spaceId,
          'created_by': record.authorProfileId ?? selfProfileId,
          'title': title,
          'body': record.body,
          'status': _planStatus(record.status),
          'created_at': record.occurredAt.toIso8601String(),
        };
      case RestoreKind.comment:
        final body = record.body;
        final entryType = record.extra['entry_type'];
        final entryId = record.extra['entry_id'];
        if (body == null || entryType is! String || entryId is! String) {
          return null;
        }
        return <String, dynamic>{
          'id': record.id,
          'couple_space_id': spaceId,
          'entry_type': entryType,
          'entry_id': entryId,
          'author_profile_id': record.authorProfileId ?? selfProfileId,
          'body': body,
          'created_at': record.occurredAt.toIso8601String(),
          if (record.parentId != null) 'parent_comment_id': record.parentId,
          if (record.replyToProfileId != null)
            'reply_to_profile_id': record.replyToProfileId,
          if (record.questionDate != null) 'question_date': record.questionDate,
        };
      case RestoreKind.anniversary:
        final title = record.title;
        final type = record.extra['type'];
        final date = record.extra['date'];
        if (title == null || type is! String || date is! String) return null;
        return <String, dynamic>{
          'couple_space_id': spaceId,
          'type': type,
          'title': title,
          'date': date,
          'is_custom': record.extra['is_custom'] == true,
        };
      case RestoreKind.dailyQa:
      case RestoreKind.unknown:
        return null;
    }
  }

  static String _planStatus(String? status) {
    const allowed = {'idea', 'planned', 'done', 'archived'};
    if (status != null && allowed.contains(status)) return status;
    return 'idea';
  }

  static String _dateOnly(DateTime instant) {
    final local = instant.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }

  @override
  Future<void> rollback(String spaceId, List<String> createdRowIds) async {
    final stamp = DateTime.now().toUtc().toIso8601String();
    for (final token in createdRowIds.reversed) {
      final split = token.indexOf(':');
      if (split <= 0) continue;
      final kind = restoreKindFrom(token.substring(0, split));
      final id = token.substring(split + 1);
      final table = restoreTableFor(kind);
      if (table == null) continue;

      // Anniversaries have no client id, so they can only be matched by their
      // business fields; leaving them is reported rather than guessed.
      if (kind == RestoreKind.anniversary) {
        debugPrint('[restore] anniversary rollback unsupported for $id');
        continue;
      }
      try {
        await _client
            .from(table)
            .update({'deleted_at': stamp})
            .eq('id', id)
            .eq('couple_space_id', spaceId);
      } catch (error) {
        debugPrint('[restore] rollback $table failed: ${error.runtimeType}');
        rethrow;
      }
    }
  }
}
