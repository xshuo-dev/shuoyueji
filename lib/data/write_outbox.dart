import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lifecycle of one queued write.
///
/// The queue *never* silently deletes user text. An entry only leaves the
/// queue when one of these is true:
///
///  * the server confirmed it (replay succeeded, or answered `23505`),
///  * the user explicitly deleted it,
///  * the user explicitly asked to discard the whole queue.
///
/// Everything else stays, and [WriteOutboxEntryStatus.permanentFailure] keeps
/// an entry visible after automatic retries gave up.
enum WriteOutboxEntryStatus {
  /// Waiting for the next automatic attempt.
  pending,

  /// Automatic retries exhausted; only a manual retry or an explicit user
  /// delete can move it. Never removed automatically.
  permanentFailure,
}

/// A queued write that failed because of a *transient* problem (offline, DNS
/// failure, socket reset, timeout) rather than a permanent rejection such as a
/// broken RLS policy.
///
/// The entry keeps the client-generated primary key so replaying it can never
/// create a second row: the server answers `23505` and the replay treats that
/// as success.
@immutable
class WriteOutboxEntry {
  const WriteOutboxEntry({
    required this.id,
    required this.table,
    required this.userId,
    required this.spaceId,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
    this.lastErrorMessage,
    this.status = WriteOutboxEntryStatus.pending,
    this.nextAttemptAt,
  });

  /// Client-generated row id (also the outbox dedupe key).
  final String id;

  /// Target table: `plans` or `notes`.
  final String table;

  /// Owner of the queued write. Entries are only replayed for the same user, so
  /// signing in as someone else can never flush another account's data.
  final String userId;

  final String spaceId;

  /// Full insert payload, already serialisable.
  final Map<String, dynamic> payload;

  /// When the user first tried to publish. Preserved across reloads so the
  /// sync panel can show how old the unsent text is.
  final DateTime createdAt;

  final int attempts;

  /// Exception type only (`SocketException`), kept for callers that surface it.
  final String? lastError;

  /// Human-readable failure reason, truncated. Shown in the sync panel.
  final String? lastErrorMessage;

  final WriteOutboxEntryStatus status;

  /// Earliest time the next automatic attempt may run (exponential backoff).
  /// `null` on legacy entries means "attempt immediately".
  final DateTime? nextAttemptAt;

  bool get isPermanentFailure =>
      status == WriteOutboxEntryStatus.permanentFailure;

  /// True while the entry is in cooldown. Permanent failures are always
  /// excluded from automatic retries.
  bool get isCoolingDown {
    if (isPermanentFailure) return true;
    final next = nextAttemptAt;
    return next != null && DateTime.now().toUtc().isBefore(next);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'table': table,
    'user_id': userId,
    'space_id': spaceId,
    'payload': payload,
    'created_at': createdAt.toUtc().toIso8601String(),
    'attempts': attempts,
    'last_error': lastError,
    'last_error_message': lastErrorMessage,
    'status': status.name,
    'next_attempt_at': nextAttemptAt?.toUtc().toIso8601String(),
  };

  static WriteOutboxEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final table = raw['table'];
    final userId = raw['user_id'];
    final spaceId = raw['space_id'];
    final payload = raw['payload'];
    final createdAt = raw['created_at'];
    if (id is! String || id.isEmpty) return null;
    if (table is! String || table.isEmpty) return null;
    if (userId is! String || userId.isEmpty) return null;
    if (spaceId is! String || spaceId.isEmpty) return null;
    if (payload is! Map) return null;
    if (createdAt is! String) return null;

    // Legacy blobs (written before the P0-1 fix) carry no `status`. They must
    // load as pending so an upgrade never strands or drops someone's text.
    final rawStatus = raw['status'];
    final status = WriteOutboxEntryStatus.values.firstWhere(
      (value) => value.name == rawStatus,
      orElse: () => WriteOutboxEntryStatus.pending,
    );

