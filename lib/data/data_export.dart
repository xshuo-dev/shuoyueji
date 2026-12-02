import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/models/entry_comment.dart';
import '../data/models/light_interactions.dart';
import '../data/models/note_record.dart';
import '../data/models/plan_record.dart';
import 'export_data_source.dart';

/// Version of the export payload. `2.0` adds every data kind the couple owns,
/// real attachment bytes and SHA-256 digests. A reader must refuse a major
/// version it does not know.
const String kExportFormatVersion = '2.0';

/// App version that produced the bundle (shown in the manifest so a support
/// conversation can tell which exporter ran).
const String kExportAppVersion = '0.6.1';

const String kExportChecksumAlgorithm = 'sha256';

/// A single exported record, normalized across tables.
@immutable
class ExportEntry {
  const ExportEntry({
    required this.kind,
    required this.id,
    required this.occurredAt,
    this.title,
    this.body,
    this.authorProfileId,
    this.status,
    this.images = const [],
    this.parentId,
    this.replyToProfileId,
    this.extra = const {},
  });

  final String kind;
  final String id;
  final DateTime occurredAt;
  final String? title;
  final String? body;
  final String? authorProfileId;
  final String? status;

  /// Storage object paths (never signed URLs — those expire and are secrets).
  final List<String> images;
  final String? parentId;
  final String? replyToProfileId;

  /// Kind-specific fields already in the database's own snake_case vocabulary
  /// (anniversary `type`/`date`, daily-question `question_date`/`unlocked`, ...).
  final Map<String, dynamic> extra;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'id': id,
    'occurred_at': occurredAt.toIso8601String(),
    if (title != null) 'title': title,
    if (body != null) 'body': body,
    if (authorProfileId != null) 'author_profile_id': authorProfileId,
    if (status != null) 'status': status,
    if (images.isNotEmpty) 'images': images,
    if (parentId != null) 'parent_comment_id': parentId,
    if (replyToProfileId != null) 'reply_to_profile_id': replyToProfileId,
    ...extra,
  };
}

/// Which data kinds a bundle claims to contain.
const List<String> kExportKinds = <String>[
  'note',
  'plan',
  'comment',
  'anniversary',
  'daily_qa',
];

/// How complete one export run was. `complete` is the only signal the UI is
/// allowed to treat as success; every other field is evidence for the report.
@immutable
class ExportCompleteness {
  const ExportCompleteness({
    required this.complete,
    this.problems = const [],
    this.missingAttachments = const [],
    this.exportedCounts = const {},
    this.pageCounts = const {},
    this.duplicateCounts = const {},
  });

  const ExportCompleteness.empty()
    : complete = true,
      problems = const [],
      missingAttachments = const [],
      exportedCounts = const {},
      pageCounts = const {},
      duplicateCounts = const {};

  final bool complete;

  /// Machine-readable reasons such as `notes:paging_failure`,
  /// `comments:truncated`, `attachments:missing:2`.
  final List<String> problems;
  final List<String> missingAttachments;
  final Map<String, int> exportedCounts;
  final Map<String, int> pageCounts;
  final Map<String, int> duplicateCounts;

  ExportCompleteness copyWith({
    bool? complete,
    List<String>? problems,
    List<String>? missingAttachments,
    Map<String, int>? exportedCounts,
    Map<String, int>? pageCounts,
    Map<String, int>? duplicateCounts,
  }) {
    return ExportCompleteness(
      complete: complete ?? this.complete,
      problems: problems ?? this.problems,
      missingAttachments: missingAttachments ?? this.missingAttachments,
      exportedCounts: exportedCounts ?? this.exportedCounts,
      pageCounts: pageCounts ?? this.pageCounts,
      duplicateCounts: duplicateCounts ?? this.duplicateCounts,
    );
  }

  Map<String, dynamic> toJson() => {
    'complete': complete,
    if (problems.isNotEmpty) 'problems': problems,
    if (missingAttachments.isNotEmpty) 'missing_attachments': missingAttachments,
    'exported_counts': exportedCounts,
    'page_counts': pageCounts,
    if (duplicateCounts.isNotEmpty) 'duplicate_counts': duplicateCounts,
  };
}

/// One written attachment: its Storage path, the relative file in the bundle
/// and the digest a restore tool must re-check.
@immutable
class ExportAttachment {
  const ExportAttachment({
    required this.storagePath,
    required this.file,
    required this.bytes,
    required this.sha256,
  });

