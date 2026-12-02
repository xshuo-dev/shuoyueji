import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_strings.dart';
import '../../data/models/app_notification.dart';

/// A payload received from a tapped Android notification. It is only a hint:
/// the business page still re-checks auth, membership and target existence.
class NotificationOpenIntent {
  const NotificationOpenIntent({
    required this.notificationId,
    required this.targetType,
    this.targetId,
    this.targetCommentId,
    this.targetDate,
  });

  final String notificationId;
  final String targetType;
  final String? targetId;
  final String? targetCommentId;
  final DateTime? targetDate;

  factory NotificationOpenIntent.fromJson(Map<String, dynamic> json) {
    return NotificationOpenIntent(
      notificationId: (json['notification_id'] as String?) ?? '',
      targetType: (json['target_type'] as String?) ?? '',
      targetId: json['target_id'] as String?,
      targetCommentId: json['target_comment_id'] as String?,
      targetDate: json['target_date'] == null
          ? null
          : DateTime.tryParse(json['target_date'] as String),
    );
  }

  static NotificationOpenIntent? fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) return null;
      final intent = NotificationOpenIntent.fromJson(decoded);
      if (intent.notificationId.isEmpty || intent.targetType.isEmpty) {
        return null;
      }
      return intent;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'notification_id': notificationId,
    'target_type': targetType,
    if (targetId != null) 'target_id': targetId,
    if (targetCommentId != null) 'target_comment_id': targetCommentId,
    if (targetDate != null)
      'target_date': targetDate!.toIso8601String().substring(0, 10),
  };
}

class LocalNotificationSettings {
  const LocalNotificationSettings({
    this.systemEnabled = false,
    this.commentsEnabled = true,
    this.repliesEnabled = true,
    this.plansEnabled = true,
    this.anniversariesEnabled = true,
    this.showPreview = false,
  });

  final bool systemEnabled;
  final bool commentsEnabled;
  final bool repliesEnabled;
  final bool plansEnabled;
  final bool anniversariesEnabled;
  final bool showPreview;

  LocalNotificationSettings copyWith({
    bool? systemEnabled,
    bool? commentsEnabled,
    bool? repliesEnabled,
    bool? plansEnabled,
    bool? anniversariesEnabled,
    bool? showPreview,
  }) {
    return LocalNotificationSettings(
      systemEnabled: systemEnabled ?? this.systemEnabled,
      commentsEnabled: commentsEnabled ?? this.commentsEnabled,
      repliesEnabled: repliesEnabled ?? this.repliesEnabled,
      plansEnabled: plansEnabled ?? this.plansEnabled,
      anniversariesEnabled: anniversariesEnabled ?? this.anniversariesEnabled,
      showPreview: showPreview ?? this.showPreview,
    );
  }

  bool allowsType(String type) {
    return switch (type) {
      'comment' => commentsEnabled,
      'reply' => repliesEnabled,
      'plan_created' || 'plan_updated' => plansEnabled,
      'note_created' || 'note_updated' => plansEnabled,
      'anniversary' => anniversariesEnabled,
      _ => true,
    };
  }
}

class LocalNotificationSettingsStore {
  static const _system = 'notifications.system_enabled';
  static const _comments = 'notifications.comments_enabled';
  static const _replies = 'notifications.replies_enabled';
  static const _plans = 'notifications.plans_enabled';
  static const _anniversaries = 'notifications.anniversaries_enabled';
  static const _preview = 'notifications.preview_enabled';
  static const _dirty = 'notifications.sync_dirty';

  const LocalNotificationSettingsStore();

  Future<bool> isDirty() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dirty) ?? false;
  }

  Future<void> setDirty(bool dirty) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dirty, dirty);
  }

  Future<LocalNotificationSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalNotificationSettings(
      systemEnabled: prefs.getBool(_system) ?? false,
      commentsEnabled: prefs.getBool(_comments) ?? true,
      repliesEnabled: prefs.getBool(_replies) ?? true,
      plansEnabled: prefs.getBool(_plans) ?? true,
      anniversariesEnabled: prefs.getBool(_anniversaries) ?? true,
      showPreview: prefs.getBool(_preview) ?? false,
    );
  }

  Future<void> save(LocalNotificationSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_system, settings.systemEnabled);
    await prefs.setBool(_comments, settings.commentsEnabled);
    await prefs.setBool(_replies, settings.repliesEnabled);
    await prefs.setBool(_plans, settings.plansEnabled);
    await prefs.setBool(_anniversaries, settings.anniversariesEnabled);
    await prefs.setBool(_preview, settings.showPreview);
  }
}

