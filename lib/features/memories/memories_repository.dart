import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/models/memory_models.dart';

enum MemoryFailureKind {
  letterStillSealed,
  letterAlreadyDelivered,
  letterConflict,
  bucketConflict,
  notMember,
  notFound,
  invalidInput,
  unknown,
}

class MemoryException implements Exception {
  const MemoryException(this.kind, {this.cause});

  final MemoryFailureKind kind;
  final Object? cause;

  bool get isRetryable => kind == MemoryFailureKind.unknown;

  @override
  String toString() => 'MemoryException($kind, $cause)';
}

/// Maps the RPC-raised SQL messages onto UI outcomes. All ownership, sealing
/// and conflict rules live in the database; this only interprets the reply.
MemoryException memoryFailure(Object error) {
  if (error is MemoryException) return error;
  if (error is PostgrestException) {
    final message = error.message;
    if (message.contains('letter_still_sealed')) {
      return MemoryException(MemoryFailureKind.letterStillSealed, cause: error);
    }
    if (message.contains('letter_already_delivered') ||
        message.contains('opened_letter_cannot_be_deleted')) {
      return MemoryException(
        MemoryFailureKind.letterAlreadyDelivered,
        cause: error,
      );
    }
    if (message.contains('letter_conflict')) {
      return MemoryException(MemoryFailureKind.letterConflict, cause: error);
    }
    if (message.contains('bucket_conflict')) {
      return MemoryException(MemoryFailureKind.bucketConflict, cause: error);
    }
    if (message.contains('not an active couple member') ||
        error.code == '42501') {
      return MemoryException(MemoryFailureKind.notMember, cause: error);
    }
    if (message.contains('_not_found')) {
      return MemoryException(MemoryFailureKind.notFound, cause: error);
    }
    if (message.contains('invalid_') ||
        message.contains('_too_long') ||
        message.contains('_out_of_window')) {
      return MemoryException(MemoryFailureKind.invalidInput, cause: error);
    }
  }
  if (error is AuthException) {
    return MemoryException(MemoryFailureKind.notMember, cause: error);
  }
  return MemoryException(MemoryFailureKind.unknown, cause: error);
}

abstract class MemoriesRepository {
  Future<List<TimeLetter>> fetchLetters(String coupleSpaceId);

  Future<TimeLetterSummary> fetchLetterSummary(String coupleSpaceId);

  Future<TimeLetter> createLetter({
    required String coupleSpaceId,
    required String body,
    required DateTime deliverAt,
    String? title,
  });

  Future<TimeLetter> openLetter(String letterId);

  Future<bool> deleteLetter(String letterId);

  Future<List<BucketItem>> fetchBucketItems(String coupleSpaceId);

  Future<BucketProgress> fetchBucketProgress(String coupleSpaceId);

  Future<BucketItem> createBucketItem({
    required String coupleSpaceId,
    required String title,
    String? note,
  });

  Future<BucketItem> updateBucketItem({
    required String itemId,
    required int expectedRevision,
    String? title,
    String? note,
    bool? completed,
    String? photoPath,
    bool clearPhoto = false,
  });

  Future<bool> deleteBucketItem(String itemId);

  Future<List<TimelineEntry>> fetchTimeline(
    String coupleSpaceId, {
    int? year,
    int? month,
  });
}

class SupabaseMemoriesRepository implements MemoriesRepository {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<List<TimeLetter>> fetchLetters(String coupleSpaceId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'list_time_letters',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return _asList(data).map(TimeLetter.fromJson).toList(growable: false);
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<TimeLetterSummary> fetchLetterSummary(String coupleSpaceId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'time_letter_summary',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return TimeLetterSummary.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<TimeLetter> createLetter({
    required String coupleSpaceId,
    required String body,
    required DateTime deliverAt,
    String? title,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'create_time_letter',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_body': body,
          'p_deliver_at': deliverAt.toUtc().toIso8601String(),
          'p_title': title,
        },
      );
      return TimeLetter.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<TimeLetter> openLetter(String letterId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'open_time_letter',
        params: {'p_letter_id': letterId},
      );
      return TimeLetter.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<bool> deleteLetter(String letterId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'delete_time_letter',
        params: {'p_letter_id': letterId},
      );
      return data == true;
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<List<BucketItem>> fetchBucketItems(String coupleSpaceId) async {
    try {
      final rows = await _client
          .from('couple_bucket_items')
          .select()
          .eq('couple_space_id', coupleSpaceId)
          .isFilter('deleted_at', null)
          .order('sort_index', ascending: true);
      return rows
          .whereType<Map<String, dynamic>>()
          .map(BucketItem.fromJson)
          .toList(growable: false);
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<BucketProgress> fetchBucketProgress(String coupleSpaceId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'bucket_progress',
        params: {'p_couple_space_id': coupleSpaceId},
      );
      return BucketProgress.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<BucketItem> createBucketItem({
    required String coupleSpaceId,
    required String title,
    String? note,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'create_bucket_item',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_title': title,
          'p_note': note,
        },
      );
      return BucketItem.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<BucketItem> updateBucketItem({
    required String itemId,
    required int expectedRevision,
    String? title,
    String? note,
    bool? completed,
    String? photoPath,
    bool clearPhoto = false,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'update_bucket_item',
        params: {
          'p_item_id': itemId,
          'p_expected_revision': expectedRevision,
          'p_title': title,
          'p_note': note,
          'p_completed': completed,
          'p_photo_path': photoPath,
          'p_clear_photo': clearPhoto,
        },
      );
      return BucketItem.fromJson(_asMap(data));
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<bool> deleteBucketItem(String itemId) async {
    try {
      final data = await _client.rpc<dynamic>(
        'delete_bucket_item',
        params: {'p_item_id': itemId},
      );
      return data == true;
    } catch (error) {
      throw memoryFailure(error);
    }
  }

  @override
  Future<List<TimelineEntry>> fetchTimeline(
    String coupleSpaceId, {
    int? year,
    int? month,
  }) async {
    try {
      final data = await _client.rpc<dynamic>(
        'get_memory_timeline',
        params: {
          'p_couple_space_id': coupleSpaceId,
          'p_year': year,
          'p_month': month,
        },
      );
      return _asList(data).map(TimelineEntry.fromJson).toList(growable: false);
    } catch (error) {
      throw memoryFailure(error);
    }
  }
}

List<Map<String, dynamic>> _asList(dynamic data) {
  if (data is! List) return const <Map<String, dynamic>>[];
  return data.whereType<Map<String, dynamic>>().toList(growable: false);
}

Map<String, dynamic> _asMap(dynamic data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  throw const FormatException('expected a JSON object from the RPC');
}
