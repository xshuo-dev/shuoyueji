// Builds a `.syjbackup` container from an already-verified plaintext export.
//
// This is a local harness helper, not part of the app: it lets the acceptance
// run wrap the exact same bundle the app writes into the real encrypted
// container, so the offline decrypt + restore checks exercise shipping code
// (`SecureBackupCodec`) rather than a re-implementation.
//
// Usage:
//   <password on stdin>
//   dart run tool/encrypt_sample_backup.dart \
//     --in <plaintext export dir> --out <file.syjbackup> \
//     --space <couple space id> [--app-version 0.6.3]
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:between_us/data/secure_backup.dart';

import 'secret_line.dart';

Future<int> main(List<String> argv) async {
  final args = <String, String>{};
  for (var i = 0; i < argv.length; i++) {
    final flag = argv[i];
    if (!flag.startsWith('--')) continue;
    args[flag.substring(2)] = i + 1 < argv.length ? argv[i + 1] : '';
    i++;
  }
  final inputDir = args['in'];
  final outputPath = args['out'];
  final spaceId = args['space'];
  if (inputDir == null || outputPath == null || spaceId == null) {
    stderr.writeln('usage: dart run tool/encrypt_sample_backup.dart '
        '--in <dir> --out <file.syjbackup> --space <id> [--app-version x.y.z] '
        '(password on stdin)');
    return 64;
  }
  final password = await readSecretLine();
  if (password.isEmpty) {
    stderr.writeln('ENCRYPT=FAIL reason=no-password');
    return 65;
  }

  final dir = Directory(inputDir);
  if (!dir.existsSync()) {
    stderr.writeln('ENCRYPT=FAIL reason=input-missing');
    return 66;
  }
  final manifestFile = File('${dir.path}${Platform.pathSeparator}manifest.json');
  final entriesFile = File('${dir.path}${Platform.pathSeparator}entries.json');
  if (!manifestFile.existsSync() || !entriesFile.existsSync()) {
    stderr.writeln('ENCRYPT=FAIL reason=input-incomplete');
    return 66;
  }

  final entriesJson = await entriesFile.readAsString();
  final entries = (jsonDecode(entriesJson) as List)
      .cast<Map<String, dynamic>>()
      .map((entry) => entry.cast<String, Object?>())
      .toList();
  final manifest = (jsonDecode(await manifestFile.readAsString()) as Map)
      .cast<String, Object?>();

  final attachments = <SecureBackupAttachment>[];
  final attachmentsDir = Directory(
    '${dir.path}${Platform.pathSeparator}attachments',
  );
  if (attachmentsDir.existsSync()) {
    for (final file in attachmentsDir.listSync().whereType<File>()) {
      final bytes = await file.readAsBytes();
      attachments.add(
        SecureBackupAttachment(
          path: 'attachments/${file.uri.pathSegments.last}',
          sha256: sha256Hex(bytes),
          bytes: bytes,
        ),
      );
    }
  }

  final payload = SecureBackupPayload(
    appVersion: args['app-version'] ?? '0.6.3',
    exportedAt: DateTime.now().toUtc(),
    spaceId: spaceId,
    manifest: manifest,
    entries: entries,
    attachments: attachments,
    entriesJson: entriesJson,
  );
  payload.verify();

  final encrypted = SecureBackupCodec().encrypt(
    password: password,
    payload: payload.toJson(),
  );
  await File(outputPath).writeAsBytes(encrypted, flush: true);

  // Read the file we just wrote back and decrypt it before reporting success.
  final opened = SecureBackupCodec().decrypt(
    password: password,
    bytes: await File(outputPath).readAsBytes(),
  );
  SecureBackupPayload.fromJson(opened.payload).verify();

  stdout.writeln(
    'ENCRYPT=OK bytes=${encrypted.length} entries=${entries.length} '
    'attachments=${attachments.length} sha256=${sha256Hex(encrypted)}',
  );
  return 0;
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();