  final String storagePath;
  final String file;
  final int bytes;
  final String sha256;

  Map<String, dynamic> toJson() => {
    'storage_path': storagePath,
    'file': file,
    'bytes': bytes,
    'sha256': sha256,
  };
}

/// Digest of one file in the bundle (`entries.json`, `manifest.json`, ...).
@immutable
class ExportFileDigest {
  const ExportFileDigest({
    required this.path,
    required this.bytes,
    required this.sha256,
  });

  final String path;
  final int bytes;
  final String sha256;

  Map<String, dynamic> toJson() => {
    'path': path,
    'bytes': bytes,
    'sha256': sha256,
  };
}

/// Everything the user asked to export, plus the manifest that describes it.
@immutable
class ExportBundle {
  const ExportBundle({
    required this.spaceId,
    required this.exportedAt,
    required this.entries,
    required this.attachmentPaths,
    required this.completeness,
  });

  final String spaceId;
  final DateTime exportedAt;
  final List<ExportEntry> entries;

  /// Unique Storage object paths referenced by [entries], in first-seen order.
  final List<String> attachmentPaths;
  final ExportCompleteness completeness;

  Map<String, int> get countsByKind {
    final counts = <String, int>{};
    for (final kind in kExportKinds) {
      counts[kind] = 0;
    }
    for (final entry in entries) {
      counts[entry.kind] = (counts[entry.kind] ?? 0) + 1;
    }
    return counts;
  }

  int get noteCount => countsByKind['note'] ?? 0;
  int get planCount => countsByKind['plan'] ?? 0;
  int get commentCount => countsByKind['comment'] ?? 0;
  int get anniversaryCount => countsByKind['anniversary'] ?? 0;
  int get dailyQaCount => countsByKind['daily_qa'] ?? 0;
  int get imageReferenceCount => attachmentPaths.length;

  String get entriesJson => MemoryExportBuilder.encodeEntries(entries);
}

/// The written result of one export run.
@immutable
class ExportResult {
  const ExportResult({
    required this.directory,
    required this.manifestPath,
    required this.entriesPath,
    required this.manifestBytes,
    required this.entriesBytes,
    required this.files,
    required this.attachments,
    required this.completeness,
    required this.entriesSha256,
  });

  final String directory;
  final String manifestPath;
  final String entriesPath;
  final int manifestBytes;
  final int entriesBytes;
  final List<ExportFileDigest> files;
  final List<ExportAttachment> attachments;
  final ExportCompleteness completeness;
  final String entriesSha256;

  int get attachmentBytes =>
      attachments.fold(0, (sum, attachment) => sum + attachment.bytes);
  int get totalBytes => manifestBytes + entriesBytes + attachmentBytes;
}

/// Loads the raw bytes of one Storage object; null when it cannot be read.
typedef ExportAttachmentLoader = Future<Uint8List?> Function(String storagePath);

/// Builds and writes a versioned, digest-checked export bundle.
class MemoryExportBuilder {
  const MemoryExportBuilder._();