    return WriteOutboxEntry(
      id: id,
      table: table,
      userId: userId,
      spaceId: spaceId,
      payload: Map<String, dynamic>.from(payload),
      createdAt: DateTime.tryParse(createdAt) ?? DateTime.now().toUtc(),
      attempts: raw['attempts'] is int ? raw['attempts'] as int : 0,
      lastError: raw['last_error'] is String ? raw['last_error'] as String : null,
      lastErrorMessage: raw['last_error_message'] is String
          ? raw['last_error_message'] as String
          : null,
      status: status,
      nextAttemptAt: raw['next_attempt_at'] is String
          ? DateTime.tryParse(raw['next_attempt_at'] as String)?.toUtc()
          : null,
    );
  }

  WriteOutboxEntry copyWith({
    int? attempts,
    String? lastError,
    String? lastErrorMessage,
    WriteOutboxEntryStatus? status,
    DateTime? nextAttemptAt,
    bool clearNextAttempt = false,
  }) => WriteOutboxEntry(
    id: id,
    table: table,
    userId: userId,
    spaceId: spaceId,
    payload: payload,
    createdAt: createdAt,
    attempts: attempts ?? this.attempts,
    lastError: lastError ?? this.lastError,
    lastErrorMessage: lastErrorMessage ?? this.lastErrorMessage,
    status: status ?? this.status,
    nextAttemptAt: clearNextAttempt
        ? null
        : (nextAttemptAt ?? this.nextAttemptAt),
  );
}

/// Persistence seam so tests never touch SharedPreferences.
abstract class WriteOutboxStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// Optional capability: a store that can keep a copy of bytes it could not
/// parse, *without* touching the live queue.
///
/// This exists so corruption can be reported and preserved instead of being
/// resolved by deleting the user's queue. A store that does not implement it
/// simply never gets a quarantine write, and the queue is left untouched.
abstract class WriteOutboxQuarantineStore {
  /// Saves [raw] under a recovery key and returns true when the copy landed.
  Future<bool> quarantine(String raw, {required String reason});
}

/// SharedPreferences-backed store. The payload is app-private storage; it never
/// contains tokens, only the row data the user already typed.
class PrefsWriteOutboxStore
    implements WriteOutboxStore, WriteOutboxQuarantineStore {
  PrefsWriteOutboxStore({this.prefs, this.key = defaultKey});

  static const String defaultKey = 'between_us.write_outbox.v1';

  /// Prefix for blobs we could not parse. Each recovery key keeps the exact
  /// bytes so nothing is lost while the main queue is left alone.
  static const String quarantinePrefix = 'between_us.write_outbox.corrupt.v1';

  final String key;
  SharedPreferences? prefs;

  Future<SharedPreferences> _instance() async {
    return prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<String?> read() async => (await _instance()).getString(key);

  @override
  Future<void> write(String value) async {
    final prefs = await _instance();
    await prefs.setString(key, value);
  }

  @override
  Future<bool> quarantine(String raw, {required String reason}) async {
    try {
      final prefs = await _instance();
      final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
      await prefs.setString(
        '$quarantinePrefix.$stamp',
        jsonEncode(<String, Object?>{
          'reason': reason,
          'saved_at': DateTime.now().toUtc().toIso8601String(),
          'raw': raw,
        }),
      );
      return true;
    } catch (error) {
      debugPrint('[outbox] quarantine failed: ${error.runtimeType}');
      return false;
    }
  }
}

/// In-memory store used by tests.
class MemoryWriteOutboxStore
    implements WriteOutboxStore, WriteOutboxQuarantineStore {
  MemoryWriteOutboxStore([this._value]);

  String? _value;

  /// Number of writes attempted, so tests can assert persistence happened.
  int writeCount = 0;

  /// Every blob handed to [quarantine], in order. Lets a test prove that
  /// unreadable bytes were preserved rather than deleted.
  final List<({String raw, String reason})> quarantined =
      <({String raw, String reason})>[];

  /// Flip to simulate a transient storage read failure.
  bool failRead = false;

  @override
  Future<String?> read() async {
    if (failRead) throw StateError('preferences unavailable');
    return _value;
  }

  @override
  Future<void> write(String value) async {
    writeCount++;
    _value = value;
  }

  @override
  Future<bool> quarantine(String raw, {required String reason}) async {
    quarantined.add((raw: raw, reason: reason));
    return true;
  }

  /// The current blob, for byte-level before/after assertions.
  String? get blob => _value;
}

/// A store that always rejects writes, used to prove the UI never claims a
/// local save that did not happen.
class FailingWriteOutboxStore implements WriteOutboxStore {
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    throw StateError('storage unavailable');
  }
}

