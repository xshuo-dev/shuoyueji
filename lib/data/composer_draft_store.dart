import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A single half-written composer body, restored the next time the same person
/// opens the same composer in the same couple space.
@immutable
class ComposerDraft {
  const ComposerDraft({required this.body, required this.savedAt});

  final String body;
  final DateTime savedAt;

  bool get isEmpty => body.trim().isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'body': body,
    'saved_at': savedAt.toUtc().toIso8601String(),
  };

  static ComposerDraft? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final body = raw['body'];
    if (body is! String) return null;
    final savedAt = raw['saved_at'];
    return ComposerDraft(
      body: body,
      savedAt: savedAt is String
          ? DateTime.tryParse(savedAt) ?? DateTime.now().toUtc()
          : DateTime.now().toUtc(),
    );
  }
}

/// Storage seam so tests do not need SharedPreferences.
abstract class ComposerDraftStoreAdapter {
  Future<Map<String, String>> readAll();
  Future<void> remove(String key);
  Future<void> write(String key, String value);
}

class PrefsComposerDraftStore implements ComposerDraftStoreAdapter {
  PrefsComposerDraftStore({this.prefs});

  SharedPreferences? prefs;

  Future<SharedPreferences> _instance() async {
    return prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<Map<String, String>> readAll() async {
    final prefs = await _instance();
    return <String, String>{
      for (final key in prefs.getKeys())
        if (key.startsWith(ComposerDraftStore.keyPrefix))
          key: prefs.getString(key) ?? '',
    };
  }

  @override
  Future<void> remove(String key) async {
    await (await _instance()).remove(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await (await _instance()).setString(key, value);
  }
}

class MemoryComposerDraftStore implements ComposerDraftStoreAdapter {
  MemoryComposerDraftStore([Map<String, String>? values])
    : values = values ?? <String, String>{};

  final Map<String, String> values;

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(values);

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

/// Local draft memory for the note/plan composers.
///
/// Scope is caller-supplied and must include the user id (and space id), so a
/// draft written by one account can never be restored for another: a shared
/// phone must not leak someone else's half-written note.
class ComposerDraftStore {
  ComposerDraftStore({ComposerDraftStoreAdapter? store})
    : _store = store ?? PrefsComposerDraftStore();

  static const String keyPrefix = 'between_us.composer_draft.v1.';

  static ComposerDraftStore? _shared;

  static ComposerDraftStore get shared => _shared ??= ComposerDraftStore();

  @visibleForTesting
  static void overrideShared(ComposerDraftStore? store) => _shared = store;

  final ComposerDraftStoreAdapter _store;

  String _key(String scope) => '$keyPrefix$scope';

  Future<ComposerDraft?> read(String scope) async {
    try {
      final all = await _store.readAll();
      final raw = all[_key(scope)];
      if (raw == null || raw.isEmpty) return null;
      final draft = ComposerDraft.fromJson(jsonDecode(raw));
      if (draft == null || draft.isEmpty) return null;
      return draft;
    } catch (error) {
      debugPrint('[draft] read failed: ${error.runtimeType}');
      return null;
    }
  }

  /// Stores [body]. Blank bodies delete the draft instead of persisting noise.
  Future<void> save(String scope, String body) async {
    try {
      if (body.trim().isEmpty) {
        await clear(scope);
        return;
      }
      final draft = ComposerDraft(
        body: body,
        savedAt: DateTime.now().toUtc(),
      );
      await _store.write(_key(scope), jsonEncode(draft.toJson()));
    } catch (error) {
      debugPrint('[draft] write failed: ${error.runtimeType}');
    }
  }

  Future<void> clear(String scope) async {
    try {
      await _store.remove(_key(scope));
    } catch (error) {
      debugPrint('[draft] clear failed: ${error.runtimeType}');
    }
  }

  /// Drops every draft ending in `|user|...`, called on sign-out.
  Future<void> clearForUser(String userId) async {
    try {
      final all = await _store.readAll();
      for (final key in all.keys) {
        // Scope shape is `<userId>|<spaceId|account>|<composer>`.
        final scope = key.substring(keyPrefix.length);
        if (scope.startsWith('$userId|')) {
          await _store.remove(key);
        }
      }
    } catch (error) {
      debugPrint('[draft] clearForUser failed: ${error.runtimeType}');
    }
  }
}

/// Debounces draft writes so typing does not hammer preferences.
class ComposerDraftAutosaver {
  ComposerDraftAutosaver({
    required this.scope,
    ComposerDraftStore? store,
    this.delay = const Duration(milliseconds: 700),
  }) : _store = store ?? ComposerDraftStore.shared;

  final String scope;
  final Duration delay;
  final ComposerDraftStore _store;
  Timer? _timer;
  String _pending = '';
  bool _disposed = false;

  void onChanged(String body) {
    if (_disposed) return;
    _pending = body;
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (_disposed) return;
      unawaited(_store.save(scope, _pending));
    });
  }

  /// Flushes whatever is pending (dialog closed, app backgrounded).
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_disposed) return;
    await _store.save(scope, _pending);
  }

  Future<void> clear() async {
    _timer?.cancel();
    _timer = null;
    await _store.clear(scope);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
