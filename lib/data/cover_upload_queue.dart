import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../features/home/home_cover.dart';

/// A cover photo the user picked that has not reached the server yet.
///
/// The bytes live in a private app directory next to this listing, so a
/// process kill can never strand the photo in a picker temp file.
class CoverUploadTask {
  const CoverUploadTask({
    required this.clientRequestId,
    required this.coupleSpaceId,
    required this.type,
    required this.createdAt,
    this.attempts = 0,
  });

  final String clientRequestId;
  final String coupleSpaceId;
  final CoverImageType type;
  final DateTime createdAt;
  final int attempts;

  CoverUploadTask withAttempt() => CoverUploadTask(
    clientRequestId: clientRequestId,
    coupleSpaceId: coupleSpaceId,
    type: type,
    createdAt: createdAt,
    attempts: attempts + 1,
  );

  Map<String, dynamic> toJson() => {
    'client_request_id': clientRequestId,
    'couple_space_id': coupleSpaceId,
    'type': type.extension,
    'created_at': createdAt.toIso8601String(),
    'attempts': attempts,
  };

  static CoverUploadTask? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['client_request_id'];
    final spaceId = raw['couple_space_id'];
    final typeName = raw['type'];
    final created = raw['created_at'];
    if (id is! String || id.isEmpty) return null;
    if (spaceId is! String || spaceId.isEmpty) return null;
    if (typeName is! String) return null;
    final type = switch (typeName) {
      'jpg' => CoverImageType.jpeg,
      'png' => CoverImageType.png,
      'webp' => CoverImageType.webp,
      _ => null,
    };
    if (type == null) return null;
    final createdAt = created is String ? DateTime.tryParse(created) : null;
    if (createdAt == null) return null;
    final attempts = raw['attempts'];
    return CoverUploadTask(
      clientRequestId: id,
      coupleSpaceId: spaceId,
      type: type,
      createdAt: createdAt,
      attempts: attempts is int ? attempts : 0,
    );
  }
}

abstract class CoverUploadQueueStore {
  Future<List<CoverUploadTask>> load(String coupleSpaceId);
  Future<void> save(String coupleSpaceId, List<CoverUploadTask> tasks);
  Future<Uint8List?> readTaskBytes(CoverUploadTask task);
  Future<void> writeTaskBytes(CoverUploadTask task, Uint8List bytes);
  Future<void> removeTaskBytes(CoverUploadTask task);
  Future<void> purgeSpace(String coupleSpaceId);
  Future<void> purgeAll();
}

class MemoryCoverUploadQueueStore implements CoverUploadQueueStore {
  final Map<String, List<CoverUploadTask>> _queues = {};
  final Map<String, Uint8List> _bytes = {};

  @override
  Future<List<CoverUploadTask>> load(String coupleSpaceId) async {
    return List.unmodifiable(_queues[coupleSpaceId] ?? const []);
  }

  @override
  Future<void> save(String coupleSpaceId, List<CoverUploadTask> tasks) async {
    _queues[coupleSpaceId] = List.of(tasks);
  }

  @override
  Future<Uint8List?> readTaskBytes(CoverUploadTask task) async {
    return _bytes[task.clientRequestId];
  }

  @override
  Future<void> writeTaskBytes(CoverUploadTask task, Uint8List bytes) async {
    _bytes[task.clientRequestId] = bytes;
  }

  @override
  Future<void> removeTaskBytes(CoverUploadTask task) async {
    _bytes.remove(task.clientRequestId);
  }

  @override
  Future<void> purgeSpace(String coupleSpaceId) async {
    for (final task in _queues.remove(coupleSpaceId) ?? <CoverUploadTask>[]) {
      _bytes.remove(task.clientRequestId);
    }
  }

  @override
  Future<void> purgeAll() async {
    _queues.clear();
    _bytes.clear();
  }
}

class FileCoverUploadQueueStore implements CoverUploadQueueStore {
  FileCoverUploadQueueStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? _defaultDirectory;

  final Future<Directory> Function() _directoryProvider;
  Directory? _cachedDirectory;

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/cover_uploads');
  }

  Future<Directory?> _directory() async {
    if (_cachedDirectory != null) return _cachedDirectory;
    try {
      final dir = await _directoryProvider();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cachedDirectory = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Directory _spaceDir(Directory base, String coupleSpaceId) {
    final safe = coupleSpaceId.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');
    return Directory('${base.path}/$safe');
  }

  Future<void> _writeAtomically(File file, List<int> bytes) async {
    final temp = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await temp.writeAsBytes(bytes, flush: true);
    try {
      await temp.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temp.rename(file.path);
    }
  }

  @override
  Future<List<CoverUploadTask>> load(String coupleSpaceId) async {
    try {
      final base = await _directory();
      if (base == null) return const [];
      final file = File('${_spaceDir(base, coupleSpaceId).path}/queue.json');
      if (!await file.exists()) return const [];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const [];
      final tasks = <CoverUploadTask>[];
      for (final raw in decoded) {
        final task = CoverUploadTask.fromJson(raw);
        if (task != null) tasks.add(task);
      }
      return tasks;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save(String coupleSpaceId, List<CoverUploadTask> tasks) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, coupleSpaceId);
      if (!await spaceDir.exists()) await spaceDir.create(recursive: true);
      await _writeAtomically(
        File('${spaceDir.path}/queue.json'),
        utf8.encode(jsonEncode([for (final t in tasks) t.toJson()])),
      );
    } catch (_) {}
  }

  @override
  Future<Uint8List?> readTaskBytes(CoverUploadTask task) async {
    try {
      final base = await _directory();
      if (base == null) return null;
      final file = File(
        '${_spaceDir(base, task.coupleSpaceId).path}/${task.clientRequestId}.img',
      );
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeTaskBytes(CoverUploadTask task, Uint8List bytes) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, task.coupleSpaceId);
      if (!await spaceDir.exists()) await spaceDir.create(recursive: true);
      await _writeAtomically(
        File('${spaceDir.path}/${task.clientRequestId}.img'),
        bytes,
      );
    } catch (_) {}
  }

  @override
  Future<void> removeTaskBytes(CoverUploadTask task) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final file = File(
        '${_spaceDir(base, task.coupleSpaceId).path}/${task.clientRequestId}.img',
      );
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  @override
  Future<void> purgeSpace(String coupleSpaceId) async {
    try {
      final base = await _directory();
      if (base == null) return;
      final spaceDir = _spaceDir(base, coupleSpaceId);
      if (await spaceDir.exists()) {
        await spaceDir.delete(recursive: true);
      }
    } catch (_) {}
  }

  @override
  Future<void> purgeAll() async {
    try {
      final base = await _directory();
      if (base == null) return;
      if (await base.exists()) {
        await base.delete(recursive: true);
        _cachedDirectory = null;
      }
    } catch (_) {}
  }
}
