import 'dart:async';

import 'package:flutter/foundation.dart';

import 'backup_restore.dart';

/// What a restore would do to one kind, before anything is written.
@immutable
class RestoreKindPlan {
  const RestoreKindPlan({
    required this.kind,
    required this.total,
    required this.toInsert,
    required this.alreadyPresent,
    required this.skippedInvalid,
  });

  final RestoreKind kind;
  final int total;
  final int toInsert;

  /// Records whose id already exists in this space. A restore never overwrites
  /// them: that is what keeps a repeated import idempotent and non-destructive.
  final int alreadyPresent;
  final int skippedInvalid;
}

/// The complete, user-reviewable description of one restore.
@immutable
class BackupRestorePlan {
  const BackupRestorePlan({
    required this.spaceId,
    required this.backupSpaceId,
    required this.exportedAt,
    required this.appVersion,
    required this.kinds,
    required this.attachmentCount,
    required this.missingAttachmentCount,
    required this.unknownKinds,
    required this.invalidEntries,
    required this.records,
  });

  final String spaceId;
  final String backupSpaceId;
  final DateTime exportedAt;
  final String appVersion;
  final List<RestoreKindPlan> kinds;
  final int attachmentCount;
  final int missingAttachmentCount;
  final Map<String, int> unknownKinds;
  final int invalidEntries;

  /// The records that would actually be inserted, in the backup's own order.
  final List<BackupRecord> records;

  int get totalToInsert =>
      kinds.fold(0, (sum, kind) => sum + kind.toInsert);

  int get totalAlreadyPresent =>
      kinds.fold(0, (sum, kind) => sum + kind.alreadyPresent);

  bool get hasAnythingToWrite => totalToInsert > 0;

  /// True when the backup was taken from a different couple space. The UI must
  /// surface this: importing another space's records is usually a mistake.
  bool get isForeignSpace =>
      backupSpaceId.isNotEmpty && backupSpaceId != spaceId;

  List<String> get warnings {
    final out = <String>[];
    if (isForeignSpace) out.add('foreign_space');
    if (invalidEntries > 0) out.add('invalid_entries:$invalidEntries');
    if (missingAttachmentCount > 0) {
      out.add('missing_attachments:$missingAttachmentCount');
    }
    for (final entry in unknownKinds.entries) {
      out.add('unknown_kind:${entry.key}:${entry.value}');
    }
    return out;
  }
}

/// Read side the planner needs: which ids already exist in a space.
abstract class RestoreInventory {
  /// Returns the set of ids already present for [kind] in [spaceId].
  Future<Set<String>> existingIds(String spaceId, RestoreKind kind);
}

/// Write side: inserts records and can undo a partial run.
abstract class RestoreSink {
  /// Inserts one record and returns the row id it created, or null when the
  /// row already exists (treated as "present", not as a failure).
  Future<String?> insert({
    required String spaceId,
    required String selfProfileId,
    required BackupRecord record,
  });

  /// Removes rows created during the current run so a failed import leaves no
  /// half-written data behind.
  Future<void> rollback(String spaceId, List<String> createdRowIds);
}

enum RestoreOutcome { success, failed, rolledBack }

@immutable
class BackupRestoreReport {
  const BackupRestoreReport({
    required this.outcome,
    required this.inserted,
    required this.failed,
    required this.createdRowIds,
    required this.errorCode,
    this.rollbackErrors = 0,
  });

  final RestoreOutcome outcome;
  final Map<RestoreKind, int> inserted;
  final Map<RestoreKind, int> failed;
  final List<String> createdRowIds;
  final String? errorCode;
  final int rollbackErrors;

  int get insertedTotal =>
      inserted.values.fold(0, (sum, value) => sum + value);

  int get failedTotal => failed.values.fold(0, (sum, value) => sum + value);

  bool get isSuccess => outcome == RestoreOutcome.success;
}

/// Builds the preview plan and executes it.
///
/// Guarantees:
///  * nothing is written before [buildPlan] has returned a plan the user saw;
///  * a record whose id already exists is skipped, never overwritten;
///  * any failure mid-run triggers [RestoreSink.rollback] for the rows this run
///    created, and the report says `rolledBack` instead of `success`.
class BackupRestorer {
  BackupRestorer({required this.inventory, required this.sink});

