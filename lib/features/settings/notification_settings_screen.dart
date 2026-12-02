import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../shared/widgets/page_visual_language.dart';
import '../notifications/local_notification_service.dart';
import '../notifications/notification_preferences_sync.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  final LocalNotificationSettingsStore _store =
      const LocalNotificationSettingsStore();
  final NotificationPreferencesSync _sync = NotificationPreferencesSync();
  LocalNotificationSettings _settings = const LocalNotificationSettings();
  bool _loading = true;
  bool _saving = false;
  bool _permissionGranted = false;
  bool _permissionDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final controller = AppScope.read(context);
    var settings = await _store.load();
    final profileId = controller.selfProfileId;
    if (profileId != null) {
      settings = await _sync.pull(profileId: profileId);
    }
    final enabled = await LocalNotificationService.instance.areEnabled();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _permissionGranted = enabled;
      _loading = false;
    });
  }

  Future<void> _apply(LocalNotificationSettings next) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (next.systemEnabled && !_settings.systemEnabled) {
        final granted = await LocalNotificationService.instance
            .requestPermission();
        if (!granted) {
          if (mounted) {
            setState(() {
              _permissionGranted = false;
              _permissionDenied = true;
              _saving = false;
            });
            final strings = AppStrings.of(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(strings.notificationPermissionDenied)),
            );
          }
          return;
        }
        _permissionGranted = true;
        _permissionDenied = false;
      }
      await _store.save(next);
      LocalNotificationService.instance.settings = next;
      if (!mounted) return;
      final controller = AppScope.read(context);
      if (next.showPreview != controller.notificationPreviewEnabled) {
        controller.setNotificationPreviewEnabled(next.showPreview);
      }
      final profileId = controller.selfProfileId;
      final cloudSaved = profileId == null
          ? false
          : await _sync.save(profileId: profileId, settings: next);
      if (!mounted) return;
      if (!cloudSaved) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.notificationSavedLocally)),
        );
      }
      setState(() {
        _settings = next;
        _permissionGranted = _permissionGranted || next.systemEnabled;
      });
    } catch (error) {
      debugPrint('[NotificationSettings] save failed: $error');
      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.notificationPermissionDenied)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rows = [
      (
        icon: Icons.notifications_active_outlined,
        title: strings.commentNotificationTitle,
        value: _settings.commentsEnabled,
        onChanged: (value) =>
            _apply(_settings.copyWith(commentsEnabled: value)),
        key: const ValueKey('notification-comments-switch'),
      ),
      (
        icon: Icons.reply_outlined,
        title: strings.replyNotificationTitle,
        value: _settings.repliesEnabled,
        onChanged: (value) => _apply(_settings.copyWith(repliesEnabled: value)),
        key: const ValueKey('notification-replies-switch'),
      ),
      (
        icon: Icons.edit_note_outlined,
        title: strings.planNotificationTitle,
        value: _settings.plansEnabled,
        onChanged: (value) => _apply(_settings.copyWith(plansEnabled: value)),
        key: const ValueKey('notification-plans-switch'),
      ),
      (
        icon: Icons.favorite_border_rounded,
        title: strings.anniversaryNotificationTitle,
        value: _settings.anniversariesEnabled,
        onChanged: (value) =>
            _apply(_settings.copyWith(anniversariesEnabled: value)),
        key: const ValueKey('notification-anniversaries-switch'),
      ),
    ];

    return Scaffold(
      key: const ValueKey('notification-settings-screen'),
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          strings.notificationSettingsTitle,
          style: TextStyle(color: isDark ? AppTheme.warmWhite90 : null),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: PageAtmosphere(
        padding: PageAtmosphere.subPage(context),
        child: _loading
            ? const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DialogFieldLabel(text: strings.systemNotificationTitle),
                  PageSurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        SwitchListTile.adaptive(
                          key: const ValueKey('system-notification-switch'),
                          value: _settings.systemEnabled,
                          onChanged: _saving
                              ? null
                              : (value) => _apply(
                                  _settings.copyWith(systemEnabled: value),
                                ),
                          title: Text(
                            strings.systemNotificationTitle,
                            style: AppTheme.displaySerif.copyWith(
                              fontSize: 16,
                              color: isDark
                                  ? AppTheme.warmWhite90
                                  : AppTheme.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            strings.systemNotificationSubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.textSecondary,
                              height: 1.45,
                            ),
                          ),
                          secondary: const PageIconDisc(
                            icon: Icons.notifications_none_rounded,
                          ),
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: AppTheme.rose,
                        ),
                        if (_permissionDenied ||
                            (_settings.systemEnabled && !_permissionGranted))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.blushMist.withValues(
                                  alpha: isDark ? 0.12 : 0.55,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${strings.notificationPermissionDenied}\n${strings.notificationPermissionHint}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                  height: 1.55,
                                  color: isDark
                                      ? AppTheme.warmWhite60
                                      : AppTheme.brown,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  DialogFieldLabel(text: strings.notificationSettingsTitle),
                  PageSurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < rows.length; i++) ...[
                          if (i > 0) const PageDivider(indent: 46),
                          SwitchListTile.adaptive(
                            key: rows[i].key,
                            value: rows[i].value,
                            onChanged: _saving ? null : rows[i].onChanged,
                            title: Text(
                              rows[i].title,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13.5,
                                color: isDark
                                    ? AppTheme.warmWhite90
                                    : AppTheme.textPrimary,
                              ),
                            ),
                            secondary: PageIconDisc(icon: rows[i].icon),
                            contentPadding: EdgeInsets.zero,
                            activeThumbColor: AppTheme.rose,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  DialogFieldLabel(text: strings.notificationPreviewTitle),
                  PageSurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    child: SwitchListTile.adaptive(
                      key: const ValueKey('notification-preview-switch'),
                      value: _settings.showPreview,
                      onChanged: _saving
                          ? null
                          : (value) =>
                                _apply(_settings.copyWith(showPreview: value)),
                      title: Text(
                        strings.notificationPreviewTitle,
                        style: AppTheme.displaySerif.copyWith(
                          fontSize: 16,
                          color: isDark
                              ? AppTheme.warmWhite90
                              : AppTheme.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        strings.notificationPreviewSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark
                              ? AppTheme.warmWhite60
                              : AppTheme.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      secondary: const PageIconDisc(
                        icon: Icons.visibility_outlined,
                      ),
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: AppTheme.rose,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    strings.notificationInAppUnaffected,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      height: 1.55,
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
      ),
    );
  }
}
