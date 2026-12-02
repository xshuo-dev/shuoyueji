import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:path_provider/path_provider.dart';

import '../../data/data_export.dart';
import '../../data/export_data_source.dart';
import '../../data/export_pager.dart';
import '../../data/secure_backup.dart';

/// What one encrypted export produced. Everything reported here is safe to
/// show in the UI — no space id, no body text, no file names of private media.
class SecureExportResult {
  const SecureExportResult({
    required this.filePath,
    required this.bytes,
    required this.sha256,
    required this.counts,
    required this.attachmentCount,
    required this.verified,
  });

  final String filePath;
  final int bytes;
  final String sha256;
  final Map<String, int> counts;
  final int attachmentCount;

  /// True when the freshly written file was decrypted again and every digest
  /// matched before the flow reported success.
  final bool verified;
}

class SecureExportOutcome {
  const SecureExportOutcome._({this.result, this.error, this.problems = const []});

  const SecureExportOutcome.success(SecureExportResult result)
    : this._(result: result);

  const SecureExportOutcome.failed(String error, {List<String> problems = const []})
    : this._(error: error, problems: problems);

  final SecureExportResult? result;
  final String? error;
  final List<String> problems;

  bool get isSuccess => result != null;
}

/// Builds one password-encrypted `.syjbackup` file.
///
/// The plaintext bundle is produced in a private, app-owned staging directory,
/// immediately encrypted, and then deleted in a `finally` block — including on
/// cancellation or failure. A partial or incomplete export never produces a
/// file, so a successful file always means "complete and verified".
class EncryptedExportFlow {
  EncryptedExportFlow({
    MemoryExportDataSource? dataSource,
    SecureBackupCodec? codec,
    DateTime Function()? clock,
    this.root,
  }) : _dataSource = dataSource ?? SupabaseMemoryExportDataSource(),
       _codec = codec ?? SecureBackupCodec(),
       _clock = clock ?? DateTime.now;

  final MemoryExportDataSource _dataSource;
  final SecureBackupCodec _codec;
  final DateTime Function() _clock;
  /// Overrides the documents directory in tests.
  final Directory? root;

