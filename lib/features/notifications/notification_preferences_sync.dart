import 'package:flutter/foundation.dart';

import '../../data/models/app_notification.dart';
import 'local_notification_service.dart';
import 'notifications_repository.dart';

/// Keeps the notification type switches in Supabase as the login-user source
/// of truth, with SharedPreferences as an offline cache.
///
/// `systemEnabled` and `showPreview` remain device-local: notification
/// permission and lockscreen privacy are device concerns, not account state.
class NotificationPreferencesSync {
  NotificationPreferencesSync({
    NotificationsRepository? repository,
    this.store = const LocalNotificationSettingsStore(),
  }) : repository = repository ?? SupabaseNotificationsRepository();

  final NotificationsRepository repository;
  final LocalNotificationSettingsStore store;

  Future<LocalNotificationSettings> pull({required String profileId}) async {
    final local = await store.load();
    var dirty = await store.isDirty();
    if (dirty) {
      final pushed = await _push(profileId, local);
      if (!pushed) {
        LocalNotificationService.instance.settings = local;
        return local;
      }
      dirty = false;
    }
    if (!dirty) {
      try {
        final cloud = await repository.fetchPreferences(profileId);
        final merged = local.copyWith(
          commentsEnabled: cloud.commentsEnabled,
          repliesEnabled: cloud.repliesEnabled,
          plansEnabled: cloud.plansEnabled,
          anniversariesEnabled: cloud.anniversariesEnabled,
        );
        await store.save(merged);
        await store.setDirty(false);
        LocalNotificationService.instance.settings = merged;
        return merged;
      } catch (error) {
        // Migration not deployed / offline: keep device cache and retry later.
        debugPrint('[NotificationPreferences] cloud pull skipped: $error');
      }
    }
    LocalNotificationService.instance.settings = local;
    return local;
  }

  Future<bool> save({
    required String profileId,
    required LocalNotificationSettings settings,
  }) async {
    await store.save(settings);
    LocalNotificationService.instance.settings = settings;
    final pushed = await _push(profileId, settings);
    await store.setDirty(!pushed);
    return pushed;
  }

  Future<bool> _push(
    String profileId,
    LocalNotificationSettings settings,
  ) async {
    try {
      await repository.savePreferences(
        profileId,
        NotificationPreferences(
          pushEnabled: settings.systemEnabled,
          commentsEnabled: settings.commentsEnabled,
          repliesEnabled: settings.repliesEnabled,
          plansEnabled: settings.plansEnabled,
          anniversariesEnabled: settings.anniversariesEnabled,
        ),
      );
      return true;
    } catch (error) {
      debugPrint('[NotificationPreferences] cloud save skipped: $error');
      return false;
    }
  }
}
