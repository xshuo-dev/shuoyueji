import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../shared/widgets/page_visual_language.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final strings = AppStrings.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inkColor = isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary;

    return Scaffold(
      key: const ValueKey('appearance-settings-screen'),
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          strings.appearanceSettingsTitle,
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
            DialogFieldLabel(text: strings.preferencesSection),
            PageSurfaceCard(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _groupTitle(strings.languageTitle, inkColor),
                  RadioGroup<AppLanguage>(
                    groupValue: controller.language,
                    onChanged: (value) {
                      if (value != null) {
                        controller.setLanguage(value);
                      }
                    },
                    child: Column(
                      children: [
                        for (final lang in AppLanguage.values)
                          _optionTile(
                            context: context,
                            label: lang.displayName,
                            value: lang,
                            selected: lang == controller.language,
                          ),
                      ],
                    ),
                  ),
                  const PageDivider(),
                  const SizedBox(height: 10),
                  _groupTitle(strings.themeTitle, inkColor),
                  RadioGroup<AppThemePreference>(
                    groupValue: controller.themePreference,
                    onChanged: (value) {
                      if (value != null) {
                        controller.setThemePreference(value);
                      }
                    },
                    child: Column(
                      children: [
                        _optionTile(
                          context: context,
                          label: strings.themeSystemLabel,
                          value: AppThemePreference.system,
                          selected:
                              controller.themePreference ==
                              AppThemePreference.system,
                        ),
                        _optionTile(
                          context: context,
                          label: strings.themeLightLabel,
                          value: AppThemePreference.light,
                          selected:
                              controller.themePreference ==
                              AppThemePreference.light,
                        ),
                        _optionTile(
                          context: context,
                          label: strings.themeDarkLabel,
                          value: AppThemePreference.dark,
                          selected:
                              controller.themePreference ==
                              AppThemePreference.dark,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            DialogFieldLabel(text: strings.timeZoneTitle),
            PageSurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: PageListItem(
                leading: const PageIconDisc(icon: Icons.schedule_outlined),
                title: _timeZoneLabel(),
                titleStyle: _rowTitleStyle,
                subtitle: strings.timeZoneHint,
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

  static Widget _groupTitle(String title, Color inkColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        title,
        style: AppTheme.displaySerif.copyWith(fontSize: 17, color: inkColor),
      ),
    );
  }

  Widget _optionTile<T>({
    required BuildContext context,
    required String label,
    required T value,
    required bool selected,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RadioListTile<T>(
      title: Text(
        label,
        style: AppTheme.displaySerif.copyWith(
          fontSize: 15.5,
          color: selected
              ? (isDark ? AppTheme.warmWhite90 : AppTheme.roseInk)
              : (isDark ? AppTheme.warmWhite60 : AppTheme.textSecondary),
        ),
      ),
      value: value,
      activeColor: isDark ? AppTheme.goldSoft : AppTheme.rose,
      contentPadding: EdgeInsets.zero,
    );
  }

  static String _timeZoneLabel() {
    final offset = DateTime.now().timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    final name = DateTime.now().timeZoneName;
    return '$name (UTC$sign$hours:$minutes)';
  }
}
