import 'package:between_us/data/models/app_notification.dart';
import 'package:between_us/features/notifications/local_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('notification parses action, target and read state', () {
    final notification = AppNotification.fromJson({
      'id': 'n1',
      'couple_space_id': 'space-a',
      'recipient_profile_id': 'self',
      'actor_profile_id': 'partner',
      'type': 'reply',
      'target_type': 'note',
      'target_id': 'note-1',
      'target_comment_id': 'comment-1',
      'title': '新的回复',
      'body': '好呀',
      'created_at': '2026-10-26T09:00:00.000Z',
      'read_at': null,
    });

    expect(notification.type, 'reply');
    expect(notification.targetType, 'note');
    expect(notification.targetCommentId, 'comment-1');
    expect(notification.isUnread, isTrue);
    expect(notification.isNote, isTrue);
    expect(
      notification.copyWith(readAt: DateTime.utc(2026, 10, 26)).isUnread,
      isFalse,
    );
  });

  test('daily question notification keeps its date for deep links', () {
    final notification = AppNotification.fromJson({
      'id': 'n2',
      'couple_space_id': 'space-a',
      'recipient_profile_id': 'self',
      'actor_profile_id': 'partner',
      'type': 'comment',
      'target_type': 'daily_question',
      'target_id': 'question-1',
      'target_comment_id': 'comment-2',
      'target_date': '2026-10-27',
      'title': '新的悄悄话',
      'body': '',
      'created_at': '2026-10-27T09:00:00.000Z',
      'read_at': null,
    });

    expect(notification.isDailyQuestion, isTrue);
    expect(notification.targetDate, DateTime(2026, 10, 27));
    final intent = NotificationOpenIntent.fromPayload(
      '{"notification_id":"n2","target_type":"daily_question",'
      '"target_id":"question-1","target_comment_id":"comment-2",'
      '"target_date":"2026-10-27"}',
    );
    expect(intent?.targetDate, DateTime(2026, 10, 27));
    expect(intent?.toJson()['target_date'], '2026-10-27');
  });

  test('notification preferences default to enabled and round-trip', () {
    const defaults = NotificationPreferences();
    expect(defaults.pushEnabled, isTrue);
    expect(defaults.commentsEnabled, isTrue);

    final parsed = NotificationPreferences.fromJson({
      'push_enabled': false,
      'comments_enabled': true,
      'replies_enabled': false,
      'plans_enabled': true,
      'anniversaries_enabled': true,
    });
    expect(parsed.pushEnabled, isFalse);
    expect(parsed.repliesEnabled, isFalse);
    expect(parsed.toJson('self')['profile_id'], 'self');
  });

  test('notification tap payload is validated before routing', () {
    const intent = NotificationOpenIntent(
      notificationId: 'n1',
      targetType: 'plan',
      targetId: 'plan-1',
      targetCommentId: 'comment-1',
    );
    final parsed = NotificationOpenIntent.fromPayload(
      '{"notification_id":"n1","target_type":"plan","target_id":"plan-1","target_comment_id":"comment-1"}',
    );
    expect(parsed?.notificationId, intent.notificationId);
    expect(parsed?.targetType, 'plan');
    expect(parsed?.targetCommentId, 'comment-1');
    expect(NotificationOpenIntent.fromPayload('not-json'), isNull);
    expect(NotificationOpenIntent.fromPayload('{"target_id":"x"}'), isNull);
  });

  test('local notification settings gate event types', () {
    const settings = LocalNotificationSettings(
      systemEnabled: true,
      commentsEnabled: false,
      repliesEnabled: true,
      plansEnabled: false,
      anniversariesEnabled: true,
    );
    expect(settings.allowsType('comment'), isFalse);
    expect(settings.allowsType('reply'), isTrue);
    expect(settings.allowsType('plan_created'), isFalse);
    expect(settings.allowsType('anniversary'), isTrue);
    expect(settings.copyWith(systemEnabled: false).systemEnabled, isFalse);
  });
}