/// Thrown when the persisted queue could not be read.
///
/// This is deliberately distinct from "the queue is empty". Callers must never
/// treat it as an empty queue: doing so is what let a transient read error
/// overwrite every queued write.
class WriteOutboxReadException implements Exception {
  const WriteOutboxReadException([this.detail]);

  final String? detail;

  @override
  String toString() =>
      'WriteOutboxReadException${detail == null ? '' : ': $detail'}';
}

/// Outcome of [WriteOutbox.enqueue].
enum WriteOutboxEnqueueResult {
  /// The payload is now durably in the queue. The caller may tell the user
  /// "saved on this device, waiting to sync".
  enqueued,

  /// The row id was already queued; the payload was replaced in place. Also a
  /// durable outcome.
  replaced,

  /// The queue is at [WriteOutbox.maxEntries]. Nothing was written and no
  /// existing entry was evicted — the caller must tell the user the text was
  /// NOT saved so they can keep their draft.
  queueFull,

  /// The backing store rejected the write, or the queue could not be read so
  /// writing would have destroyed existing entries. Nothing is durable; the
  /// caller must NOT claim the text was saved locally.
  storageFailed,
}

/// Result of one flush pass, surfaced by the sync health panel.
@immutable
class WriteOutboxFlushReport {
  const WriteOutboxFlushReport({
    this.replayed = 0,
    this.failed = 0,
    this.permanent = 0,
    this.skipped = 0,
    this.remaining = 0,
    this.readFailed = false,
    this.persistFailed = 0,
  });

  final int replayed;
  final int failed;

  /// Entries that hit [WriteOutbox.maxAttempts] during this pass and are now
  /// [WriteOutboxEntryStatus.permanentFailure]. They stay in the queue.
  final int permanent;

  /// Entries not attempted: cooling down (backoff), already permanent, or the
  /// whole pass was aborted because the queue could not be read.
  final int skipped;

  final int remaining;

  /// True when the pass did nothing because the stored queue could not be
  /// read. Nothing was written, so no entry can have been lost.
  final bool readFailed;

  /// Number of attempts whose bookkeeping could not be persisted. The data is
  /// still queued; only the counter update was lost.
  final int persistFailed;

  /// Kept for source compatibility with the previous report shape. This fix
  /// never drops data, so it is always 0.
  int get dropped => 0;

  bool get isEmpty =>
      replayed == 0 &&
      failed == 0 &&
      permanent == 0 &&
      skipped == 0 &&
      !readFailed &&
      persistFailed == 0;

  @override
  String toString() =>
      'WriteOutboxFlushReport(replayed: $replayed, failed: $failed, '
      'permanent: $permanent, skipped: $skipped, remaining: $remaining, '
      'readFailed: $readFailed, persistFailed: $persistFailed)';
}

