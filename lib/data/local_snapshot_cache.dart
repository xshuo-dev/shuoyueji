import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One device-local snapshot of a Supabase payload.
///
/// [savedAt] is kept so callers can decide whether a snapshot is fresh enough
/// to paint without a spinner, or only good enough for an offline fallback.
class LocalSnapshot {
  const LocalSnapshot({required this.data, required this.savedAt});

  final Map<String, dynamic> data;
  final DateTime savedAt;

  Map<String, dynamic>? mapField(String key) {
    final value = data[key];
    return value is Map<String, dynamic> ? value : null;
  }

  List<dynamic>? listField(String key) {
    final value = data[key];
    return value is List ? value : null;
  }

  bool? boolField(String key) {
    final value = data[key];
    return value is bool ? value : null;
  }

  String? stringField(String key) {
    final value = data[key];
    return value is String ? value : null;
  }
}

/// Read-only, device-local copy of a Supabase payload.
///
/// Contract:
///  - every key is scoped by `userId` and, when the rows belong to a couple
///    space, by `spaceId`; switching accounts or unbinding can never surface
///    another couple's rows;
///  - a snapshot is never authoritative: callers paint it first and refresh
///    from Supabase in the background;
///  - private partner data a device must not keep (locked daily-QA answers,
///    partner cycle records) is never handed to [write] by callers;
///  - every operation swallows storage failures, so a broken cache can slow
///    the app down but cannot break it.
abstract class LocalSnapshotCache {
  Future<void> write({
    required String namespace,
    required String userId,
    String? spaceId,
    required Map<String, dynamic> data,
  });

  Future<LocalSnapshot?> read({
    required String namespace,
    required String userId,
    String? spaceId,
  });

  /// Drops every snapshot for one couple space (unbind, space switch).
  Future<void> clearSpace({required String userId, required String spaceId});

  /// Drops every snapshot ever written for one account (sign-out, account
  /// switch, account deletion).
  Future<void> clearUser(String userId);

  Future<void> clearAll();
}

class SharedPreferencesSnapshotCache implements LocalSnapshotCache {
  SharedPreferencesSnapshotCache({Future<SharedPreferences> Function()? prefs})
    : _prefsLoader = prefs ?? SharedPreferences.getInstance;

  static const String keyPrefix = 'local_first_snapshot_v1';

  final Future<SharedPreferences> Function() _prefsLoader;

  String _key({required String namespace, required String userId, String? spaceId}) {
    return '$keyPrefix.$namespace.$userId.${spaceId ?? 'account'}';
  }

  @override
  Future<void> write({
    required String namespace,
    required String userId,
    String? spaceId,
    required Map<String, dynamic> data,
  }) async {
    try {
      final prefs = await _prefsLoader();
      final payload = jsonEncode({
        'savedAt': DateTime.now().toUtc().toIso8601String(),
        'data': data,
      });
      await prefs.setString(
        _key(namespace: namespace, userId: userId, spaceId: spaceId),
        payload,
      );
    } catch (_) {
      // A cache that cannot be written only costs one spinner later.
    }
  }

  @override
  Future<LocalSnapshot?> read({
    required String namespace,
    required String userId,
    String? spaceId,
  }) async {
    try {
      final prefs = await _prefsLoader();
      final raw = prefs.getString(
        _key(namespace: namespace, userId: userId, spaceId: spaceId),
      );
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) return null;
      final savedAtRaw = decoded['savedAt'];
      final savedAt = savedAtRaw is String
          ? DateTime.tryParse(savedAtRaw) ?? DateTime.fromMillisecondsSinceEpoch(0)
          : DateTime.fromMillisecondsSinceEpoch(0);
      return LocalSnapshot(data: data, savedAt: savedAt.toLocal());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearSpace({required String userId, required String spaceId}) async {
    try {
      final prefs = await _prefsLoader();
      final prefix = '$keyPrefix.';
      for (final key in prefs.getKeys().where((key) => key.startsWith(prefix)).toList()) {
        if (key.contains('.$userId.') && key.endsWith('.$spaceId')) {
          await prefs.remove(key);
        }
      }
    } catch (_) {
      // Best effort.
    }
  }

  @override
  Future<void> clearUser(String userId) async {
    try {
      final prefs = await _prefsLoader();
      final needle = '.$userId.';
      for (final key in prefs.getKeys().where((key) => key.startsWith(keyPrefix)).toList()) {
        if (key.contains(needle)) {
          await prefs.remove(key);
        }
      }
    } catch (_) {
      // Best effort.
    }
  }

  @override
  Future<void> clearAll() async {
    try {
      final prefs = await _prefsLoader();
      for (final key in prefs.getKeys().where((key) => key.startsWith(keyPrefix)).toList()) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Best effort.
    }
  }
}

/// In-memory implementation for widget tests and for platforms without
/// `SharedPreferences` plugins registered.
class MemorySnapshotCache implements LocalSnapshotCache {
  final Map<String, LocalSnapshot> _entries = <String, LocalSnapshot>{};

  @override
  Future<void> write({
    required String namespace,
    required String userId,
    String? spaceId,
    required Map<String, dynamic> data,
  }) async {
    _entries[_key(namespace: namespace, userId: userId, spaceId: spaceId)] =
        LocalSnapshot(data: Map<String, dynamic>.of(data), savedAt: DateTime.now());
  }

  @override
  Future<LocalSnapshot?> read({
    required String namespace,
    required String userId,
    String? spaceId,
  }) async {
    return _entries[_key(namespace: namespace, userId: userId, spaceId: spaceId)];
  }

  @override
  Future<void> clearSpace({required String userId, required String spaceId}) async {
    _entries.removeWhere(
      (key, _) => key.contains('.$userId.') && key.endsWith('.$spaceId'),
    );
  }

  @override
  Future<void> clearUser(String userId) async {
    _entries.removeWhere((key, _) => key.contains('.$userId.'));
  }

  @override
  Future<void> clearAll() async => _entries.clear();

  String _key({required String namespace, required String userId, String? spaceId}) {
    return '$namespace.$userId.${spaceId ?? 'account'}';
  }
}