  /// Normalizes every record kind into one ordered list.
  static ExportBundle build({
    required String spaceId,
    required DateTime exportedAt,
    Iterable<NoteRecord> notes = const [],
    Iterable<PlanRecord> plans = const [],
    Iterable<EntryComment> comments = const [],
    Iterable<ExportAnniversary> anniversaries = const [],
    Iterable<DailyQuestion> dailyQa = const [],
    String? dailyQaAuthorId,
    ExportCompleteness completeness = const ExportCompleteness.empty(),
  }) {
    final entries = <ExportEntry>[];
    final attachmentPaths = <String>[];
    final seenAttachments = <String>{};

    void noteAttachment(String path) {
      if (path.isEmpty) return;
      if (seenAttachments.add(path)) attachmentPaths.add(path);
    }

    for (final note in notes) {
      if (note.deletedAt != null) continue;
      for (final path in note.imagePaths) {
        noteAttachment(path);
      }
      entries.add(
        ExportEntry(
          kind: 'note',
          id: note.id,
          occurredAt: note.authoredAt,
          body: note.body,
          authorProfileId: note.authorProfileId,
          images: List<String>.unmodifiable(note.imagePaths),
          extra: {'author_local_date': note.authorLocalDate},
        ),
      );
    }

    for (final plan in plans) {
      if (plan.deletedAt != null) continue;
      entries.add(
        ExportEntry(
          kind: 'plan',
          id: plan.id,
          occurredAt: plan.createdAt,
          title: plan.title,
          body: plan.body,
          authorProfileId: plan.createdBy,
          status: plan.status,
        ),
      );
    }

    for (final comment in comments) {
      if (comment.deletedAt != null) continue;
      entries.add(
        ExportEntry(
          kind: 'comment',
          id: comment.id,
          occurredAt: comment.createdAt,
          body: comment.body,
          authorProfileId: comment.authorProfileId,
          parentId: comment.parentCommentId,
          replyToProfileId: comment.replyToProfileId,
          extra: {
            'entry_type': comment.entryType,
            'entry_id': comment.entryId,
            if (comment.questionDate != null)
              'question_date': _dateOnly(comment.questionDate!),
          },
        ),
      );
    }

    for (final anniversary in anniversaries) {
      entries.add(
        ExportEntry(
          kind: 'anniversary',
          id: anniversary.id,
          occurredAt: anniversary.updatedAt,
          title: anniversary.title,
          extra: {
            'type': anniversary.type,
            'date': _dateOnly(anniversary.date),
            'is_custom': anniversary.isCustom,
          },
        ),
      );
    }

    for (final question in dailyQa) {
      // A locked day has no partner answer in the payload at all; keep the
      // `unlocked` flag so a restore cannot imply the answer was exported.
      entries.add(
        ExportEntry(
          kind: 'daily_qa',
          id: '${_dateOnly(question.questionDate)}:${question.questionId}',
          occurredAt: question.questionDate,
          title: question.prompt,
          body: question.myAnswer,
          // The answer belongs to whoever ran the export; without this the
          // restore tool cannot attribute the row to a profile.
          authorProfileId: dailyQaAuthorId,
          status: question.unlocked ? 'unlocked' : 'locked',
          extra: {
            'question_date': _dateOnly(question.questionDate),
            'question_id': question.questionId,
            'unlocked': question.unlocked,
            'answered_count': question.answeredCount,
            if (question.unlocked && question.partnerAnswer != null)
              'partner_answer': question.partnerAnswer,
          },
        ),
      );
    }

    entries.sort((a, b) {
      final byDate = b.occurredAt.compareTo(a.occurredAt);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });

    return ExportBundle(
      spaceId: spaceId,
      exportedAt: exportedAt,
      entries: List<ExportEntry>.unmodifiable(entries),
      attachmentPaths: List<String>.unmodifiable(attachmentPaths),
      completeness: completeness.copyWith(exportedCounts: _countsFor(entries)),
    );
  }

  /// Stable JSON encoding; the manifest's digest is computed over exactly these
  /// bytes so a reader can re-check what was written.
  static String encodeEntries(List<ExportEntry> entries) {
    final list = entries.map((entry) => entry.toJson()).toList(growable: false);
    return const JsonEncoder.withIndent('  ').convert(list);
  }

