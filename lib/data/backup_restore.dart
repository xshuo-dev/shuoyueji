import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import 'secure_backup.dart';

/// One record kind the restore path understands.
///
/// The set mirrors what the export actually writes (`kExportKinds` plus the
/// note-image attachment table). A backup that claims a kind we cannot write
/// is reported instead of silently dropped.
enum RestoreKind {
  note,
  plan,
  comment,
  anniversary,
  dailyQa,
  unknown,
}

RestoreKind restoreKindFrom(String raw) => switch (raw) {
  'note' => RestoreKind.note,
  'plan' => RestoreKind.plan,
  'comment' => RestoreKind.comment,
  'anniversary' => RestoreKind.anniversary,
  'daily_qa' => RestoreKind.dailyQa,
  _ => RestoreKind.unknown,
};

/// A fully decrypted, integrity-checked backup, ready to be previewed.
///
/// Nothing here touches the network or the database: [BackupRestorePlan] is a
/// pure description of what *would* be written.
class BackupCandidate {
  const BackupCandidate({
    required this.payload,
    required this.opened,
    required this.entries,
    required this.unknownKinds,
    required this.attachments,
  });

  final SecureBackupPayload payload;
  final SecureBackupOpened opened;

  /// One decoded record per entry, already validated for the fields its kind
  /// requires. Anything malformed is excluded here and counted in
  /// [invalidEntries], never written.
  final List<BackupRecord> entries;
  final Map<String, int> unknownKinds;
  final List<SecureBackupAttachment> attachments;

  /// Per-kind counts of records that parsed cleanly.
  Map<RestoreKind, int> get countsByKind {
    final counts = <RestoreKind, int>{};
    for (final entry in entries) {
      counts[entry.kind] = (counts[entry.kind] ?? 0) + 1;
    }
    return counts;
  }

  String get exportedSpaceId => payload.spaceId;
  DateTime get exportedAt => payload.exportedAt;
  String get appVersion => payload.appVersion;
}

/// One validated record from a backup.
class BackupRecord {
  const BackupRecord({
    required this.kind,
    required this.id,
    required this.occurredAt,
    required this.raw,
    this.title,
    this.body,
    this.authorProfileId,
    this.status,
    this.images = const [],
    this.parentId,
    this.replyToProfileId,
    this.extra = const {},
  });

  final RestoreKind kind;
  final String id;
  final DateTime occurredAt;

  /// The original decoded map, so a writer can read kind-specific columns
  /// without a second parse.
  final Map<String, Object?> raw;

  final String? title;
  final String? body;
  final String? authorProfileId;
  final String? status;
  final List<String> images;
  final String? parentId;
  final String? replyToProfileId;
  final Map<String, Object?> extra;

  String? get questionDate => raw['question_date'] as String?;
}

/// Result of decoding a backup file.
class BackupLoadResult {
  const BackupLoadResult._({
    this.candidate,
    this.error,
    this.detail,
    this.invalidEntries = 0,
  });

  factory BackupLoadResult.ok(
    BackupCandidate candidate, {
    int invalidEntries = 0,
  }) => BackupLoadResult._(candidate: candidate, invalidEntries: invalidEntries);

  factory BackupLoadResult.failed(SecureBackupError error, {String? detail}) =>
      BackupLoadResult._(error: error, detail: detail);

  final BackupCandidate? candidate;
  final SecureBackupError? error;
  final String? detail;

  /// Entries that were present but could not be validated. They are excluded
  /// from [candidate] and reported so the UI never claims a complete restore.
  final int invalidEntries;

  bool get isSuccess => candidate != null;

  /// Machine-readable code safe to show in the UI (`wrong_password`, ...).
  String? get errorCode => error?.name;
}

/// Decodes a `.syjbackup` file into a previewable candidate.
///
/// Order of checks is deliberate: the container is authenticated *before* any
/// payload is inspected, so a wrong password or a tampered file can never be
/// mistaken for a valid (if empty) backup.
class BackupReader {
  BackupReader({SecureBackupCodec? codec}) : _codec = codec ?? SecureBackupCodec();

  final SecureBackupCodec _codec;

