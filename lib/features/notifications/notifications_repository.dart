import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/models/app_notification.dart';

abstract class NotificationsRepository {
  Future<List<AppNotification>> fetchPage({
    required String spaceId,
    required String selfProfileId,
    required bool unreadOnly,
    required int limit,
    required int offset,
  });

  Future<int> fetchUnreadCount({
    required String spaceId,
    required String selfProfileId,
  });

  Future<void> markRead({
    required String notificationId,
    required String selfProfileId,
  });

  Future<void> markAllRead({
    required String spaceId,
    required String selfProfileId,
  });

  Future<int> generateAnniversaryNotifications();

  Future<NotificationPreferences> fetchPreferences(String profileId);

  Future<void> savePreferences(
    String profileId,
    NotificationPreferences preferences,
  );

  Future<void> registerPushToken({
    required String spaceId,
    required String selfProfileId,
    required String token,
    String? deviceLabel,
  });

  Future<void> revokePushToken(String token);
}

/// Default no-op implementation used by older tests and offline screens.
abstract class NotificationsRepositoryBase implements NotificationsRepository {
  const NotificationsRepositoryBase();

  @override
  Future<List<AppNotification>> fetchPage({
    required String spaceId,
    required String selfProfileId,
    required bool unreadOnly,
    required int limit,
    required int offset,
  }) async => const [];

  @override
  Future<int> fetchUnreadCount({
    required String spaceId,
    required String selfProfileId,
  }) async => 0;

  @override
  Future<void> markRead({
    required String notificationId,
    required String selfProfileId,
  }) async {}

  @override
  Future<void> markAllRead({
    required String spaceId,
    required String selfProfileId,
  }) async {}

  @override
  Future<int> generateAnniversaryNotifications() async => 0;

  @override
  Future<NotificationPreferences> fetchPreferences(String profileId) async =>
      const NotificationPreferences();

  @override
  Future<void> savePreferences(
    String profileId,
    NotificationPreferences preferences,
  ) async {}

  @override
  Future<void> registerPushToken({
    required String spaceId,
    required String selfProfileId,
    required String token,
    String? deviceLabel,
  }) async {}

  @override
  Future<void> revokePushToken(String token) async {}
}

class SupabaseNotificationsRepository extends NotificationsRepositoryBase {
  SupabaseNotificationsRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<List<AppNotification>> fetchPage({
    required String spaceId,
    required String selfProfileId,
    required bool unreadOnly,
    required int limit,
    required int offset,
  }) async {
    var query = _client
        .from('notifications')
        .select()
        .eq('couple_space_id', spaceId)
        .eq('recipient_profile_id', selfProfileId)
        .isFilter('deleted_at', null);
    if (unreadOnly) query = query.isFilter('read_at', null);
    final rows = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return (rows as List)
        .map((row) => AppNotification.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<int> fetchUnreadCount({
    required String spaceId,
    required String selfProfileId,
  }) async {
    final response = await _client
        .from('notifications')
        .select('id')
        .eq('couple_space_id', spaceId)
        .eq('recipient_profile_id', selfProfileId)
        .isFilter('read_at', null)
        .isFilter('deleted_at', null)
        .count(CountOption.exact);
    return response.count;
  }

  @override
  Future<void> markRead({
    required String notificationId,
    required String selfProfileId,
  }) async {
    final rows = await _client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', notificationId)
        .eq('recipient_profile_id', selfProfileId)
        .select('id');
    if ((rows as List).isEmpty) {
      throw StateError('notification_not_found_or_not_owned');
    }
  }

  @override
  Future<void> markAllRead({
    required String spaceId,
    required String selfProfileId,
  }) async {
    await _client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('couple_space_id', spaceId)
        .eq('recipient_profile_id', selfProfileId)
        .isFilter('read_at', null)
        .isFilter('deleted_at', null);
  }

  @override
  Future<int> generateAnniversaryNotifications() async {
    try {
      final value = await _client.rpc('generate_anniversary_notifications');
      return value is int ? value : 0;
    } catch (error) {
      // Production may not have this migration yet; an empty message center is
      // preferable to breaking the whole screen.
      debugPrint('[Notifications] anniversary generation skipped: $error');
      return 0;
    }
  }

  @override
  Future<NotificationPreferences> fetchPreferences(String profileId) async {
    final row = await _client
        .from('notification_preferences')
        .select()
        .eq('profile_id', profileId)
        .maybeSingle();
    if (row == null) return const NotificationPreferences();
    return NotificationPreferences.fromJson(row);
  }

  @override
  Future<void> savePreferences(
    String profileId,
    NotificationPreferences preferences,
  ) async {
    await _client
        .from('notification_preferences')
        .upsert(preferences.toJson(profileId), onConflict: 'profile_id');
  }

  @override
  Future<void> registerPushToken({
    required String spaceId,
    required String selfProfileId,
    required String token,
    String? deviceLabel,
  }) async {
    await _client.from('user_push_tokens').upsert({
      'profile_id': selfProfileId,
      'couple_space_id': spaceId,
      'token': token,
      'platform': 'android',
      'device_label': deviceLabel,
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'token');
  }

  @override
  Future<void> revokePushToken(String token) async {
    await _client
        .from('user_push_tokens')
        .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
        .eq('token', token);
  }
}