  /// Writes `entries.json`, every attachment, then `manifest.json`.
  ///
  /// Attachments that cannot be read are recorded in the completeness report
  /// (and in the manifest) instead of being silently skipped.
  static Future<ExportResult> write({
    required ExportBundle bundle,
    Directory? root,
    ExportAttachmentLoader? loadAttachment,
  }) async {
    final base = root ?? await getApplicationDocumentsDirectory();
    final stamp = _stamp(bundle.exportedAt);
    final directory = Directory(
      '${base.path}${Platform.pathSeparator}exports'
      '${Platform.pathSeparator}$stamp',
    );
    await directory.create(recursive: true);

    final entriesJson = bundle.entriesJson;
    final entriesBytesList = utf8.encode(entriesJson);
    final entriesFile = File(
      '${directory.path}${Platform.pathSeparator}entries.json',
    );
    await entriesFile.writeAsBytes(entriesBytesList, flush: true);

    final files = <ExportFileDigest>[
      ExportFileDigest(
        path: 'entries.json',
        bytes: entriesBytesList.length,
        sha256: sha256Hex(entriesBytesList),
      ),
    ];
    final attachments = <ExportAttachment>[];
    final missing = <String>[];
    final attachmentsDir = Directory(
      '${directory.path}${Platform.pathSeparator}attachments',
    );

    for (final storagePath in bundle.attachmentPaths) {
      Uint8List? bytes;
      if (loadAttachment != null) {
        try {
          bytes = await loadAttachment(storagePath);
        } catch (_) {
          bytes = null;
        }
      }
      if (bytes == null || bytes.isEmpty) {
        missing.add(storagePath);
        continue;
      }
      if (!attachmentsDir.existsSync()) {
        await attachmentsDir.create(recursive: true);
      }
      final digest = sha256Hex(bytes);
      final name = '${digest.substring(0, 16)}${_extensionOf(storagePath)}';
      final file = File('${attachmentsDir.path}${Platform.pathSeparator}$name');
      await file.writeAsBytes(bytes, flush: true);
      attachments.add(
        ExportAttachment(
          storagePath: storagePath,
          file: 'attachments/$name',
          bytes: bytes.length,
          sha256: digest,
        ),
      );
      files.add(
        ExportFileDigest(
          path: 'attachments/$name',
          bytes: bytes.length,
          sha256: digest,
        ),
      );
    }

    final completeness = bundle.completeness.copyWith(
      complete: bundle.completeness.complete && missing.isEmpty,
      missingAttachments: missing,
      problems: [
        ...bundle.completeness.problems,
        if (missing.isNotEmpty) 'attachments:missing:${missing.length}',
      ],
    );

    final manifest = <String, dynamic>{
      'format_version': kExportFormatVersion,
      'product': 'between-us',
      'app_version': kExportAppVersion,
      'exported_at': bundle.exportedAt.toUtc().toIso8601String(),
      'couple_space_id': bundle.spaceId,
      'scope': kExportKinds,
      'counts': bundle.countsByKind,
      'image_reference_count': bundle.attachmentPaths.length,
      'attachment_count': attachments.length,
      'completeness': completeness.toJson(),
      'files': files.map((file) => file.toJson()).toList(growable: false),
      'attachments': attachments
          .map((attachment) => attachment.toJson())
          .toList(growable: false),
      'checksum_algorithm': kExportChecksumAlgorithm,
      'checksum': {'entries.json': files.first.sha256},
      'restore': {
        'supported_in_app': false,
        'tool': 'tools/restore_verify.mjs',
        'note': 'Validate with the offline tool; the app never restores data.',
      },
      'privacy': {
        'encrypted': false,
        'contains_personal_data': true,
        'warning':
            'This folder is plain text plus image files. Keep it on this phone '
            'or move it somewhere you control; do not upload it to a public '
            'location.',
      },
      'includes': [
        'notes',
        'plans',
        'comments',
        'anniversaries',
        'daily question history',
        'note images (original bytes)',
      ],
      'excludes': [
        'a locked daily-question partner answer',
        'account credentials, tokens and keys',
        'other couples and other accounts',
      ],
    };

    final manifestJson = const JsonEncoder.withIndent('  ').convert(manifest);
    final manifestBytesList = utf8.encode(manifestJson);
    final manifestFile = File(
      '${directory.path}${Platform.pathSeparator}manifest.json',
    );
    await manifestFile.writeAsBytes(manifestBytesList, flush: true);
    files.add(
      ExportFileDigest(
        path: 'manifest.json',
        bytes: manifestBytesList.length,
        sha256: sha256Hex(manifestBytesList),
      ),
    );

    return ExportResult(
      directory: directory.path,
      manifestPath: manifestFile.path,
      entriesPath: entriesFile.path,
      manifestBytes: manifestBytesList.length,
      entriesBytes: entriesBytesList.length,
      files: List<ExportFileDigest>.unmodifiable(files),
      attachments: List<ExportAttachment>.unmodifiable(attachments),
      completeness: completeness,
      entriesSha256: files.first.sha256,
    );
  }

  static Map<String, int> _countsFor(List<ExportEntry> entries) {
    final counts = <String, int>{};
    for (final kind in kExportKinds) {
      counts[kind] = 0;
    }
    for (final entry in entries) {
      counts[entry.kind] = (counts[entry.kind] ?? 0) + 1;
    }
    return counts;
  }

  static String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String _stamp(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${at.year}${two(at.month)}${two(at.day)}-'
        '${two(at.hour)}${two(at.minute)}${two(at.second)}';
  }

  static const Set<String> _imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.heic',
    '.gif',
  };

  static String _extensionOf(String storagePath) {
    final dot = storagePath.lastIndexOf('.');
    if (dot < 0) return '.bin';
    final extension = storagePath.substring(dot).toLowerCase();
    return _imageExtensions.contains(extension) ? extension : '.bin';
  }
}

/// SHA-256 of [bytes], lowercase hex.
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();
