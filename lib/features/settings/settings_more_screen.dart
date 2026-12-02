import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/write_outbox.dart';
import '../../shared/widgets/page_visual_language.dart';
import 'account_security_routes.dart';
import 'appearance_settings_screen.dart';
import 'notification_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'profile_screen.dart';
import 'data_export_screen.dart';
import 'backup_restore_screen.dart';
import 'secure_export_screen.dart';
import 'sync_health_screen.dart';

class SettingsMoreScreen extends StatelessWidget {
  const SettingsMoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (!controller.isAuthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
    }

    return Scaffold(
      key: const ValueKey('settings-more-screen'),
      backgroundColor: isDark ? AppTheme.midnight : AppTheme.cream,
      appBar: AppBar(
        title: Text(
          strings.settingsMoreTitle,
          style: TextStyle(color: isDark ? AppTheme.warmWhite90 : null),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: PageAtmosphere(
        padding: PageAtmosphere.subPage(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 20),
              child: Text(
                strings.settingsMoreSubtitle,
                style: AppTheme.displaySerif.copyWith(
                  fontSize: 14.5,
                  height: 1.55,
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                ),
              ),
            ),
            DialogFieldLabel(text: strings.preferencesSection),
            PageSurfaceCard(
              key: const ValueKey('us-preferences-section'),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Column(
                children: [
                  PageListItem(
                    key: const ValueKey('profile-entry-section'),
                    leading: const PageIconDisc(icon: Icons.person_outline),
                    title: strings.viewProfileTitle,
                    titleStyle: _rowTitleStyle,
                    subtitle:
                        controller.displayName ??
                        (strings.isChinese ? '未设置' : 'Not set'),
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ProfileScreen(
                            controller: controller,
                            spaceStatusRouteBuilder:
                                buildAccountSecuritySpaceStatusRoute,
                          ),
                        ),
                      );
                    },
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('appearance-entry'),
                    leading: const PageIconDisc(icon: Icons.palette_outlined),
                    title: strings.appearanceSettingsTitle,
                    titleStyle: _rowTitleStyle,
                    subtitle: _appearanceSummary(controller, strings),
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AppearanceSettingsScreen(),
                        ),
                      );
                    },
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('notification-entry'),
                    leading: const PageIconDisc(
                      icon: Icons.notifications_outlined,
                    ),
                    title: strings.notificationSettingsTitle,
                    titleStyle: _rowTitleStyle,
                    subtitle: controller.notificationPreviewEnabled
                        ? strings.notificationPreviewEnabledLabel
                        : strings.notificationPreviewDisabledLabel,
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const NotificationSettingsScreen(),
                        ),
                      );
                    },
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('petal-animation-entry'),
                    leading: const PageIconDisc(icon: Icons.spa_outlined),
                    title: strings.petalAnimationTitle,
                    titleStyle: _rowTitleStyle,
                    subtitle: controller.petalAnimationEnabled
                        ? strings.petalAnimationEnabledLabel
                        : strings.petalAnimationDisabledLabel,
                    onTap: () => controller.setPetalAnimationEnabled(
                      !controller.petalAnimationEnabled,
                    ),
                    trailing: Switch(
                      key: const ValueKey('petal-animation-switch'),
                      value: controller.petalAnimationEnabled,
                      onChanged: controller.setPetalAnimationEnabled,
                    ),
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('privacy-sharing-entry'),
                    leading: const PageIconDisc(icon: Icons.shield_outlined),
                    title: strings.privacySettingsTitle,
                    titleStyle: _rowTitleStyle,
                    subtitle: controller.cycleSharingEnabled
                        ? strings.cycleSharingEnabledLabel
                        : strings.cycleSharingDisabledLabel,
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PrivacySettingsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            DialogFieldLabel(
              text: strings.isChinese ? '数据与隐私' : 'Data & privacy',
            ),
            PageSurfaceCard(
              key: const ValueKey('us-data-privacy-section'),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(
                children: [
                  PageListItem(
                    key: const ValueKey('secure-export-entry'),
                    leading: const PageIconDisc(
                      icon: Icons.lock_outline_rounded,
                    ),
                    title: strings.isChinese ? '加密导出' : 'Encrypted export',
                    titleStyle: _rowTitleStyle,
                    subtitle: strings.isChinese
                        ? '密码保护、可校验的私密备份'
                        : 'Password-protected, verifiable backup',
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SecureExportScreen(),
                        ),
                      );
                    },
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('backup-restore-entry'),
                    leading: const PageIconDisc(
                      icon: Icons.settings_backup_restore_rounded,
                    ),
                    title: strings.isChinese ? '恢复备份' : 'Restore backup',
                    titleStyle: _rowTitleStyle,
                    subtitle: strings.isChinese
                        ? '从加密备份恢复到当前情侣空间'
                        : 'Restore an encrypted backup into this space',
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const BackupRestoreScreen(),
                        ),
                      );
                    },
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('data-export-entry'),
                    leading: const PageIconDisc(
                      icon: Icons.inventory_2_outlined,
                    ),
                    title: strings.isChinese
                        ? '高级：明文导出（不安全）'
                        : 'Advanced: plaintext export (unsafe)',
                    titleStyle: _rowTitleStyle,
                    subtitle: strings.isChinese
                        ? '未加密的普通文件，仅限自担风险的本地备份'
                        : 'Unencrypted files: local backup at your own risk',
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DataExportScreen(),
                        ),
                      );
                    },
                  ),
                  const PageDivider(indent: 46),
                  PageListItem(
                    key: const ValueKey('sync-health-entry'),
                    leading: const PageIconDisc(icon: Icons.sync_rounded),
                    title: strings.isChinese ? '同步健康' : 'Sync health',
                    titleStyle: _rowTitleStyle,
                    subtitle: strings.isChinese
                        ? '待同步记录、失败重试与手动重试'
                        : 'Queued records, failed retries, manual retry',
                    trailing: _chevron(isDark, theme),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SyncHealthScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            DialogFieldLabel(text: strings.sessionSection),
            PageSurfaceCard(
              key: const ValueKey('us-signout-section'),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: PageListItem(
                key: const ValueKey('sign-out-tile'),
                leading: PageIconDisc(
                  icon: Icons.logout_rounded,
                  foreground: theme.colorScheme.error,
                ),
                title: strings.signOutTitle,
                titleColor: theme.colorScheme.error,
                titleStyle: _rowTitleStyle,
                trailing: controller.signOutInProgress
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _chevron(isDark, theme),
                enabled: !controller.signOutInProgress,
                onTap: () => _confirmSignOut(context, controller, strings),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static final TextStyle _rowTitleStyle = AppTheme.displaySerif.copyWith(
    fontSize: 16,
    height: 1.35,
  );

  static Widget _chevron(bool isDark, ThemeData theme) {
    return Icon(
      Icons.chevron_right,
      size: 20,
      color: isDark ? AppTheme.warmWhite25 : theme.colorScheme.onSurfaceVariant,
    );
  }

  static String _appearanceSummary(
    AppController controller,
    AppStrings strings,
  ) {
    final lang = controller.language.displayName;
    final theme = switch (controller.themePreference) {
      AppThemePreference.system => strings.themeSystemLabel,
      AppThemePreference.light => strings.themeLightLabel,
      AppThemePreference.dark => strings.themeDarkLabel,
    };
    return '$lang · $theme';
  }

  /// Counts unsent writes for the signed-in account. Never throws: an
  /// unreadable queue reads as "nothing known", and the prompt keeps its plain
  /// wording. The dialog itself never waits on this — see [_confirmSignOut].
  Future<int> _pendingUnsentCount(AppController controller) async {
    final userId = controller.selfProfileId;
    if (userId == null) return 0;
    try {
      return await WriteOutbox.shared.pendingCountForUser(userId);
    } catch (error) {
      debugPrint('[settings] pending outbox count unavailable: $error');
      return 0;
    }
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    AppController controller,
    AppStrings strings,
  ) async {
    if (controller.signOutInProgress) return;

    // The dialog opens immediately; the "how much is waiting" line fills in as
    // soon as the local queue answers. A slow or unavailable store must never
    // delay or block a sign-out prompt.
    final pendingFuture = _pendingUnsentCount(controller);

    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          strings.isChinese ? '确认退出登录？' : 'Sign out of this account?',
        ),
        content: FutureBuilder<int>(
          future: pendingFuture,
          initialData: 0,
          builder: (context, snapshot) {
            final pending = snapshot.data ?? 0;
            return Text(
              pending > 0
                  ? (strings.isChinese
                        ? '退出后会清理当前账号的本地登录状态、昵称和偏好，并回到登录页。\n\n'
                              '这台设备上还有 $pending 条尚未同步的内容，会保留在本机；'
                              '下次用同一账号登录后会继续同步。'
                        : 'This will clear the current account session, nickname, '
                              'and local preferences, then return to the login '
                              'screen.\n\n$pending unsynced item(s) will stay on '
                              'this device and sync after you sign back in with the '
                              'same account.')
                  : (strings.isChinese
                        ? '退出后会清理当前账号的本地登录状态、昵称和偏好，并回到登录页。'
                        : 'This will clear the current account session, nickname, '
                              'and local preferences, then return to the login '
                              'screen.'),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.isChinese ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: const ValueKey('sign-out-confirm-button'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.isChinese ? '退出登录' : 'Sign out'),
          ),
        ],
      ),
    );

    if (shouldSignOut == true && context.mounted) {
      final success = await controller.signOut();
      if (!success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.isChinese
                  ? '退出登录失败，请稍后重试。'
                  : 'Failed to sign out. Please try again later.',
            ),
          ),
        );
      }
    }
  }
}
