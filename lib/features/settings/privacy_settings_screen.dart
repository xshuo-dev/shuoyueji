import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../shared/widgets/page_visual_language.dart';

class PrivacySettingsScreen extends StatelessWidget {
  const PrivacySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      key: const ValueKey('privacy-settings-screen'),
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          strings.privacySettingsTitle,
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
            DialogFieldLabel(text: strings.spaceSection),
            PageSurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: controller.gender == AppController.genderFemale
                  ? SwitchListTile.adaptive(
                      key: const ValueKey('cycle-sharing-switch'),
                      value: controller.cycleSharingEnabled,
                      onChanged: (enabled) async {
                        final success = await controller.setCycleSharingEnabled(
                          enabled,
                        );
                        if (!success && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(strings.cycleCreateFailedError),
                            ),
                          );
                        }
                      },
                      title: Text(
                        strings.cycleSharingTitle,
                        style: AppTheme.displaySerif.copyWith(
                          fontSize: 16,
                          height: 1.35,
                          color: isDark
                              ? AppTheme.warmWhite90
                              : AppTheme.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        strings.cycleSharingSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark
                              ? AppTheme.warmWhite60
                              : AppTheme.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      secondary: const PageIconDisc(
                        icon: Icons.favorite_outline,
                      ),
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: AppTheme.rose,
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        strings.privacySettingsHiddenForMale,
                        style: AppTheme.displaySerif.copyWith(
                          fontSize: 14.5,
                          height: 1.6,
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