  Future<SecureExportOutcome> run({
    required String spaceId,
    required String password,
    String? selfProfileId,
    bool Function()? isCancelled,
  }) async {
    if (spaceId.isEmpty) {
      return const SecureExportOutcome.failed('missing_couple_space');
    }
    final policy = validateBackupPassword(password);
    if (policy != null) {
      return SecureExportOutcome.failed(policy.name);
    }

    final problems = <String>[];
    final exportedCounts = <String, int>{};
    final duplicateCounts = <String, int>{};

    Future<PagedFetch<T>?> read<T>(
      String kind,
      Future<PagedFetch<T>> Function(String spaceId) load,
    ) async {
      try {
        final fetch = await load(spaceId);
        exportedCounts[kind] = fetch.count;
        if (fetch.duplicates > 0) duplicateCounts[kind] = fetch.duplicates;
        if (!fetch.complete) {
          problems.add('$kind:${fetch.stop.name}');
        }
        return fetch;
      } on Object {
        problems.add('$kind:failed');
        return null;
      }
    }

    final notes = await read('notes', _dataSource.loadNotes);
    if (isCancelled?.call() ?? false) return const SecureExportOutcome.failed('cancelled');
    final plans = await read('plans', _dataSource.loadPlans);
    if (isCancelled?.call() ?? false) return const SecureExportOutcome.failed('cancelled');
    final comments = await read('comments', _dataSource.loadComments);
    if (isCancelled?.call() ?? false) return const SecureExportOutcome.failed('cancelled');
    final anniversaries = await read('anniversaries', _dataSource.loadAnniversaries);
    if (isCancelled?.call() ?? false) return const SecureExportOutcome.failed('cancelled');
    final dailyQa = await read('daily_qa', _dataSource.loadDailyQa);

    // An incomplete page walk must not masquerade as a usable backup.
    if (problems.isNotEmpty) {
      return SecureExportOutcome.failed('incomplete', problems: problems);
    }

    final completeness = ExportCompleteness(
      complete: true,
      problems: const [],
      missingAttachments: const [],
      exportedCounts: exportedCounts,
      pageCounts: const {},
      duplicateCounts: duplicateCounts,
    );

    final bundle = MemoryExportBuilder.build(
      spaceId: spaceId,
      exportedAt: _clock(),
      notes: notes?.items ?? const [],
      plans: plans?.items ?? const [],
      comments: comments?.items ?? const [],
      anniversaries: anniversaries?.items ?? const [],
      dailyQa: dailyQa?.items ?? const [],
      dailyQaAuthorId: selfProfileId,
      completeness: completeness,
    );

    final base = root ?? await getApplicationDocumentsDirectory();
    final stamp = _stamp(bundle.exportedAt);
    final staging = Directory(
      '${base.path}${Platform.pathSeparator}exports${Platform.pathSeparator}.staging-$stamp',
    );
    final backupDir = Directory(
      '${base.path}${Platform.pathSeparator}backups',
    );
    final target = File(
      '${backupDir.path}${Platform.pathSeparator}between-us-$stamp'
      '$kSecureBackupExtension',
    );
    final part = File('${target.path}.part');

    try {
      await staging.create(recursive: true);
      final plain = await MemoryExportBuilder.write(
        bundle: bundle,
        root: staging,
        loadAttachment: _dataSource.loadAttachment,
      );
      if (!plain.completeness.complete) {
        return SecureExportOutcome.failed(
          'incomplete',
          problems: plain.completeness.problems,
        );
      }
      if (isCancelled?.call() ?? false) return const SecureExportOutcome.failed('cancelled');

      final payload = await _readBackBundle(
        plain: plain,
        bundle: bundle,
      );
      payload.verify();

      final encrypted = _codec.encrypt(
        password: password,
        payload: payload.toJson(),
      );
      await backupDir.create(recursive: true);
      await part.writeAsBytes(encrypted, flush: true);

      // Decrypt what actually landed on disk and re-check every digest before
      // renaming into place: a half-written or corrupted file is never kept.
      final probe = await part.readAsBytes();
      final opened = _codec.decrypt(password: password, bytes: probe);
      SecureBackupPayload.fromJson(opened.payload).verify();
      if (target.existsSync()) {
        await target.delete();
      }
      await part.rename(target.path);

      return SecureExportOutcome.success(
        SecureExportResult(
          filePath: target.path,
          bytes: encrypted.length,
          sha256: sha256.convert(encrypted).toString(),
          counts: bundle.countsByKind,
          attachmentCount: payload.attachments.length,
          verified: true,
        ),
      );
    } on FileSystemException catch (error) {
      await _swallow(part);
      final full = error.osError?.errorCode == 28 || error.message.contains('No space');
      return SecureExportOutcome.failed(full ? 'storage_full' : 'io_error');
    } on SecureBackupException catch (error) {
      await _swallow(part);
      return SecureExportOutcome.failed(error.error.name);
    } finally {
      // The plaintext staging tree never outlives this call, and the empty
      // scaffolding directories go with it.
      await _deleteQuietly(staging);
      await _pruneEmpty(staging.parent);
      await _pruneEmpty(backupDir);
      await _swallow(part);
    }
  }

  Future<SecureBackupPayload> _readBackBundle({
    required ExportResult plain,
    required ExportBundle bundle,
  }) async {
    final manifestFile = File(plain.manifestPath);
    final manifest =
        (jsonDecode(await manifestFile.readAsString()) as Map)
            .cast<String, Object?>();
    final entriesJson = await File(plain.entriesPath).readAsString();
    final entries =
        (jsonDecode(entriesJson) as List)
            .map((entry) => (entry as Map).cast<String, Object?>())
            .toList(growable: false);
    final attachments = <SecureBackupAttachment>[];
    for (final attachment in plain.attachments) {
      final bytes = await File(
        '${plain.directory}${Platform.pathSeparator}${attachment.file}',
      ).readAsBytes();
      attachments.add(
        SecureBackupAttachment(
          path: attachment.file,
          sha256: attachment.sha256,
          bytes: bytes,
        ),
      );
    }
    return SecureBackupPayload(
      appVersion: kExportAppVersion,
      exportedAt: bundle.exportedAt,
      spaceId: bundle.spaceId,
      manifest: manifest,
      entries: entries,
      attachments: attachments,
      entriesJson: entriesJson,
    );
  }

  static String _stamp(DateTime instant) {
    final local = instant.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}${two(local.month)}${two(local.day)}'
        '-${two(local.hour)}${two(local.minute)}${two(local.second)}';
  }

  static Future<void> _swallow(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on Object {
      // Best effort: the file is a `.part` that no one reads.
    }
  }

  /// Removes [directory] when the export left it empty, so neither a failed
  /// nor a successful run leaves scaffolding behind.
  static Future<void> _pruneEmpty(Directory directory) async {
    try {
      if (!directory.existsSync()) return;
      if (directory.listSync().isNotEmpty) return;
      await directory.delete();
    } on FileSystemException {
      // An empty directory is not a privacy leak; nothing else to do.
    }
  }

  static Future<void> _deleteQuietly(Directory directory) async {
    try {
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    } on Object {
      // Best effort: staging lives inside the app sandbox.
    }
  }
}
