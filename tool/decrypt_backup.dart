// Offline decryptor for `.syjbackup` files.
//
// It reuses the exact same container code the app ships with, so an offline
// restore can never drift from what the app produced. The password is read from
// stdin (never from argv, never from an environment variable) so it does not
// end up in shell history or in a process listing.
//
// Usage:
//   dart run tool/decrypt_backup.dart --in <file.syjbackup> --out <dir>
//   <password on stdin>
//
// The output directory receives `manifest.json`, `entries.json` and
// `attachments/<sha16>.<ext>`, which is exactly the layout
// `tools/restore_verify.mjs --verify` expects.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:between_us/data/secure_backup.dart';

import 'secret_line.dart';

Future<int> main(List<String> argv) async {
  final args = <String, String>{};
  for (var i = 0; i < argv.length; i++) {
    final flag = argv[i];
    if (!flag.startsWith('--')) continue;
    final value = i + 1 < argv.length ? argv[i + 1] : '';
    args[flag.substring(2)] = value;
    i++;
  }

  final inputPath = args['in'];
  final outputPath = args['out'];
  if (inputPath == null || outputPath == null) {
    stderr.writeln('usage: dart run tool/decrypt_backup.dart '
        '--in <file.syjbackup> --out <dir>  (password on stdin)');
    return 64;
  }
  final input = File(inputPath);
  if (!input.existsSync()) {
    stderr.writeln('DECRYPT=FAIL reason=input-missing');
    return 66;
  }

  final password = await readSecretLine();
  if (password.isEmpty) {
    stderr.writeln('DECRYPT=FAIL reason=no-password');
    return 65;
  }

  final SecureBackupOpened opened;
  try {
    opened = SecureBackupCodec().decrypt(
      password: password,
      bytes: await input.readAsBytes(),
    );
  } on SecureBackupException catch (error) {
    // Never echo the password or any plaintext: only the error class.
    stderr.writeln('DECRYPT=FAIL reason=${error.error.name}');
    return 65;
  }

  final SecureBackupPayload payload;
  try {
    payload = SecureBackupPayload.fromJson(opened.payload);
    payload.verify();
  } on SecureBackupException catch (error) {
    stderr.writeln('DECRYPT=FAIL reason=${error.error.name}');
    return 65;
  }

  final out = Directory(outputPath);
  if (out.existsSync()) {
    await out.delete(recursive: true);
  }
  await out.create(recursive: true);

  final entriesJson = payload.entriesJson ?? _canonicalEntries(payload.entries);
  await File('${out.path}${Platform.pathSeparator}entries.json')
      .writeAsString(entriesJson, flush: true);
  await File('${out.path}${Platform.pathSeparator}manifest.json').writeAsString(
    const JsonEncoder.withIndent('  ').convert(payload.manifest),
    flush: true,
  );

  final attachments = Directory(
    '${out.path}${Platform.pathSeparator}attachments',
  )..createSync(recursive: true);
  for (final attachment in payload.attachments) {
    final file = File(
      '${attachments.path}${Platform.pathSeparator}'
      '${attachment.path.split('/').last}',
    );
    await file.writeAsBytes(attachment.bytes, flush: true);
  }

  stdout.writeln(
    'DECRYPT=OK entries=${payload.entries.length} '
    'attachments=${payload.attachments.length} '
    'space=${payload.spaceId} kdf=${opened.kdf.name} '
    'm=${opened.kdf.memoryKib} t=${opened.kdf.iterations} '
    'p=${opened.kdf.parallelism} cipher=${opened.cipher.name}',
  );
  return 0;
}

String _canonicalEntries(List<Map<String, Object?>> entries) =>
    const JsonEncoder.withIndent('  ').convert(entries);