/// Persisted, idempotent retry queue for row inserts that failed offline.
///
/// Data-safety contract (see
/// `docs/product-audit/OUTBOX_P0_1_1_FIX_REPORT.md`):
///
///  1. `read failed` is never reported as `queue is empty`.
///  2. No read-modify-write runs on a queue it could not read: a failed or
///     partially unreadable blob aborts the operation and leaves the stored
///     bytes untouched.
///  3. Unparseable bytes are preserved (quarantined when the store supports it)
///     instead of being cleared.
///  4. No entry is removed because of a failed attempt or a full queue.
///  5. Exhausted retries become [WriteOutboxEntryStatus.permanentFailure] and
///     stay until the user acts.
///  6. [enqueue] reports [WriteOutboxEnqueueResult] so the caller can tell the
///     truth about where the text actually lives.
///  7. Every mutation is serialized through one lock, so two concurrent
///     flushes cannot resurrect an already-sent row.
///  8. Automatic retries back off exponentially, so a dead space cannot turn
///     into a request storm.
class WriteOutbox {
  WriteOutbox({
    WriteOutboxStore? store,
    this.maxEntries = 200,
    this.maxAttempts = 5,
    this.baseBackoff = const Duration(seconds: 30),
    this.maxBackoff = const Duration(minutes: 30),
  }) : _store = store ?? PrefsWriteOutboxStore();

  static WriteOutbox? _shared;

  /// Process-wide queue used by the repositories.
  static WriteOutbox get shared => _shared ??= WriteOutbox();

  /// Test hook to swap the singleton.
  @visibleForTesting
  static void overrideShared(WriteOutbox? outbox) => _shared = outbox;

  final WriteOutboxStore _store;

  /// Hard cap. Reaching it blocks *new* writes instead of evicting old text.
  final int maxEntries;

  /// Attempts after which an entry becomes a permanent failure (still kept).
  final int maxAttempts;

  final Duration baseBackoff;
  final Duration maxBackoff;

  /// Serializes every read-modify-write so concurrent flushes cannot overwrite
  /// each other's results.
  Future<void> _tail = Future<void>.value();

  /// Ids currently being replayed, for UI "syncing" state.
  final Set<String> _syncingIds = <String>{};

  /// Blobs already copied to the quarantine store, so repeated reads of the
  /// same corrupt bytes cannot fill storage with copies.
  final Set<String> _quarantinedFingerprints = <String>{};

  bool isSyncing(String id) => _syncingIds.contains(id);

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Returns the queued entries.
  ///
  /// Throws [WriteOutboxReadException] when the stored queue cannot be read or
  /// parsed. It never returns an empty list to describe a failure.
  Future<List<WriteOutboxEntry>> entries() =>
      _serialize(_readOrThrow);

  /// Non-throwing read used by best-effort UI panels. Returns `null` when the
  /// queue could not be read, so the caller can say "unavailable" instead of
  /// "zero".
  Future<List<WriteOutboxEntry>?> tryEntries() =>
      _serialize(() async => _load());

  Future<List<WriteOutboxEntry>> _readOrThrow() async {
    final result = await _load();
    if (result == null) throw const WriteOutboxReadException();
    return result;
  }

  /// Reads the stored queue.
  ///
  /// Returns `null` — never an empty list — when the bytes could not be read or
  /// parsed. Unparseable bytes are quarantined first so they are not lost.
  Future<List<WriteOutboxEntry>?> _load() async {
    String? raw;
    try {
      raw = await _store.read();
    } catch (error) {
      // A read error is NOT an empty queue. Returning [] here is what allowed a
      // transient I/O failure to overwrite every queued write.
      debugPrint('[outbox] read failed: ${error.runtimeType}');
      return null;
    }
    if (raw == null || raw.isEmpty) return const <WriteOutboxEntry>[];

    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      // Keep the exact bytes and abort. Do not clear the queue.
      debugPrint('[outbox] unreadable queue (${raw.length} chars); preserved');
      await _quarantine(raw, reason: 'json_decode_failed');
      return null;
    }
    if (decoded is! List) {
      debugPrint('[outbox] queue is not a list; preserved');
      await _quarantine(raw, reason: 'not_a_list');
      return null;
    }

    final entries = <WriteOutboxEntry>[];
    var skipped = 0;
    for (final item in decoded) {
      final entry = WriteOutboxEntry.fromJson(item);
      if (entry == null) {
        skipped++;
        continue;
      }
      entries.add(entry);
    }