  BackupLoadResult load({
    required String password,
    required Uint8List bytes,
  }) {
    if (password.isEmpty) {
      return BackupLoadResult.failed(SecureBackupError.emptyPassword);
    }

    final SecureBackupOpened opened;
    try {
      opened = _codec.decrypt(password: password, bytes: bytes);
    } on SecureBackupException catch (error) {
      return BackupLoadResult.failed(error.error, detail: error.detail);
    } on Object catch (error) {
      // Any unexpected decode failure is treated as a corrupt file, never as
      // an empty backup that could overwrite live data.
      return BackupLoadResult.failed(
        SecureBackupError.corruptPayload,
        detail: error.runtimeType.toString(),
      );
    }

    final SecureBackupPayload payload;
    try {
      payload = SecureBackupPayload.fromJson(opened.payload);
      payload.verify();
    } on SecureBackupException catch (error) {
      return BackupLoadResult.failed(error.error, detail: error.detail);
    } on Object catch (error) {
      return BackupLoadResult.failed(
        SecureBackupError.corruptPayload,
        detail: error.runtimeType.toString(),
      );
    }

    final entries = <BackupRecord>[];
    final unknown = <String, int>{};
    var invalid = 0;
    for (final raw in payload.entries) {
      final kindRaw = raw['kind'];
      final kind = restoreKindFrom('$kindRaw');
      if (kind == RestoreKind.unknown) {
        unknown['$kindRaw'] = (unknown['$kindRaw'] ?? 0) + 1;
        continue;
      }
      final record = _parseEntry(kind, raw);
      if (record == null) {
        invalid++;
        continue;
      }
      entries.add(record);
    }

    return BackupLoadResult.ok(
      BackupCandidate(
        payload: payload,
        opened: opened,
        entries: entries,
        unknownKinds: unknown,
        attachments: payload.attachments,
      ),
      invalidEntries: invalid,
    );
  }

  /// Validates the fields each kind needs to be written back. A record that
  /// fails is dropped and counted, so a partially corrupt payload never
  /// half-writes.
  static BackupRecord? _parseEntry(RestoreKind kind, Map<String, Object?> raw) {
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    final occurred = DateTime.tryParse('${raw['occurred_at']}');
    if (occurred == null) return null;

    final images = <String>[];
    final rawImages = raw['images'];
    if (rawImages is List) {
      for (final image in rawImages) {
        if (image is String && image.isNotEmpty) images.add(image);
      }
    }

    final extra = <String, Object?>{};
    const known = <String>{
      'kind',
      'id',
      'occurred_at',
      'title',
      'body',
      'author_profile_id',
      'status',
      'images',
      'parent_comment_id',
      'reply_to_profile_id',
    };
    for (final entry in raw.entries) {
      if (!known.contains(entry.key)) extra[entry.key] = entry.value;
    }

    return BackupRecord(
      kind: kind,
      id: id,
      occurredAt: occurred.toUtc(),
      raw: raw,
      title: raw['title'] as String?,
      body: raw['body'] as String?,
      authorProfileId: raw['author_profile_id'] as String?,
      status: raw['status'] as String?,
      images: List<String>.unmodifiable(images),
      parentId: raw['parent_comment_id'] as String?,
      replyToProfileId: raw['reply_to_profile_id'] as String?,
      extra: Map<String, Object?>.unmodifiable(extra),
    );
  }

  /// Verifies one attachment's digest without decrypting anything else.
  static bool attachmentMatches(SecureBackupAttachment attachment) {
    final digest = sha256.convert(attachment.bytes).toString();
    return digest == attachment.sha256;
  }

  /// The manifest digest of `entries.json`, when the backup recorded one.
  static String? expectedEntriesDigest(SecureBackupPayload payload) {
    final checksum = payload.manifest['checksum'];
    if (checksum is! Map) return null;
    final value = checksum['entries.json'];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// Recomputes the entries digest over the exact text the export recorded.
  static String? actualEntriesDigest(SecureBackupPayload payload) {
    final json = payload.entriesJson;
    if (json == null) return null;
    return sha256.convert(utf8.encode(json)).toString();
  }
}