/// Thin wrapper over flutter_local_notifications.
///
/// This is deliberately a local-notification implementation, not FCM. It can
/// only alert while the Flutter process receives the Realtime event; Android may
/// suspend or kill the process and then no notification can be shown.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const String channelId = 'shuoyueji_messages';
  static const String channelName = '烁悦纪消息';
  static const String channelDescription = '评论、回复、共同计划与纪念日提醒';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final ValueNotifier<NotificationOpenIntent?> pendingOpen =
      ValueNotifier<NotificationOpenIntent?>(null);
  final Set<String> _shownNotificationIds = {};
  LocalNotificationSettings settings = const LocalNotificationSettings();
  bool _initialized = false;
  bool _initializing = false;

  bool get initialized => _initialized;

  Future<void> initialize() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings();
      await _plugin.initialize(
        settings: const InitializationSettings(android: android, iOS: ios),
        onDidReceiveNotificationResponse: (response) {
          final intent = NotificationOpenIntent.fromPayload(response.payload);
          if (intent != null) pendingOpen.value = intent;
        },
      );
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.high,
          playSound: true,
        ),
      );
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final payload = launchDetails?.notificationResponse?.payload;
        final intent = NotificationOpenIntent.fromPayload(payload);
        if (intent != null) pendingOpen.value = intent;
      }
      settings = await const LocalNotificationSettingsStore().load();
      _initialized = true;
    } catch (error) {
      // Notifications are an enhancement; never block app startup.
      debugPrint('[LocalNotifications] init skipped: $error');
    } finally {
      _initializing = false;
    }
  }

  Future<void> reloadSettings() async {
    try {
      settings = await const LocalNotificationSettingsStore().load();
    } catch (error) {
      debugPrint('[LocalNotifications] settings load failed: $error');
    }
  }

  Future<bool> requestPermission() async {
    if (!_initialized) return false;
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await androidPlugin?.requestNotificationsPermission();
      return granted ?? true;
    } catch (error) {
      debugPrint('[LocalNotifications] permission request failed: $error');
      return false;
    }
  }

  Future<bool> areEnabled() async {
    if (!_initialized) return false;
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await androidPlugin?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> show({
    required AppNotification notification,
    required String actorName,
    required AppStrings strings,
  }) async {
    if (!_initialized || !settings.systemEnabled) return;
    if (!settings.allowsType(notification.type)) return;
    if (!_shownNotificationIds.add(notification.id)) return;
    if (!await areEnabled()) return;

    final title = '烁悦纪 · ${strings.notificationTypeLabel(notification.type)}';
    final action = _actionText(strings, notification, actorName);
    final body = settings.showPreview && notification.body.trim().isNotEmpty
        ? '$action\n${notification.body.trim()}'
        : action;
    final id = _stableId(notification.id);
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.social,
            visibility: NotificationVisibility.private,
            groupKey: 'com.peakvision.between_us.messages',
            styleInformation: BigTextStyleInformation(body),
          ),
        ),
        payload: jsonEncode(
          NotificationOpenIntent(
            notificationId: notification.id,
            targetType: notification.targetType,
            targetId: notification.targetId,
            targetCommentId: notification.targetCommentId,
            targetDate: notification.targetDate,
          ).toJson(),
        ),
      );
    } catch (error) {
      debugPrint('[LocalNotifications] show failed: $error');
    }
  }

  void clearShown() => _shownNotificationIds.clear();

  String _actionText(
    AppStrings strings,
    AppNotification notification,
    String actorName,
  ) {
    return switch (notification.type) {
      'comment' =>
        strings.isChinese
            ? '$actorName 评论了你的${switch (notification.targetType) {
                'note' => '随记',
                'daily_question' => '问答',
                _ => '计划',
              }}'
            : '$actorName commented on your ${switch (notification.targetType) {
                'note' => 'note',
                'daily_question' => 'daily question',
                _ => 'plan',
              }}',
      'reply' =>
        strings.isChinese
            ? '$actorName 回复了你的评论'
            : '$actorName replied to your comment',
      'plan_created' =>
        strings.isChinese
            ? '$actorName 创建了共同计划'
            : '$actorName created a shared plan',
      'plan_updated' =>
        strings.isChinese
            ? '$actorName 更新了共同计划'
            : '$actorName updated a shared plan',
      'note_created' =>
        strings.isChinese ? '$actorName 写了一条随记' : '$actorName wrote a note',
      'note_updated' =>
        strings.isChinese ? '$actorName 更新了随记' : '$actorName updated a note',
      'anniversary' =>
        strings.isChinese ? '纪念日快到了' : 'An anniversary is coming up',
      _ => strings.isChinese ? '$actorName 发来一条消息' : 'A new message',
    };
  }

  /// FNV-1a keeps the Android notification id stable across process restarts.
  int _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