  final RestoreInventory inventory;
  final RestoreSink sink;

  static const int _maxInsertPerRun = 5000;

  Future<BackupRestorePlan> buildPlan({
    required String spaceId,
    required BackupCandidate candidate,
    int invalidEntries = 0,
  }) async {
    final attachments = candidate.attachments;
    final missing = attachments
        .where((attachment) => !BackupReader.attachmentMatches(attachment))
        .length;

    
    final kinds = <RestoreKindPlan>[];
    final insertable = <BackupRecord>[];

    for (final kind in RestoreKind.values) {
      if (kind == RestoreKind.unknown) continue;
      final all = candidate.entries.where((e) => e.kind == kind).toList();
      if (all.isEmpty) continue;

      Set<String> existing;
      try {
        existing = await inventory.existingIds(spaceId, kind);
      } catch (_) {
        // An unreadable inventory means we cannot prove absence. Treat every id
        // as present so a restore never risks duplicating a row.
        existing = all.map((e) => e.id).toSet();
      }

      final fresh = <BackupRecord>[];
      var present = 0;
      for (final record in all) {
        if (existing.contains(record.id)) {
          present++;
        } else {
          fresh.add(record);
        }
      }
      insertable.addAll(fresh);
      kinds.add(
        RestoreKindPlan(
          kind: kind,
          total: all.length,
          toInsert: fresh.length,
          alreadyPresent: present,
          skippedInvalid: 0,
        ),
      );
    }

    return BackupRestorePlan(
      spaceId: spaceId,
      backupSpaceId: candidate.exportedSpaceId,
      exportedAt: candidate.exportedAt,
      appVersion: candidate.appVersion,
      kinds: List<RestoreKindPlan>.unmodifiable(kinds),
      attachmentCount: attachments.length,
      missingAttachmentCount: missing,
      unknownKinds: Map<String, int>.unmodifiable(candidate.unknownKinds),
      invalidEntries: invalidEntries,
      records: List<BackupRecord>.unmodifiable(insertable),
    );
  }

  /// Writes [plan]. Never partially reports success.
  Future<BackupRestoreReport> execute({
    required BackupRestorePlan plan,
    required String selfProfileId,
    void Function(int done, int total)? onProgress,
  }) async {
    
    final inserted = <RestoreKind, int>{};
    final failed = <RestoreKind, int>{};
    final created = <String>[];

    if (plan.records.length > _maxInsertPerRun) {
      return BackupRestoreReport(
        outcome: RestoreOutcome.failed,
        inserted: inserted,
        failed: failed,
        createdRowIds: const [],
        errorCode: 'too_many_records',
      );
    }

    var done = 0;
    for (final record in plan.records) {
      try {
        final rowId = await sink.insert(
          spaceId: plan.spaceId,
          selfProfileId: selfProfileId,
          record: record,
        );
        if (rowId != null) {
          created.add(rowId);
          inserted[record.kind] = (inserted[record.kind] ?? 0) + 1;
        }
      } catch (error) {
        failed[record.kind] = (failed[record.kind] ?? 0) + 1;
        debugPrint('[restore] insert failed: ${error.runtimeType}');
        // Any single failure aborts the run: a partially restored couple space
        // is worse than an honest "nothing changed".
        var rollbackErrors = 0;
        try {
          await sink.rollback(plan.spaceId, List<String>.unmodifiable(created));
        } catch (rollbackError) {
          rollbackErrors++;
          debugPrint('[restore] rollback failed: ${rollbackError.runtimeType}');
        }
        return BackupRestoreReport(
          outcome: rollbackErrors == 0
              ? RestoreOutcome.rolledBack
              : RestoreOutcome.failed,
          inserted: inserted,
          failed: failed,
          createdRowIds: List<String>.unmodifiable(created),
          errorCode: 'insert_failed',
          rollbackErrors: rollbackErrors,
        );
      }
      done++;
      onProgress?.call(done, plan.records.length);
    }

    return BackupRestoreReport(
      outcome: RestoreOutcome.success,
      inserted: inserted,
      failed: failed,
      createdRowIds: List<String>.unmodifiable(created),
      errorCode: null,
    );
  }
}
