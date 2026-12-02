import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models/app_notification.dart';
import '../features/anniversaries/anniversaries_screen.dart';
import '../features/home/daily_qa_detail_screen.dart';
import '../features/home/home_screen.dart';
import '../features/notifications/local_notification_service.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/timeline/timeline_screen.dart';
import 'app_controller.dart';
import 'app_strings.dart';
import 'perf_probe.dart';
import '../shared/design/shuo_tokens.dart';
import '../shared/scenes/scene_config.dart';
import '../shared/scenes/scene_kind.dart';
import '../shared/widgets/shuo_navigation_bar.dart';
import '../shared/widgets/shuo_scene_chrome.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  PlansNotesMode _plansNotesMode = PlansNotesMode.overview;
  String? _focusEntryType;
  String? _focusEntryId;
  String? _focusCommentId;

  @override
  void initState() {
    super.initState();
    perfMark('home_shell_mounted');
    WidgetsBinding.instance.addObserver(this);
    LocalNotificationService.instance.pendingOpen.addListener(
      _onPendingNotificationOpen,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LocalNotificationService.instance.pendingOpen.removeListener(
      _onPendingNotificationOpen,
    );
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    // Realtime connections are dropped while backgrounded, so pull once the
    // app is visible again instead of trusting the channel to have caught up.
    // This also reconnects a session that cold-started without a network.
    // Keep the unawaited intent explicit: an unawaited future that throws is
    // otherwise reported as an uncaught async error.
    unawaited(AppScope.read(context).resumeHomeCover());
    unawaited(AppScope.read(context).syncNotificationPreferences());
  }

  void _selectTab(int index) {
    // Timing marker for the profile-mode navigation budget check; `perfMark`
    // only prints when a probe harness is attached.
    perfMark('tab.select.$index');
    setState(() => _selectedIndex = index);
  }

  void _openPlansWithMode(PlansNotesMode mode) {
    setState(() {
      _plansNotesMode = mode;
      _selectedIndex = 2;
    });
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          onOpenTarget: (notification) {
            Navigator.of(context).pop();
            _openNotificationTarget(notification);
          },
        ),
      ),
    );
  }

  void _openNotificationTarget(AppNotification notification) {
    _navigateNotificationTarget(
      targetType: notification.targetType,
      targetId: notification.targetId,
      targetCommentId: notification.targetCommentId,
      targetDate: notification.targetDate,
    );
  }

  void _onPendingNotificationOpen() => _consumePendingNotificationOpen();

  void _consumePendingNotificationOpen() {
    if (!mounted) return;
    final intent = LocalNotificationService.instance.pendingOpen.value;
    if (intent == null) return;
    final controller = AppScope.read(context);
    if (!controller.isAuthenticated ||
        !controller.hasActiveCoupleSpace ||
        controller.currentSpaceId == null) {
      // Keep the intent until the session/space is ready. AppShell rebuilds on
      // controller changes, so the pending tap is not lost on cold start.
      return;
    }
    LocalNotificationService.instance.pendingOpen.value = null;
    unawaited(controller.markNotificationRead(intent.notificationId));
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    }
    _navigateNotificationTarget(
      targetType: intent.targetType,
      targetId: intent.targetId,
      targetCommentId: intent.targetCommentId,
      targetDate: intent.targetDate,
    );
  }

  void _navigateNotificationTarget({
    required String targetType,
    String? targetId,
    String? targetCommentId,
    DateTime? targetDate,
  }) {
    if (targetType == 'anniversary') {
      setState(() => _selectedIndex = 1);
      return;
    }
    if (targetType == 'daily_question') {
      final controller = AppScope.read(context);
      final spaceId = controller.currentSpaceId;
      final selfId = controller.selfProfileId;
      final selfName = controller.displayName;
      final partnerName = controller.partnerDisplayName;
      if (spaceId == null ||
          selfId == null ||
          selfName == null ||
          partnerName == null ||
          targetDate == null) {
        return;
      }
      setState(() => _selectedIndex = 0);
      unawaited(
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => DailyQaDetailScreen(
              spaceId: spaceId,
              questionDate: targetDate,
              selfProfileId: selfId,
              selfName: selfName,
              partnerName: partnerName,
              highlightCommentId: targetCommentId,
            ),
          ),
        ),
      );
      return;
    }
    final isNote = targetType == 'note';
    setState(() {
      _plansNotesMode = isNote ? PlansNotesMode.note : PlansNotesMode.plan;
      _focusEntryType = targetType;
      _focusEntryId = targetId;
      _focusCommentId = targetCommentId;
      _selectedIndex = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _consumePendingNotificationOpen(),
    );
    final strings = AppStrings.of(context);
    final destinations = <_AppDestination>[
      _AppDestination(
        label: strings.homeTab,
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        scene: SceneKind.roseGarden,
        screen: HomeScreen(
          onOpenCalendar: () => _selectTab(1),
          onOpenPlansNotes: () => _selectTab(2),
          onOpenUs: () => _selectTab(3),
          onCreatePlan: () => _openPlansWithMode(PlansNotesMode.plan),
          onWriteNote: () => _openPlansWithMode(PlansNotesMode.note),
          onOpenNotifications: _openNotifications,
        ),
      ),
      _AppDestination(
        label: strings.calendarTab,
        icon: Icons.calendar_month_outlined,
        selectedIcon: Icons.calendar_month,
        scene: SceneKind.moonLake,
        screen: const CalendarScreen(),
      ),
      _AppDestination(
        label: strings.plansNotesTab,
        icon: Icons.edit_note_outlined,
        selectedIcon: Icons.edit_note,
        scene: SceneKind.autumnMaple,
        screen: PlansNotesScreen(
          mode: _plansNotesMode,
          focusEntryType: _focusEntryType,
          focusEntryId: _focusEntryId,
          focusCommentId: _focusCommentId,
        ),
      ),
      _AppDestination(
        label: strings.usTab,
        icon: Icons.favorite_border,
        selectedIcon: Icons.favorite,
        scene: SceneKind.milkyWay,
        screen: const UsScreen(),
      ),
    ];
    final brightness = Theme.of(context).brightness;
    final current = destinations[_selectedIndex];
    final sceneConfig = SceneConfig.of(current.scene);
    final tone = ShuoSceneChrome.toneFor(sceneConfig, brightness);
    final tokens = ShuoTokens.of(context);
    final navColor = brightness == Brightness.dark
        ? tokens.nightElevated
        : tokens.surface;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final tabStack = IndexedStack(
      index: _selectedIndex,
      children: <Widget>[
        for (var i = 0; i < destinations.length; i++)
          TickerMode(
            enabled: i == _selectedIndex,
            child: _TabTransition(
              active: i == _selectedIndex,
              reduceMotion: reduceMotion,
              child: destinations[i].screen,
            ),
          ),
      ],
    );
    return ShuoSceneChrome(
      tone: tone,
      child: Scaffold(
        backgroundColor: ShuoSceneChrome.topPlate(sceneConfig, brightness),
        body: SafeArea(
          bottom: false,
          child: Stack(
            fit: StackFit.expand,
            children: [
              tabStack,
              if (tone == ShuoSceneTone.night)
                ShuoBottomSceneFade(color: navColor),
            ],
          ),
        ),
        bottomNavigationBar: ShuoNavigationBar(
          destinations: [
            for (final destination in destinations)
              ShuoNavDestination(
                label: destination.label,
                icon: destination.icon,
                selectedIcon: destination.selectedIcon,
              ),
          ],
          selectedIndex: _selectedIndex,
          onSelected: _selectTab,
          reduceMotion: reduceMotion,
        ),
      ),
    );
  }
}

class _TabTransition extends StatelessWidget {
  const _TabTransition({
    required this.active,
    required this.reduceMotion,
    required this.child,
  });

  final bool active;
  final bool reduceMotion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);
    // IndexedStack keeps every tab's business state alive; only paint and
    // semantics transition. There is no route replacement or data reload.
    return AnimatedOpacity(
      opacity: active ? 1 : 0,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: active ? Offset.zero : const Offset(0, 0.012),
        duration: duration,
        curve: Curves.easeOutCubic,
        child: child,
      ),
    );
  }
}

class _AppDestination {
  const _AppDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.scene,
    required this.screen,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final SceneKind scene;
  final Widget screen;
}
