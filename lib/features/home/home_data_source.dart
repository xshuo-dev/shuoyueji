import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/note_image_storage.dart';

/// Raised when one home request exceeds its budget.
///
/// Kept distinct from a network error so the UI can tell "slow" apart from
/// "offline" and, more importantly, so no future can hang forever behind a
/// spinner.
class HomeRequestTimeout implements Exception {
  const HomeRequestTimeout(this.operation);

  final String operation;

  @override
  String toString() => 'HomeRequestTimeout($operation)';
}

/// The independent reads the home screen needs.
///
/// They are separate on purpose: "days together" and "next date" only need
/// [fetchAnniversaries]. They must never wait for notes, plans, the partner
/// activity feed, or a signed image URL.
abstract class HomeDataSource {
  Future<List<Map<String, dynamic>>> fetchAnniversaries(String spaceId);

  Future<List<Map<String, dynamic>>> fetchRecentNotes(String spaceId);

  Future<List<Map<String, dynamic>>> fetchRecentPlans(String spaceId);

  Future<List<Map<String, dynamic>>> fetchPartnerPlans({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  });

  Future<List<Map<String, dynamic>>> fetchPartnerNotes({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  });

  Future<List<Map<String, dynamic>>> fetchPartnerComments({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  });

  /// Returns a signed URL for [objectPath], or null when signing fails. The
  /// home card itself must still render when the image URL is unavailable.
  Future<String?> signNoteImage(String objectPath);
}

/// Supabase implementation.
///
/// Every call is bounded by [timeout]. Without it a stalled socket keeps the
/// first-paint spinners alive indefinitely, which is exactly the reported
/// "home keeps loading" behaviour.
class SupabaseHomeDataSource implements HomeDataSource {
  SupabaseHomeDataSource({
    SupabaseClient? clientOverride,
    this.timeout = const Duration(seconds: 8),
    NoteImageStorage storageOverride = const NoteImageStorage(),
  }) : _client = clientOverride,
       _storage = storageOverride;

  final SupabaseClient? _client;
  final NoteImageStorage _storage;

  /// Per-request budget. Eight seconds is long enough for a slow mobile
  /// network and short enough that a wedged request becomes a retry state
  /// instead of an endless spinner.
  final Duration timeout;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Future<T> _bounded<T>(String operation, Future<T> Function() run) async {
    try {
      return await run().timeout(timeout);
    } on TimeoutException {
      throw HomeRequestTimeout(operation);
    }
  }

  static List<Map<String, dynamic>> _rows(Object? response) {
    if (response is List) {
      return response
          .whereType<Map<String, dynamic>>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }
    return const [];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchAnniversaries(String spaceId) {
    return _bounded('anniversaries', () async {
      final response = await _supabase
          .from('anniversaries')
          .select('type, title, date')
          .eq('couple_space_id', spaceId);
      return _rows(response);
    });
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentNotes(String spaceId) {
    return _bounded('notes', () async {
      final response = await _supabase
          .from('notes')
          .select('id, body, authored_at, image_paths')
          .eq('couple_space_id', spaceId)
          .filter('deleted_at', 'is', null)
          .order('authored_at', ascending: false);
      return _rows(response);
    });
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRecentPlans(String spaceId) {
    return _bounded('plans', () async {
      final response = await _supabase
          .from('plans')
          .select('id, title, created_at')
          .eq('couple_space_id', spaceId)
          .filter('deleted_at', 'is', null)
          .order('created_at', ascending: false);
      return _rows(response);
    });
  }

  String _sinceValue(DateTime since) => since.toUtc().toIso8601String();

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerPlans({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) {
    return _bounded('partner-plans', () async {
      final response = await _supabase
          .from('plans')
          .select('title, created_at')
          .eq('couple_space_id', spaceId)
          .filter('deleted_at', 'is', null)
          .neq('created_by', selfProfileId)
          .gt('created_at', _sinceValue(since))
          .order('created_at', ascending: false)
          .limit(20);
      return _rows(response);
    });
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerNotes({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) {
    return _bounded('partner-notes', () async {
      final response = await _supabase
          .from('notes')
          .select('body, authored_at')
          .eq('couple_space_id', spaceId)
          .filter('deleted_at', 'is', null)
          .neq('author_profile_id', selfProfileId)
          .gt('authored_at', _sinceValue(since))
          .order('authored_at', ascending: false)
          .limit(20);
      return _rows(response);
    });
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPartnerComments({
    required String spaceId,
    required String selfProfileId,
    required DateTime since,
  }) {
    return _bounded('partner-comments', () async {
      final response = await _supabase
          .from('entry_comments')
          .select('body, entry_type, created_at')
          .eq('couple_space_id', spaceId)
          .filter('deleted_at', 'is', null)
          .neq('author_profile_id', selfProfileId)
          .gt('created_at', _sinceValue(since))
          .order('created_at', ascending: false)
          .limit(20);
      return _rows(response);
    });
  }

  @override
  Future<String?> signNoteImage(String objectPath) async {
    try {
      final urls = await _storage
          .createSignedUrls([objectPath])
          .timeout(timeout);
      if (urls.isEmpty) return null;
      return urls.first;
    } catch (_) {
      return null;
    }
  }
}
