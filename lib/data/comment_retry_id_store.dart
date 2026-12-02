import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the client-generated comment id used for a write that has not been
/// confirmed yet.
///
/// Why this has to survive a process restart: a comment whose response was lost
/// is retried with **the same primary key**, so the server either inserts once
/// or answers `23505` (treated as success). If the id only lived in memory, a
/// kill between the request and the response would mint a new id on the retry
/// and produce a duplicate comment.
///
/// Entries are scoped by the fields that make a write identical, and are
/// dropped as soon as the write is confirmed.
abstract class CommentRetryIdStore {
  /// Returns the id already assigned to [key], or null when this is a new
  /// write.
  Future<String?> lookup(String key);

  /// Records the id for [key]. Best effort: a store that cannot write simply
  /// costs one extra duplicate-guard miss later, never a failure.
  Future<void> remember(String key, String id);

  /// Drops [key] once the write is confirmed (or rejected as duplicate).
  Future<void> forget(String key);
}

/// SharedPreferences-backed store.
///
/// The map is bounded so a long-lived account cannot accumulate ids for writes
/// that were never confirmed and never retried.
class PrefsCommentRetryIdStore implements CommentRetryIdStore {
  PrefsCommentRetryIdStore({this.prefs, this.key = defaultKey, this.maxEntries = 200});

  static const String defaultKey = 'between_us.comment_retry_ids.v1';

  final String key;
  final int maxEntries;
  SharedPreferences? prefs;

  Future<SharedPreferences> _instance() async {
    return prefs ??= await SharedPreferences.getInstance();
  }

  Future<Map<String, String>> _read() async {
    try {
      final raw = (await _instance()).getString(key);
      if (raw == null || raw.isEmpty) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      return decoded.map((k, v) => MapEntry('$k', '$v'));
    } catch (error) {
      debugPrint('[comment-retry] read failed: ${error.runtimeType}');
      return <String, String>{};
    }
  }

  Future<void> _write(Map<String, String> value) async {
    try {
      final prefs = await _instance();
      await prefs.setString(key, jsonEncode(value));
    } catch (error) {
      debugPrint('[comment-retry] write failed: ${error.runtimeType}');
    }
  }

  @override
  Future<String?> lookup(String key) async => (await _read())[key];

  @override
  Future<void> remember(String key, String id) async {
    final current = await _read();
    current.remove(key);
    current[key] = id;
    while (current.length > maxEntries) {
      current.remove(current.keys.first);
    }
    await _write(current);
  }

  @override
  Future<void> forget(String key) async {
    final current = await _read();
    if (current.remove(key) != null) await _write(current);
  }
}

/// In-memory store for tests.
class MemoryCommentRetryIdStore implements CommentRetryIdStore {
  MemoryCommentRetryIdStore();

  final Map<String, String> entries = <String, String>{};
  int writeCount = 0;

  @override
  Future<String?> lookup(String key) async => entries[key];

  @override
  Future<void> remember(String key, String id) async {
    writeCount++;
    entries[key] = id;
  }

  @override
  Future<void> forget(String key) async {
    if (entries.remove(key) != null) writeCount++;
  }
}
