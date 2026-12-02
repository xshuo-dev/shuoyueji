import 'package:between_us/data/models/app_notification.dart';
import 'package:between_us/features/notifications/local_notification_service.dart';
import 'package:between_us/features/notifications/notification_preferences_sync.dart';
import 'package:between_us/features/notifications/notifications_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePreferencesRepository extends NotificationsRepositoryBase {
  NotificationPreferences preferences = const NotificationPreferences();
  bool failSave = false;
  int saves = 0;

  @override
  Future<NotificationPreferences> fetchPreferences(String profileId) async =>
      preferences;

  @override
  Future<void> savePreferences(
    String profileId,
    NotificationPreferences preferences,
  ) async {
    if (failSave) throw StateError('offline');
    saves++;
    this.preferences = preferences;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'cloud type switches win while device-only switches stay local',
    () async {
      final store = const LocalNotificationSettingsStore();
      await store.save(
        const LocalNotificationSettings(
          systemEnabled: true,
          commentsEnabled: true,
          showPreview: true,
        ),
      );
      final repository = _FakePreferencesRepository()
        ..preferences = const NotificationPreferences(
          commentsEnabled: false,
          repliesEnabled: false,
        );
      final sync = NotificationPreferencesSync(
        repository: repository,
        store: store,
      );

      final merged = await sync.pull(profileId: 'self');
      expect(merged.commentsEnabled, isFalse);
      expect(merged.repliesEnabled, isFalse);
      expect(merged.systemEnabled, isTrue);
      expect(merged.showPreview, isTrue);
      expect(await store.isDirty(), isFalse);
    },
  );

  test('offline save is dirty and retried before cloud pull', () async {
    final store = const LocalNotificationSettingsStore();
    final repository = _FakePreferencesRepository()..failSave = true;
    final sync = NotificationPreferencesSync(
      repository: repository,
      store: store,
    );

    final saved = await sync.save(
      profileId: 'self',
      settings: const LocalNotificationSettings(
        systemEnabled: true,
        commentsEnabled: false,
      ),
    );
    expect(saved, isFalse);
    expect(await store.isDirty(), isTrue);

    repository.failSave = false;
    final pulled = await sync.pull(profileId: 'self');
    expect(pulled.commentsEnabled, isFalse);
    expect(await store.isDirty(), isFalse);
    expect(repository.saves, 1);
  });
}