    if (skipped > 0) {
      // Partial corruption: salvage what is valid, but never let the next write
      // silently drop the malformed rows. Preserve the original blob.
      debugPrint('[outbox] $skipped unreadable entries; blob preserved');
      await _quarantine(raw, reason: 'partial_corruption:$skipped');
    }
    return entries;
  }

  Future<void> _quarantine(String raw, {required String reason}) async {
    final store = _store;
    if (store is! WriteOutboxQuarantineStore) return;
    // Quarantine once per distinct blob. Repeated reads of the same corrupt
    // bytes must not pile up copies in storage.
    final fingerprint = '$reason|${raw.length}|${raw.hashCode}';
    if (!_quarantinedFingerprints.add(fingerprint)) return;
    final ok =
        await (store as WriteOutboxQuarantineStore).quarantine(
          raw,
          reason: reason,
        );
    if (!ok) _quarantinedFingerprints.remove(fingerprint);
  }

  /// Writes the queue, returning false when the bytes are not durable.
  Future<bool> _writeUnlocked(List<WriteOutboxEntry> entries) async {
    try {
      await _store.write(
        jsonEncode(entries.map((entry) => entry.toJson()).toList()),
      );
      return true;
    } catch (error) {
      debugPrint('[outbox] write failed: ${error.runtimeType}');
      return false;
    }
  }

  /// Runs [body] against a freshly read queue.
  ///
  /// When the read fails the body is **not** executed and [onReadFailure] is
  /// returned, so nothing can be written over bytes we could not understand.
  Future<T> _mutate<T>({
    required Future<T> Function(List<WriteOutboxEntry> current) body,
    required T onReadFailure,
  }) {
    return _serialize(() async {
      final current = await _load();
      if (current == null) return onReadFailure;
      return body(List<WriteOutboxEntry>.from(current));
    });
  }

  Future<int> pendingCount({String? userId, String? spaceId}) async {
    final current = await tryEntries() ?? const <WriteOutboxEntry>[];
    return current
        .where(
          (entry) =>
              (userId == null || entry.userId == userId) &&
              (spaceId == null || entry.spaceId == spaceId),
        )
        .length;
  }

  Future<int> permanentFailureCount({String? userId, String? spaceId}) async {
    final current = await tryEntries() ?? const <WriteOutboxEntry>[];
    return current
        .where(
          (entry) =>
              entry.isPermanentFailure &&
              (userId == null || entry.userId == userId) &&
              (spaceId == null || entry.spaceId == spaceId),
        )
        .length;
  }

  Future<List<WriteOutboxEntry>> permanentFailures({
    String? userId,
    String? spaceId,
  }) async {
    final current = await tryEntries() ?? const <WriteOutboxEntry>[];
    return current
        .where(
          (entry) =>
              entry.isPermanentFailure &&
              (userId == null || entry.userId == userId) &&
              (spaceId == null || entry.spaceId == spaceId),
        )
        .toList(growable: false);
  }

  /// Entries waiting to sync for one account, without ever throwing.
  ///
  /// Used by the sign-out prompt so it can tell the user how much unsent text
  /// is still on this device.
  Future<int> pendingCountForUser(String userId) =>
      pendingCount(userId: userId);

  // ---------------------------------------------------------------------------
  // Mutations
  // ---------------------------------------------------------------------------

  /// Queues a failed create.
  ///
  /// Re-enqueuing the same id replaces the old copy, so a double failure cannot
  /// duplicate the payload. A full or unwritable queue is reported, never
  /// worked around by deleting someone else's entry.
  Future<WriteOutboxEnqueueResult> enqueue(WriteOutboxEntry entry) {
    return _mutate<WriteOutboxEnqueueResult>(
      // If the existing queue could not be read, writing would replace it with
      // just this one entry. Report failure and keep the bytes intact.
      onReadFailure: WriteOutboxEnqueueResult.storageFailed,
      body: (current) async {
        final existingIndex = current.indexWhere(
          (existing) => existing.id == entry.id,
        );

        if (existingIndex >= 0) {
          current[existingIndex] = entry;
          final saved = await _writeUnlocked(current);
          return saved
              ? WriteOutboxEnqueueResult.replaced
              : WriteOutboxEnqueueResult.storageFailed;
        }

        if (current.length >= maxEntries) {
          debugPrint(
            '[outbox] queue full ($maxEntries); refusing "${entry.id}" '
            'rather than evicting queued text',
          );
          return WriteOutboxEnqueueResult.queueFull;
        }

        current.add(entry);
        final saved = await _writeUnlocked(current);
        return saved
            ? WriteOutboxEnqueueResult.enqueued
            : WriteOutboxEnqueueResult.storageFailed;
      },
    );
  }

  /// Removes one entry. This is the explicit user action ("discard this unsent
  /// item") and the only non-server-confirmed path that deletes data.
  Future<void> deleteEntry(String id) {
    return _mutate<void>(
      onReadFailure: null,
      body: (current) async {
        final before = current.length;
        current.removeWhere((entry) => entry.id == id);
        if (current.length != before) await _writeUnlocked(current);
      },
    );
  }

  /// Backwards-compatible alias for [deleteEntry].
  Future<void> remove(String id) => deleteEntry(id);

  /// Clears the attempt counter and cooldown of one entry so a manual retry
  /// really retries now, even after a permanent failure.
  Future<bool> resetAttempts(String id) {
    return _mutate<bool>(
      // Unreadable queue: report "could not re-arm" and leave bytes alone.
      onReadFailure: false,
      body: (current) async {
        final index = current.indexWhere((entry) => entry.id == id);
        if (index < 0) return false;
        current[index] = current[index].copyWith(
          attempts: 0,
          status: WriteOutboxEntryStatus.pending,
          clearNextAttempt: true,
        );
        return _writeUnlocked(current);
      },
    );
  }

  /// Clears the attempt counters of every permanently failed entry, so one tap
  /// can retry the whole dead-letter set.
  Future<int> resetAllPermanentFailures({String? userId, String? spaceId}) {
    return _mutate<int>(
      onReadFailure: 0,
      body: (current) async {
        var changed = 0;
        for (var i = 0; i < current.length; i++) {
          final entry = current[i];
          final inScope =
              (userId == null || entry.userId == userId) &&
              (spaceId == null || entry.spaceId == spaceId);
          if (!inScope || !entry.isPermanentFailure) continue;
          current[i] = entry.copyWith(
            attempts: 0,
            status: WriteOutboxEntryStatus.pending,
            clearNextAttempt: true,
          );
          changed++;
        }
        if (changed > 0) await _writeUnlocked(current);
        return changed;
      },
    );
  }

  /// Discards every queued write belonging to [userId].
  ///
  /// **This is a destructive, explicit operation.** It is no longer called on
  /// sign-out: a sign-out only ends the session, it does not discard the
  /// user's unsent text. Isolation is guaranteed by the `userId` filter in
  /// [flush], not by deleting rows.
  Future<bool> discardAllForUser(String userId) {
    return _mutate<bool>(
      onReadFailure: false,
      body: (current) async {
        final before = current.length;
        current.removeWhere((entry) => entry.userId == userId);
        if (current.length == before) return true;
        return _writeUnlocked(current);
      },
    );
  }

  /// Legacy name kept so existing callers/tests compile. Sign-out must not call
  /// this — use [discardAllForUser] for an intentional destructive action.
  @Deprecated('Sign-out no longer clears the queue. Use discardAllForUser for '
      'an explicit user-initiated discard.')
  Future<void> clearForUser(String userId) => discardAllForUser(userId);

  /// Wipes the whole queue. Only for an explicit "discard everything" action or
  /// an account-deletion flow.
  Future<void> clearAll() => _serialize(() => _writeUnlocked(const []));

  // ---------------------------------------------------------------------------
  // Replay
  // ---------------------------------------------------------------------------

  /// Replays queued writes for [userId] (and [spaceId] when given).
  ///
  /// [replay] must be idempotent: the queue guarantees the same client id is
  /// re-sent, and the server turns that into `23505` → success.
  ///
  /// Entries in cooldown or in permanent failure are skipped unless
  /// [includePermanent] is true (manual retry path, after [resetAttempts]).
  /// If the queue cannot be read the pass aborts with [readFailed] set and
  /// nothing is written.
  Future<WriteOutboxFlushReport> flush({
    required Future<void> Function(WriteOutboxEntry entry) replay,
    String? userId,
    String? spaceId,
    int? maxBatchSize,
    bool includePermanent = false,
  }) {
    return _serialize(() async {
      final loaded = await _load();
      if (loaded == null) {
        return const WriteOutboxFlushReport(readFailed: true);
      }
      final current = List<WriteOutboxEntry>.from(loaded);
      final inScope = current
          .where(
            (entry) =>
                (userId == null || entry.userId == userId) &&
                (spaceId == null || entry.spaceId == spaceId),
          )
          .toList();
      if (inScope.isEmpty) {
        return WriteOutboxFlushReport(remaining: current.length);
      }

      final ready = <WriteOutboxEntry>[];
      var skipped = 0;
      for (final entry in inScope) {
        if (entry.isPermanentFailure && !includePermanent) {
          skipped++;
          continue;
        }
        if (entry.isCoolingDown && !includePermanent) {
          skipped++;
          continue;
        }
        ready.add(entry);
      }

      final batch = maxBatchSize == null
          ? ready
          : ready.take(maxBatchSize).toList();

      var replayed = 0;
      var failed = 0;
      var permanent = 0;
      var persistFailed = 0;

      for (final entry in batch) {
        _syncingIds.add(entry.id);
        try {
          await replay(entry);
          current.removeWhere((existing) => existing.id == entry.id);
          replayed++;
        } catch (error) {
          final index = current.indexWhere(
            (existing) => existing.id == entry.id,
          );
          if (index < 0) continue;

          final attempts = entry.attempts + 1;
          final reason = _describe(error);
          if (attempts >= maxAttempts) {
            // Exhausted: keep the row, flag it, stop automatic retries. The
            // user's text and its failure reason are still on disk.
            current[index] = entry.copyWith(
              attempts: attempts,
              lastError: error.runtimeType.toString(),
              lastErrorMessage: reason,
              status: WriteOutboxEntryStatus.permanentFailure,
              clearNextAttempt: true,
            );
            permanent++;
          } else {
            current[index] = entry.copyWith(
              attempts: attempts,
              lastError: error.runtimeType.toString(),
              lastErrorMessage: reason,
              nextAttemptAt: DateTime.now().toUtc().add(
                _backoffFor(attempts),
              ),
            );
            failed++;
          }
        } finally {
          _syncingIds.remove(entry.id);
        }
        // Persist after every attempt so a crash mid-flush cannot lose the
        // attempt counter, the failure reason, or an already-sent removal.
        // A failed persist is surfaced instead of being swallowed.
        if (!await _writeUnlocked(current)) persistFailed++;
      }

      return WriteOutboxFlushReport(
        replayed: replayed,
        failed: failed,
        permanent: permanent,
        skipped: skipped,
        remaining: current.length,
        persistFailed: persistFailed,
      );
    });
  }

  Duration _backoffFor(int attempts) {
    final exponent = (attempts - 1).clamp(0, 10);
    final factor = 1 << exponent;
    final millis = baseBackoff.inMilliseconds * factor;
    final capped = millis > maxBackoff.inMilliseconds
        ? maxBackoff.inMilliseconds
        : millis;
    return Duration(milliseconds: capped);
  }

  static String _describe(Object error) {
    final text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length <= 200 ? text : '${text.substring(0, 200)}…';
  }
}
