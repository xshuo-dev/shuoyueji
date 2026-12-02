import 'package:flutter/material.dart';

import '../design/shuo_tokens.dart';

/// One destination in the branded tab bar.
@immutable
class ShuoNavDestination {
  const ShuoNavDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// 烁悦纪 house tab bar.
///
/// The bar keeps a Material [NavigationBar] at its core so semantics, focus
/// traversal and the destination contract stay intact, then wraps it in house
/// theming: the paper seam above the bar, a rose capsule indicator, an 11.5
/// label scale and a height that grows with the system text scale so labels are
/// never crowded at 1.3x and above.
class ShuoNavigationBar extends StatelessWidget {
  const ShuoNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.reduceMotion = false,
  });

  final List<ShuoNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final isDark = t.scheme == Brightness.dark;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final height = 68 + ((textScale - 1) * 16).clamp(0.0, 16.0);
    // UI 2.4: the dark bar used goldSoft (#3A3026 on #1E191B, 1.35:1) and the
    // selected destination became invisible. roseInk is 11.1:1 on the dark bar
    // and 8.5:1 on the light one, so one token serves both schemes.
    final activeInk = t.roseInk;
    final idleInk = isDark ? t.onDarkSoft : t.inkMute;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? t.nightElevated : t.surface,
        border: Border(
          top: BorderSide(
            color: isDark ? t.nightHairline : t.blush.withValues(alpha: 0.62),
            width: t.borderHairline + 0.2,
          ),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: t.roseInk.withValues(alpha: 0.045),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
      ),
      child: SafeArea(
        top: false,
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            height: height,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            indicatorColor: isDark
                ? t.blush.withValues(alpha: 0.42)
                : t.roseMist.withValues(alpha: 0.96),
            indicatorShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(t.radiusMd),
            ),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final active = states.contains(WidgetState.selected);
              return t.typography.caption.copyWith(
                fontSize: 11.5,
                height: 1.2,
                letterSpacing: 0.4,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? activeInk : idleInk,
              );
            }),
            iconTheme: WidgetStateProperty.resolveWith((states) {
              final active = states.contains(WidgetState.selected);
              return IconThemeData(
                size: active ? t.iconLg : t.iconMd + 1,
                color: active ? activeInk : idleInk,
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: onSelected,
            animationDuration: reduceMotion
                ? Duration.zero
                : Duration(milliseconds: t.durationPage.inMilliseconds + 60),
            destinations: [
              for (final destination in destinations)
                NavigationDestination(
                  icon: Icon(destination.icon),
                  selectedIcon: Icon(destination.selectedIcon),
                  label: destination.label,
                  tooltip: destination.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
