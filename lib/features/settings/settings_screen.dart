import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../shared/design/shuo_button.dart';
import '../../shared/design/shuo_pressable.dart';
import '../../shared/design/shuo_tokens.dart';
import '../../shared/utils/display_name.dart';
import '../../shared/widgets/page_visual_language.dart';
import '../../shared/widgets/journal_page_heading.dart';
import '../../shared/scenes/scene_art_assets.dart';
import '../../shared/scenes/scene_kind.dart';
import '../memories/bucket_list_screen.dart';
import '../memories/memory_timeline_screen.dart';
import '../home/daily_qa_history_screen.dart';
import '../timeline/timeline_screen.dart';
import '../longterm/annual_report_screen.dart';
import '../longterm/festival_screen.dart';
import '../longterm/memory_export_screen.dart';
import '../memories/time_letters_screen.dart';
import 'account_security_routes.dart';
import 'profile_screen.dart';
import 'settings_more_screen.dart';

class UsScreen extends StatefulWidget {
  const UsScreen({super.key});

  @override
  State<UsScreen> createState() => _UsScreenState();
}

class _UsScreenState extends State<UsScreen> with WidgetsBindingObserver {
  String? _spaceName;
  String? _coupleSpaceId;
  int _memberCount = 0;
  bool _loadingSpaceData = false;
  DateTime? _lastLoadTime;
  AppController? _controller;

  bool _acceptingInvite = false;
  int _previousMemberCount = 0;
  DateTime? _startDate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSpaceData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Listen for controller changes (e.g. after space exit approval). Keep a
    // single subscription: dependencies may change more than once.
    final controller = AppScope.of(context);
    if (identical(controller, _controller)) return;
    _controller?.removeListener(_onControllerChanged);
    _controller = controller;
    controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (!mounted) return;
    // Reload space data when controller state changes.
    _loadSpaceData(force: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_onControllerChanged);
    _controller = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadSpaceData(force: true);
    }
  }

  Future<void> _loadSpaceData({bool force = false}) async {
    if (!mounted) return;
    if (!force &&
        _lastLoadTime != null &&
        DateTime.now().difference(_lastLoadTime!).inMinutes < 5) {
      return;
    }
    if (_loadingSpaceData) return;
    _loadingSpaceData = true;
    final appController = AppScope.read(context);
    if (!appController.supabaseReady) {
      debugPrint(
        '[Space] skip load: supabase not ready (${appController.supabaseFailureReason ?? 'unknown'})',
      );
      if (mounted) {
        setState(() {});
      }
      _loadingSpaceData = false;
      return;
    }

    try {
      _coupleSpaceId = appController.currentSpaceId;
      if (_coupleSpaceId == null) {
        if (mounted) {
          setState(() {});
        }
        return;
      }

      final spaceResponse = await Supabase.instance.client
          .from('couple_spaces')
          .select('id, space_name')
          .eq('id', _coupleSpaceId!)
          .maybeSingle();

      debugPrint('[Space] loaded: $spaceResponse');

      if (spaceResponse != null) {
        _coupleSpaceId = spaceResponse['id'] as String;
        _spaceName = spaceResponse['space_name'] as String?;

        final membersResponse = await Supabase.instance.client
            .from('couple_memberships')
            .select('id')
            .eq('couple_space_id', _coupleSpaceId!)
            .eq('status', 'active');

        _memberCount = (membersResponse as List).length;
        debugPrint('[Space] id=$_coupleSpaceId members=$_memberCount');

        _startDate = await _loadRelationshipStart(_coupleSpaceId!);
      }
      _lastLoadTime = DateTime.now();
    } catch (e) {
      debugPrint('[Space] load failed: $e');
    } finally {
      _loadingSpaceData = false;
    }

    // 当成员数从 1 变为 2 时，同步刷新 AppController 的空间状态。
    // 确保 A 侧在 B 接受邀请后能及时进入双人态。
    if (_memberCount >= 2 && _previousMemberCount < 2 && mounted) {
      await appController.refreshAfterInviteAccepted();
    }
    _previousMemberCount = _memberCount;

    if (mounted) {
      setState(() {});
    }
  }

  /// The 恋爱纪念日 anchor already used by the home page. Absent or unreadable
  /// means the day count stays hidden rather than being guessed.
  Future<DateTime?> _loadRelationshipStart(String spaceId) async {
    try {
      final response = await Supabase.instance.client
          .from('anniversaries')
          .select('date')
          .eq('couple_space_id', spaceId)
          .eq('type', 'relationship_start');
      final dates = (response as List)
          .map((row) => DateTime.tryParse((row as Map)['date'] as String))
          .whereType<DateTime>()
          .toList();
      if (dates.isEmpty) return null;
      dates.sort();
      return DateTime(dates.first.year, dates.first.month, dates.first.day);
    } catch (e) {
      debugPrint('[Space] relationship start load failed: $e');
      return null;
    }
  }

  Future<void> _acceptInvite(String code) async {
    final trimmedCode = code.trim();
    if (trimmedCode.isEmpty) {
      if (!mounted) return;
      final strings = AppStrings.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.inviteCodeEmptyError)));
      return;
    }

    setState(() => _acceptingInvite = true);
    final appController = AppScope.read(context);

    try {
      await Supabase.instance.client.rpc(
        'accept_couple_invite',
        params: {'p_plain_code': trimmedCode},
      );

      // 刷新 AppController 的空间和成员状态
      await appController.refreshAfterInviteAccepted();

      await _loadSpaceData(force: true);

      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.inviteJoinSuccessMessage)),
        );
      }
    } catch (e) {
      debugPrint('[Invite] accept failed: $e');
      if (mounted) {
        final strings = AppStrings.of(context);
        final message = _mapInviteError(e, strings);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() => _acceptingInvite = false);
      }
    }
  }

  String _mapInviteError(Object error, AppStrings strings) {
    final message = error.toString().toLowerCase();
    // 后端 RPC 对无效、过期、已使用统一抛同一文案，前端不做假区分。
    // 只对"已在配对空间"这个可明确区分的场景单独提示。
    if (message.contains('already belongs to an active couple_space')) {
      return strings.inviteAlreadyPairedError;
    }
    return strings.inviteCodeInvalidError;
  }

  void _openProfileScreen(AppController controller, AppStrings strings) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          controller: controller,
          spaceStatusRouteBuilder: buildAccountSecuritySpaceStatusRoute,
        ),
      ),
    );
  }

  void _openPartnerScreen(
    AppController controller,
    AppStrings strings, {
    required bool isPaired,
    required String? partnerName,
    String? title,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _PartnerScreen(
          controller: controller,
          isPaired: isPaired,
          partnerName: partnerName,
          initialInviteCode: null,
          initialInviteExpiresAt: null,
          acceptingInvite: _acceptingInvite,
          onShowInviteDialog: _showInviteCodeDialog,
          title: title,
        ),
      ),
    );
  }

  void _openSpaceStatusScreen(
    AppController controller,
    AppStrings strings, {
    required String? partnerName,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SpaceStatusScreen(controller: controller, partnerName: partnerName),
      ),
    );
  }

  void _showInviteCodeDialog() {
    final strings = AppStrings.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(strings.inviteEnterCodeDialogTitle),
          content: TextField(
            controller: textController,
            decoration: InputDecoration(
              hintText: strings.inviteEnterCodeDialogHint,
            ),
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 16,
              letterSpacing: 1.8,
              color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
            ),
            autofocus: true,
            enabled: !_acceptingInvite,
          ),
          actions: [
            ShuoButton(
              variant: ShuoButtonVariant.ghost,
              label: strings.profileCancelLabel,
              onPressed: _acceptingInvite
                  ? null
                  : () => Navigator.pop(dialogContext),
            ),
            ShuoButton(
              variant: ShuoButtonVariant.primary,
              label: strings.inviteJoinButton,
              loading: _acceptingInvite,
              onPressed: _acceptingInvite
                  ? null
                  : () async {
                      final code = textController.text.trim();
                      if (code.isEmpty) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(content: Text(strings.inviteCodeEmptyError)),
                        );
                        return;
                      }
                      Navigator.pop(dialogContext);
                      await _acceptInvite(code);
                    },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final effectiveMemberCount = max(_memberCount, controller.memberCount);
    final selfName = _resolvedSelfName(controller, strings);
    final partnerName = _resolvedPartnerName(controller);
    final isPaired = effectiveMemberCount >= 2 && partnerName != null;
    final isDark = theme.brightness == Brightness.dark;
    final onNight = !isDark;

    final body = PageAtmosphere(
      padding: EdgeInsets.fromLTRB(20, isDark ? 8 : 4, 20, 36),
      scene: SceneKind.milkyWay,
      sceneAnimationEnabled: controller.petalAnimationEnabled,
      sceneTopScrim: onNight,
      sceneTopScrimColor: onNight ? AppTheme.deepNight : null,
      // Milky-way navy reads colder than the rest of the app; a 6% blush veil
      // pulls it toward the plum night the UI 2.4 plan settled on.
      sceneVeilColor: AppTheme.blush.withValues(alpha: 0.06),
      useRasterSceneArt: SceneArtAssets.enabled,
      enableSceneMotion: SceneArtAssets.motionEnabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _UsMasthead(
            strings: strings,
            isDark: isDark,
            onDarkBackground: onNight,
            onSettings: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsMoreScreen(),
                ),
              );
            },
            onProfile: () => _openProfileScreen(controller, strings),
          ),
          const SizedBox(height: 16),
          _buildRelationshipHero(
            context,
            strings,
            controller: controller,
            selfName: selfName,
            partnerName: partnerName,
            isPaired: isPaired,
            isDark: isDark,
            selfGender: controller.gender,
            startDate: _startDate,
          ),
          const SizedBox(height: 18),
          _buildSpaceSection(
            context,
            strings,
            isPaired: isPaired,
            isDark: isDark,
            partnerName: partnerName,
          ),
          const SizedBox(height: 18),
          _buildMemoriesSection(
            context,
            strings,
            isDark: isDark,
            isPaired: isPaired,
          ),
          const SizedBox(height: 18),
          _buildInteractionSection(
            context,
            strings,
            isDark: isDark,
            isPaired: isPaired,
            selfName: selfName,
            partnerName: partnerName,
          ),
        ],
      ),
    );

    return body;
  }

  // ─── Relationship Hero ──────────────────────────────────────────────

  Widget _buildRelationshipHero(
    BuildContext context,
    AppStrings strings, {
    required AppController controller,
    required String selfName,
    required String? partnerName,
    required bool isPaired,
    required bool isDark,
    required String? selfGender,
    DateTime? startDate,
  }) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final spaceName = _normalizeName(_spaceName) ?? strings.spaceNameValue;
    final selfGenderIcon = _genderIcon(selfGender);
    final partnerLabel = partnerName ?? strings.partnerFallbackName;

    return Container(
      key: const ValueKey('us-hero-section'),
      decoration: _usPaper(context, isDark),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ShuoTokens.of(context).radiusXl),
        child: Stack(
          children: [
            Positioned(
              top: -6,
              right: -2,
              child: BotanicalSprig(
                size: 62,
                opacity: isDark ? 0.34 : 0.3,
                flip: true,
              ),
            ),
            Positioned(
              left: 16,
              bottom: 10,
              child: PostmarkStamp(
                size: 50,
                opacity: isDark ? 0.22 : 0.18,
                color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppTheme.blushMist.withValues(
                          alpha: isDark ? 0.20 : 0.48,
                        ),
                        AppTheme.paper.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.72],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    spaceName,
                    key: const ValueKey('us-hero-space-name'),
                    style: AppTheme.labelOverline.copyWith(
                      fontSize: 10.5,
                      letterSpacing: 1.6,
                      color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: Align(
                      alignment: Alignment.center,
                      child: SizedBox(
                        width: 260,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _HeroAvatarPair(
                              selfAvatarLabel: _avatarLabel(
                                selfName,
                                fallback: strings.selfFallbackName,
                              ),
                              partnerAvatarLabel: _avatarLabel(
                                partnerName,
                                fallback: strings.partnerFallbackName,
                              ),
                              isPaired: isPaired,
                              isDark: isDark,
                              onTapSelf: () =>
                                  _openProfileScreen(controller, strings),
                              onTapPartner: () => _openPartnerScreen(
                                controller,
                                strings,
                                isPaired: isPaired,
                                partnerName: partnerName,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: _HeroNameLabel(
                                    name: selfName,
                                    genderIcon: selfGenderIcon,
                                    isDark: isDark,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _HeroNameLabel(
                                    name: isPaired
                                        ? partnerLabel
                                        : strings.inviteInvitePartnerTitle,
                                    genderIcon: null,
                                    isPlaceholder: !isPaired,
                                    isDark: isDark,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              isPaired
                                  ? strings.usUniverseTitle
                                  : strings.homeHeroWaitingForPartner,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                height: 1.5,
                                letterSpacing: 0.2,
                                color: isDark
                                    ? AppTheme.warmWhite60
                                    : AppTheme.brown,
                              ),
                            ),
                            if (isPaired && startDate != null)
                              Container(
                                margin: const EdgeInsets.only(top: 16),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? tokens.nightElevated
                                      : tokens.roseMist,
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusLg,
                                  ),
                                  border: Border.all(
                                    color: isDark
                                        ? tokens.nightHairline
                                        : tokens.hairline,
                                    width: tokens.borderDefault,
                                  ),
                                  boxShadow: tokens.elevation1,
                                ),
                                child: Column(
                                  children: [
                                    const SizedBox(height: 14),
                                    Text(
                                      strings.homeHeroDaysTogetherLabel,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            letterSpacing: 0.6,
                                            color: isDark
                                                ? tokens.onDarkSoft
                                                : AppTheme.roseInk,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          '${DateTime.now().difference(startDate).inDays + 1}',
                                          style: tokens.typography.numericHero
                                              .copyWith(
                                                color: isDark
                                                    ? tokens.goldSoft
                                                    : tokens.roseDeep,
                                              ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          strings.homeHeroDaysUnit,
                                          style: tokens.typography.bodySmall
                                              .copyWith(
                                                color: isDark
                                                    ? tokens.onDarkSoft
                                                    : tokens.roseInk,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${strings.homeSincePrefix}${startDate.year}.${startDate.month.toString().padLeft(2, '0')}.${startDate.day.toString().padLeft(2, '0')}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 10.5,
                                            color: isDark
                                                ? tokens.onDarkSoft
                                                : AppTheme.warmGray600,
                                          ),
                                    ),
                                    if (isPaired)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: _HeroSignalRow(
                                          isDark: isDark,
                                          days:
                                              DateTime.now()
                                                  .difference(startDate)
                                                  .inDays +
                                              1,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Space Section ──────────────────────────────────────────────────

  Widget _buildSpaceSection(
    BuildContext context,
    AppStrings strings, {
    required bool isPaired,
    required bool isDark,
    required String? partnerName,
  }) {
    final controller = AppScope.of(context);

    return _SpaceModule(
      key: const ValueKey('us-space-section'),
      isDark: isDark,
      title: strings.spaceSection,
      entries: [
        _SpaceModuleEntryData(
          icon: Icons.favorite_border,
          label: strings.anniversarySectionTitle,
          onTap: () => _openPartnerScreen(
            controller,
            strings,
            isPaired: isPaired,
            partnerName: partnerName,
            title: strings.anniversarySectionTitle,
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.badge_outlined,
          label: strings.profileEntryTooltip,
          onTap: () => _openProfileScreen(controller, strings),
        ),
        _SpaceModuleEntryData(
          icon: Icons.settings_outlined,
          label: strings.settingsMoreTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsMoreScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.info_outline,
          label: strings.spaceStatusLabel,
          onTap: isPaired
              ? () => _openSpaceStatusScreen(
                  controller,
                  strings,
                  partnerName: _resolvedPartnerName(controller),
                )
              : null,
        ),
      ],
    );
  }

  // ─── Helper methods ─────────────────────────────────────────────────

  Widget _buildMemoriesSection(
    BuildContext context,
    AppStrings strings, {
    required bool isDark,
    required bool isPaired,
  }) {
    return _SpaceModule(
      key: const ValueKey('us-memories-section'),
      isDark: isDark,
      title: strings.memoriesSectionTitle,
      cardKey: 'us-memories-module-card',
      entries: [
        _SpaceModuleEntryData(
          icon: Icons.mark_email_unread_outlined,
          label: strings.timeLettersTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const TimeLettersScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.checklist_rounded,
          label: strings.bucketListTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const BucketListScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.timeline_rounded,
          label: strings.timelineTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const MemoryTimelineScreen(),
            ),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.insights_outlined,
          label: strings.annualReportTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AnnualReportScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.celebration_outlined,
          label: strings.festivalTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const FestivalScreen()),
          ),
        ),
        _SpaceModuleEntryData(
          icon: Icons.ios_share_outlined,
          label: strings.exportTitle,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const MemoryExportScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildInteractionSection(
    BuildContext context,
    AppStrings strings, {
    required bool isDark,
    required bool isPaired,
    required String selfName,
    required String? partnerName,
  }) {
    final controller = AppScope.of(context);
    final spaceId = controller.currentSpaceId;
    final selfProfileId = controller.selfProfileId;

    return _SpaceModule(
      key: const ValueKey('us-interaction-section'),
      isDark: isDark,
      title: strings.interactionSectionTitle,
      cardKey: 'us-interaction-module-card',
      entries: [
        _SpaceModuleEntryData(
          icon: Icons.auto_awesome_outlined,
          label: strings.dailyQuestionTitle,
          onTap: isPaired && spaceId != null && selfProfileId != null
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DailyQaHistoryScreen(
                      spaceId: spaceId,
                      selfProfileId: selfProfileId,
                      selfName: selfName,
                      partnerName: partnerName ?? strings.partnerFallbackName,
                    ),
                  ),
                )
              : null,
        ),
        _SpaceModuleEntryData(
          icon: Icons.edit_calendar_outlined,
          label: strings.plansNotesTab,
          onTap: isPaired
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const PlansNotesScreen(mode: PlansNotesMode.plan),
                  ),
                )
              : null,
        ),
      ],
    );
  }
  String _resolvedSelfName(AppController controller, AppStrings strings) {
    final normalized = _normalizeName(controller.displayName);
    return normalized ?? strings.selfFallbackName;
  }

  String? _resolvedPartnerName(AppController controller) {
    return _normalizeName(controller.partnerDisplayName);
  }

  String? _normalizeName(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }
    return normalized;
  }

  String _avatarLabel(String? name, {required String fallback}) {
    return displayInitial(name, fallback: fallback);
  }

  IconData? _genderIcon(String? gender) {
    return switch (gender) {
      AppController.genderMale => Icons.male,
      AppController.genderFemale => Icons.female,
      _ => null,
    };
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Partner Screen (secondary page)
// ═══════════════════════════════════════════════════════════════════════

class _PartnerScreen extends StatefulWidget {
  const _PartnerScreen({
    required this.controller,
    required this.isPaired,
    required this.partnerName,
    required this.initialInviteCode,
    required this.initialInviteExpiresAt,
    required this.acceptingInvite,
    required this.onShowInviteDialog,
    this.title,
  });

  final AppController controller;
  final bool isPaired;
  final String? partnerName;
  final String? initialInviteCode;
  final DateTime? initialInviteExpiresAt;
  final bool acceptingInvite;
  final VoidCallback onShowInviteDialog;
  final String? title;

  @override
  State<_PartnerScreen> createState() => _PartnerScreenState();
}

class _AnniversaryItem {
  const _AnniversaryItem({
    required this.id,
    required this.type,
    required this.title,
    required this.date,
    required this.isCustom,
  });

  final String id;
  final String type;
  final String title;
  final DateTime date;
  final bool isCustom;
}

class _PartnerScreenState extends State<_PartnerScreen> {
  String? _inviteCode;
  DateTime? _inviteExpiresAt;
  bool _generatingInvite = false;
  bool _loadingInvite = false;
  String? _inviteLoadedSpaceId;
  List<_AnniversaryItem> _anniversaries = [];
  bool _loadingAnniversaries = false;

  @override
  void initState() {
    super.initState();
    _inviteCode = widget.initialInviteCode;
    _inviteExpiresAt = widget.initialInviteExpiresAt;
    widget.controller.addListener(_onControllerChanged);
    _loadActiveInvite();
    _loadAnniversaries();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    _loadActiveInvite();
    _loadAnniversaries();
  }

  Future<void> _loadActiveInvite({bool force = false}) async {
    if (_loadingInvite || widget.isPaired || !widget.controller.supabaseReady) {
      return;
    }

    var coupleSpaceId = widget.controller.currentSpaceId;
    if (coupleSpaceId == null) {
      await widget.controller.refreshAllData();
      coupleSpaceId = widget.controller.currentSpaceId;
    }
    if (coupleSpaceId == null) {
      return;
    }

    if (!force && _inviteLoadedSpaceId == coupleSpaceId) {
      return;
    }

    _loadingInvite = true;
    try {
      final response = await Supabase.instance.client.rpc(
        'get_active_couple_invite',
        params: {'p_couple_space_id': coupleSpaceId},
      );

      final data = switch (response) {
        final List<dynamic> rows when rows.isNotEmpty =>
          rows.first as Map<String, dynamic>,
        final Map<String, dynamic> row => row,
        _ => null,
      };

      if (!mounted) return;

      setState(() {
        _inviteLoadedSpaceId = coupleSpaceId;
        _inviteCode = data?['plain_code'] as String?;
        final expiresAtValue = data?['expires_at'] as String?;
        _inviteExpiresAt = expiresAtValue == null
            ? null
            : DateTime.parse(expiresAtValue);
      });
    } catch (e) {
      debugPrint('[Invite] load active invite failed: $e');
    } finally {
      _loadingInvite = false;
    }
  }

  Future<void> _loadAnniversaries() async {
    if (_loadingAnniversaries) return;
    _loadingAnniversaries = true;

    if (!widget.controller.supabaseReady ||
        !widget.controller.hasActiveCoupleSpace) {
      _loadingAnniversaries = false;
      return;
    }
    try {
      final spaceId = widget.controller.currentSpaceId!;
      final response = await Supabase.instance.client
          .from('anniversaries')
          .select('id, type, title, date, is_custom')
          .eq('couple_space_id', spaceId)
          .order('is_custom', ascending: true)
          .order('date', ascending: true);

      if (!mounted) {
        _loadingAnniversaries = false;
        return;
      }

      final items = (response as List<dynamic>)
          .map(
            (row) => _AnniversaryItem(
              id: row['id'] as String,
              type: row['type'] as String,
              title: row['title'] as String,
              date: DateTime.parse(row['date'] as String),
              isCustom: row['is_custom'] as bool? ?? false,
            ),
          )
          .toList();

      if (mounted) {
        setState(() => _anniversaries = items);
      }
    } catch (e) {
      debugPrint('[Partner] loadAnniversaries failed: $e');
    } finally {
      _loadingAnniversaries = false;
    }
  }

  String _generateRandomCode() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random();
    return List.generate(8, (_) => chars[random.nextInt(chars.length)]).join();
  }

  Future<void> _generateInviteCode() async {
    if (_generatingInvite) return;

    setState(() => _generatingInvite = true);

    try {
      var coupleSpaceId = widget.controller.currentSpaceId;
      if (coupleSpaceId == null) {
        await widget.controller.refreshAllData();
        coupleSpaceId = widget.controller.currentSpaceId;
      }
      if (coupleSpaceId == null) {
        throw StateError('No currentSpaceId available for invite generation');
      }

      final code = _generateRandomCode();
      final response = await Supabase.instance.client.rpc(
        'create_couple_invite',
        params: {'p_couple_space_id': coupleSpaceId, 'p_plain_code': code},
      );

      final data = switch (response) {
        final List<dynamic> rows when rows.isNotEmpty =>
          rows.first as Map<String, dynamic>,
        final Map<String, dynamic> row => row,
        _ => throw StateError('Unexpected invite response: $response'),
      };
      setState(() {
        _inviteLoadedSpaceId = coupleSpaceId;
        _inviteCode = (data['plain_code'] as String?) ?? code;
        _inviteExpiresAt = DateTime.parse(data['expires_at'] as String);
      });
    } catch (e) {
      debugPrint('[Invite] generate failed: $e');
      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.inviteGenerateFailedMessage)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _generatingInvite = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          widget.title ?? strings.invitePartnerTitle,
          style: TextStyle(color: isDark ? AppTheme.warmWhite90 : null),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: PageAtmosphere(
        padding: PageAtmosphere.subPage(context),
        child: widget.isPaired
            ? _buildPairedContent(context, strings, isDark)
            : _buildSingleContent(context, strings, isDark),
      ),
    );
  }

  Widget _buildPairedContent(
    BuildContext context,
    AppStrings strings,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final name = widget.partnerName ?? strings.partnerFallbackName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageSectionHeader(
          title: strings.inviteAboutPartnerTitle,
          subtitle: strings.invitePartnerJoinedLabel,
        ),
        const SizedBox(height: 10),
        _UsCard(
          isDark: isDark,
          variant: PageSurfaceVariant.secondary,
          key: const ValueKey('us-partner-profile-section'),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _SoftAvatar(
                    label: displayInitial(
                      name,
                      fallback: strings.partnerFallbackName,
                    ),
                    isDark: isDark,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          key: const ValueKey('us-partner-name'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          strings.invitePartnerJoinedLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? AppTheme.warmWhite60
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PageInsetPanel(
                child: Text(
                  strings.invitePartnerMoreInfoLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark
                        ? AppTheme.warmWhite60
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // ── 纪念日区域 ──
        PageSectionHeader(title: strings.anniversarySectionTitle),
        const SizedBox(height: 10),
        for (final type in ['first_met', 'relationship_start'])
          if (!_anniversaries.any((item) => item.type == type))
            PageListItem(
              leading: const PageIconBadge(
                icon: Icons.add_circle_outline,
                size: 34,
              ),
              title: type == 'first_met'
                  ? strings.firstMetAnniversary
                  : strings.relationshipStartAnniversary,
              subtitle: strings.relationshipStartEmpty,
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
              ),
              onTap: () => _setMissingAnniversary(context, strings, type),
            ),
        ..._anniversaries.map(
          (anniversary) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _AnniversaryCard(
              anniversary: anniversary,
              isDark: isDark,
              onTap: () => _editAnniversaryDate(context, strings, anniversary),
              onDelete: anniversary.isCustom
                  ? () => _deleteAnniversary(context, strings, anniversary)
                  : null,
            ),
          ),
        ),
        // 添加自定义纪念日按钮
        if (_anniversaries.where((a) => a.isCustom).length < 2)
          _UsCard(
            isDark: isDark,
            variant: PageSurfaceVariant.primary,
            child: ShuoPressable(
              borderRadius: BorderRadius.circular(AppTheme.radius2xl),
              semanticLabel: strings.addCustomAnniversary,
              onTap: () => _addCustomAnniversary(context, strings),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Icon(
                      Icons.add_circle_outline,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 14),
                    Text(
                      strings.addCustomAnniversary,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _setMissingAnniversary(
    BuildContext context,
    AppStrings strings,
    String type,
  ) async {
    final title = type == 'first_met'
        ? strings.firstMetAnniversary
        : strings.relationshipStartAnniversary;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      helpText: title,
    );
    if (picked == null || !context.mounted) return;
    try {
      await Supabase.instance.client.from('anniversaries').insert({
        'couple_space_id': widget.controller.currentSpaceId!,
        'type': type,
        'title': title,
        'date': _formatDate(picked),
        'is_custom': false,
      });
      await _loadAnniversaries();
      await widget.controller.refreshAllData();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.networkCheckConnectionError)),
        );
      }
    }
  }

  Future<void> _editAnniversaryDate(
    BuildContext context,
    AppStrings strings,
    _AnniversaryItem anniversary,
  ) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: anniversary.date,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 10),
      helpText: anniversary.title,
    );

    if (picked != null && context.mounted) {
      try {
        await Supabase.instance.client
            .from('anniversaries')
            .update({'date': _formatDate(picked)})
            .eq('id', anniversary.id);
        await _loadAnniversaries();
      } catch (e) {
        debugPrint('[Partner] editAnniversaryDate failed: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(strings.networkCheckConnectionError)),
          );
        }
      }
    }
  }

  Future<void> _addCustomAnniversary(
    BuildContext context,
    AppStrings strings,
  ) async {
    if (_anniversaries.where((a) => a.isCustom).length >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.maxCustomAnniversariesReached)),
      );
      return;
    }

    final titleController = TextEditingController();
    DateTime selectedDate = DateTime.now();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(strings.addCustomAnniversary),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogFieldLabel(text: strings.customAnniversaryTitleHint),
              TextField(
                controller: titleController,
                decoration: InputDecoration(
                  hintText: strings.calendarTitleHint,
                ),
                style: AppTheme.displaySerif.copyWith(
                  fontSize: 16,
                  height: 1.45,
                  color: Theme.of(dialogContext).brightness == Brightness.dark
                      ? AppTheme.warmWhite90
                      : AppTheme.textPrimary,
                ),
                autofocus: true,
              ),
              const SizedBox(height: 16),
              DialogPickerRow(
                icon: Icons.calendar_today_outlined,
                label: strings.anniversaryDateLabel,
                value: _formatDate(selectedDate),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: dialogContext,
                    initialDate: selectedDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(DateTime.now().year + 10),
                  );
                  if (picked != null) {
                    setDialogState(() => selectedDate = picked);
                  }
                },
              ),
            ],
          ),
          actions: [
            ShuoButton(
              variant: ShuoButtonVariant.ghost,
              label: strings.profileCancelLabel,
              onPressed: () => Navigator.pop(dialogContext),
            ),
            ShuoButton(
              variant: ShuoButtonVariant.primary,
              label: strings.profileSaveLabel,
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty) return;
                Navigator.pop(dialogContext, {
                  'title': title,
                  'date': selectedDate,
                });
              },
            ),
          ],
        ),
      ),
    );

    if (result != null && context.mounted) {
      try {
        await Supabase.instance.client.from('anniversaries').insert({
          'couple_space_id': widget.controller.currentSpaceId!,
          'type': 'custom',
          'title': result['title'] as String,
          'date': _formatDate(result['date'] as DateTime),
          'is_custom': true,
        });
        await _loadAnniversaries();
      } catch (e) {
        debugPrint('[Partner] addCustomAnniversary failed: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(strings.networkCheckConnectionError)),
          );
        }
      }
    }
  }

  Future<void> _deleteAnniversary(
    BuildContext context,
    AppStrings strings,
    _AnniversaryItem anniversary,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(strings.deleteAnniversary),
        content: Text(strings.deleteAnniversaryConfirm),
        actions: [
          ShuoButton(
            variant: ShuoButtonVariant.ghost,
            label: strings.profileCancelLabel,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          ShuoButton(
            variant: ShuoButtonVariant.danger,
            label: strings.deleteAnniversary,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await Supabase.instance.client
            .from('anniversaries')
            .delete()
            .eq('id', anniversary.id);
        await _loadAnniversaries();
      } catch (e) {
        debugPrint('[Partner] deleteAnniversary failed: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(strings.networkCheckConnectionError)),
          );
        }
      }
    }
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  Widget _buildSingleContent(
    BuildContext context,
    AppStrings strings,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageSectionHeader(
          title: strings.inviteInvitePartnerTitle,
          subtitle: strings.inviteLeaveSpotSubtitle,
        ),
        const SizedBox(height: 10),
        _UsCard(
          isDark: isDark,
          variant: PageSurfaceVariant.secondary,
          key: const ValueKey('us-invite-placeholder-section'),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PageIconBadge(
                    icon: Icons.mark_email_unread_outlined,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      strings.inviteLeaveSpotSubtitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                strings.inviteSpotDescription,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark
                      ? AppTheme.warmWhite60
                      : colorScheme.onSurfaceVariant,
                ),
              ),
              if (_inviteCode != null && _inviteExpiresAt != null) ...[
                const SizedBox(height: 16),
                _InviteCodeBox(
                  code: _inviteCode!,
                  expiryText: _inviteExpiryText(strings, _inviteExpiresAt!),
                  isDark: isDark,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        PageSectionHeader(
          title: strings.inviteActionsTitle,
          subtitle: strings.inviteActionsSubtitle,
        ),
        const SizedBox(height: 10),
        _UsCard(
          isDark: isDark,
          variant: PageSurfaceVariant.primary,
          key: const ValueKey('us-space-invite-actions'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              children: [
                ShuoButton(
                  expand: true,
                  loading: _generatingInvite,
                  onPressed: (_generatingInvite || widget.acceptingInvite)
                      ? null
                      : _generateInviteCode,
                  variant: ShuoButtonVariant.secondary,
                  icon: Icons.vpn_key_outlined,
                  label: strings.inviteGenerateCodeButton,
                ),
                const SizedBox(height: 10),
                ShuoButton(
                  expand: true,
                  loading: widget.acceptingInvite,
                  onPressed: widget.acceptingInvite
                      ? null
                      : widget.onShowInviteDialog,
                  variant: ShuoButtonVariant.secondary,
                  icon: Icons.login,
                  label: widget.acceptingInvite
                      ? strings.inviteAccepting
                      : strings.inviteEnterCodeJoinButton,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _inviteExpiryText(AppStrings strings, DateTime expiresAt) {
    return strings.inviteExpiryText(
      expiresAt.month,
      expiresAt.day,
      expiresAt.hour,
      expiresAt.minute,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Space Status Screen (secondary page)
// ═══════════════════════════════════════════════════════════════════════

/// Snapshot of a pending exit request, used for testing.
class ExitRequestSnapshot {
  const ExitRequestSnapshot({
    required this.requestId,
    required this.requestedBy,
  });

  final String requestId;
  final String requestedBy;
}

class SpaceStatusScreen extends StatefulWidget {
  const SpaceStatusScreen({
    super.key,
    required this.controller,
    required this.partnerName,
    this.initialExitRequest,
    this.onRequestExit,
    this.onApproveExit,
  });

  final AppController controller;
  final String? partnerName;

  /// If provided, skip the Supabase query and use this state directly.
  /// Pass null to indicate no pending request; non-null for a pending request.
  final ExitRequestSnapshot? initialExitRequest;

  /// If provided, call this instead of the real RPC when requesting exit.
  /// Returns the new pending request id, or null on failure.
  final Future<String?> Function()? onRequestExit;

  /// If provided, call this instead of the real RPC when approving exit.
  final Future<bool> Function(String requestId)? onApproveExit;

  @override
  State<SpaceStatusScreen> createState() => _SpaceStatusScreenState();
}

class _SpaceStatusScreenState extends State<SpaceStatusScreen> {
  bool _loading = true;
  bool _actionInProgress = false;
  String? _pendingRequestId;
  String? _pendingRequesterId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialExitRequest != null) {
      // Use injected state (test seam).
      final snapshot = widget.initialExitRequest!;
      _pendingRequestId = snapshot.requestId;
      _pendingRequesterId = snapshot.requestedBy;
      _loading = false;
    } else if (widget.onRequestExit != null || widget.onApproveExit != null) {
      // Test seam active, explicit null = no pending request.
      _loading = false;
    } else {
      _loadExitRequest();
    }
  }

  Future<void> _loadExitRequest() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    if (!widget.controller.supabaseReady) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = 'Supabase not ready';
        });
      }
      return;
    }

    final spaceId = widget.controller.currentSpaceId;
    if (spaceId == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = 'No active space';
        });
      }
      return;
    }

    try {
      final response = await Supabase.instance.client
          .from('couple_space_exit_requests')
          .select('id, requested_by')
          .eq('couple_space_id', spaceId)
          .eq('status', 'pending')
          .maybeSingle();

      if (!mounted) return;

      if (response != null) {
        setState(() {
          _pendingRequestId = response['id'] as String;
          _pendingRequesterId = response['requested_by'] as String;
          _loading = false;
        });
      } else {
        setState(() {
          _pendingRequestId = null;
          _pendingRequesterId = null;
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('[ExitRequest] load failed: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = 'Failed to load';
        });
      }
    }
  }

  bool get _isSelfRequested =>
      _pendingRequesterId == widget.controller.selfProfileId;

  bool get _isPartnerRequested =>
      _pendingRequestId != null && !_isSelfRequested;

  Future<void> _requestExit() async {
    final strings = AppStrings.of(context);

    // First confirmation: strong warning.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(strings.exitSpaceWarningTitle),
        content: Text(strings.exitSpaceWarningBody),
        actions: [
          ShuoButton(
            variant: ShuoButtonVariant.ghost,
            onPressed: () => Navigator.pop(ctx, false),
            label: strings.profileCancelLabel,
          ),
          ShuoButton(
            variant: ShuoButtonVariant.primary,
            onPressed: () => Navigator.pop(ctx, true),
            label: strings.exitSpaceConfirmTitle,
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Second confirmation: explicit confirm.
    final doubleConfirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(strings.exitSpaceConfirmTitle),
        content: Text(strings.exitSpaceConfirmBody),
        actions: [
          ShuoButton(
            variant: ShuoButtonVariant.ghost,
            onPressed: () => Navigator.pop(ctx, false),
            label: strings.profileCancelLabel,
          ),
          ShuoButton(
            variant: ShuoButtonVariant.primary,
            onPressed: () => Navigator.pop(ctx, true),
            label: strings.exitSpaceButton,
          ),
        ],
      ),
    );

    if (doubleConfirmed != true || !mounted) return;

    setState(() => _actionInProgress = true);

    try {
      if (widget.onRequestExit != null) {
        final newId = await widget.onRequestExit!();
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.exitSpaceWaiting)));
        if (newId != null) {
          setState(() {
            _pendingRequestId = newId;
            _pendingRequesterId = widget.controller.selfProfileId;
          });
        }
      } else {
        await Supabase.instance.client.rpc('request_couple_space_exit');
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.exitSpaceWaiting)));
        await _loadExitRequest();
      }
    } catch (e) {
      debugPrint('[ExitRequest] request failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.exitSpaceError)));
      }
    } finally {
      if (mounted) {
        setState(() => _actionInProgress = false);
      }
    }
  }

  Future<void> _approveExit() async {
    final strings = AppStrings.of(context);
    final requestId = _pendingRequestId;
    if (requestId == null) return;

    // Confirmation dialog.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(strings.exitSpaceApproveConfirmTitle),
        content: Text(strings.exitSpaceApproveConfirmBody),
        actions: [
          ShuoButton(
            variant: ShuoButtonVariant.ghost,
            onPressed: () => Navigator.pop(ctx, false),
            label: strings.profileCancelLabel,
          ),
          ShuoButton(
            variant: ShuoButtonVariant.primary,
            onPressed: () => Navigator.pop(ctx, true),
            label: strings.exitSpaceApproveButton,
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionInProgress = true);

    try {
      if (widget.onApproveExit != null) {
        await widget.onApproveExit!(requestId);
      } else {
        await Supabase.instance.client.rpc(
          'approve_couple_space_exit',
          params: {'p_request_id': requestId},
        );
      }

      // Refresh AppController to return to single mode.
      await widget.controller.refreshAfterInviteAccepted();

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.exitSpaceSuccess)));

      // Pop back to Us screen (now in single mode).
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('[ExitRequest] approve failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.exitSpaceError)));
      }
    } finally {
      if (mounted) {
        setState(() => _actionInProgress = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final partnerName = widget.partnerName ?? strings.partnerFallbackName;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          strings.spaceStatusLabel,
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
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
            ? Center(
                child: Text(
                  strings.exitSpaceError,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark
                        ? AppTheme.warmWhite60
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            : _buildContent(context, strings, isDark, partnerName),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppStrings strings,
    bool isDark,
    String partnerName,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Space status info.
        PageSectionHeader(
          title: strings.spaceStatusLabel,
          subtitle: strings.exitSpaceStatusActive,
        ),
        const SizedBox(height: 10),
        _UsCard(
          isDark: isDark,
          variant: PageSurfaceVariant.secondary,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              PageIconBadge(
                icon: Icons.check_circle_outline,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.exitSpaceStatusActive,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      strings.spaceSharingWithPartner(partnerName),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppTheme.warmWhite60
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // Exit section.
        PageSectionHeader(
          title: strings.exitSpaceSection,
          subtitle: strings.exitSpaceReturnToSingleHint,
        ),
        const SizedBox(height: 10),
        _UsCard(
          isDark: isDark,
          variant: PageSurfaceVariant.primary,
          padding: const EdgeInsets.all(20),
          child: _buildExitSection(context, strings, isDark, partnerName),
        ),
      ],
    );
  }

  Widget _buildExitSection(
    BuildContext context,
    AppStrings strings,
    bool isDark,
    String partnerName,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_isSelfRequested) {
      // Self requested, waiting for partner.
      return Row(
        children: [
          Icon(
            Icons.hourglass_top,
            color: isDark ? AppTheme.warmWhite60 : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              strings.exitSpaceWaiting,
              key: const ValueKey('exit-space-waiting'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isDark
                    ? AppTheme.warmWhite60
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    if (_isPartnerRequested) {
      // Partner requested, show approve button.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.exitSpacePartnerRequest,
            key: const ValueKey('exit-space-partner-request'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? AppTheme.warmWhite90 : colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          ShuoButton(
            key: const ValueKey('exit-space-approve-button'),
            expand: true,
            loading: _actionInProgress,
            onPressed: _actionInProgress ? null : _approveExit,
            variant: ShuoButtonVariant.primary,
            label: strings.exitSpaceApproveButton,
          ),
        ],
      );
    }

    // No pending request, show exit button.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          strings.exitSpaceWarningBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark ? AppTheme.warmWhite60 : colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        ShuoButton(
          key: const ValueKey('exit-space-request-button'),
          expand: true,
          loading: _actionInProgress,
          onPressed: _actionInProgress ? null : _requestExit,
          variant: ShuoButtonVariant.secondary,
          label: strings.exitSpaceButton,
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Anniversary Card
// ═══════════════════════════════════════════════════════════════════════

class _AnniversaryCard extends StatelessWidget {
  const _AnniversaryCard({
    required this.anniversary,
    required this.isDark,
    required this.onTap,
    this.onDelete,
  });

  final _AnniversaryItem anniversary;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final strings = AppStrings.of(context);

    final dateStr =
        '${anniversary.date.year}-${anniversary.date.month.toString().padLeft(2, '0')}-${anniversary.date.day.toString().padLeft(2, '0')}';

    final icon = switch (anniversary.type) {
      'first_met' => Icons.people_outline,
      'relationship_start' => Icons.favorite_outline,
      _ => Icons.celebration_outlined,
    };

    return _UsCard(
      isDark: isDark,
      variant: PageSurfaceVariant.primary,
      key: ValueKey('us-anniversary-${anniversary.id}'),
      child: ShuoPressable(
        borderRadius: BorderRadius.circular(AppTheme.radius2xl),
        semanticLabel: anniversary.title,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(anniversary.title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      dateStr,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppTheme.warmWhite60
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                Tooltip(
                  message: strings.deleteAnniversary,
                  child: ShuoPressable(
                    onTap: onDelete,
                    semanticLabel: strings.deleteAnniversary,
                    minWidth: 40,
                    minHeight: 40,
                    borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.delete_outline,
                        size: 19,
                        color: isDark
                            ? AppTheme.warmWhite60
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: isDark
                      ? AppTheme.warmWhite60
                      : colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Private visual components
// ═══════════════════════════════════════════════════════════════════════

/// Unified card for the Us page — clean borders, soft elevation.
class _UsCard extends StatelessWidget {
  const _UsCard({
    super.key,
    required this.child,
    this.isDark = false,
    this.variant = PageSurfaceVariant.primary,
    this.padding,
  });

  final Widget child;
  final bool isDark;
  final PageSurfaceVariant variant;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return PageSurfaceCard(
      variant: variant,
      radius: AppTheme.radius2xl,
      padding: padding ?? EdgeInsets.zero,
      child: child,
    );
  }
}

/// Soft paper card used across the Us page.
BoxDecoration _usPaper(BuildContext context, bool isDark) {
  final t = ShuoTokens.of(context);
  return BoxDecoration(
    color: isDark ? t.nightElevated : t.surface,
    borderRadius: BorderRadius.circular(t.radiusXl),
    border: Border.all(
      color: isDark ? t.nightHairline : t.hairline,
      width: t.borderDefault,
    ),
    boxShadow: isDark ? t.elevation1 : t.elevation2,
  );
}

class _UsMasthead extends StatelessWidget {
  const _UsMasthead({
    required this.strings,
    required this.isDark,
    this.onDarkBackground = false,
    required this.onSettings,
    required this.onProfile,
  });

  final AppStrings strings;
  final bool isDark;
  final bool onDarkBackground;
  final VoidCallback onSettings;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => JournalPageHeading(
    title: strings.usPageTitle,
    subtitle: strings.usPageSubtitle,
    onDarkBackground: onDarkBackground,
    actions: [
      PageMastheadAction(
        key: const ValueKey('us-settings-icon'),
        icon: Icons.settings_outlined,
        tooltip: strings.settingsOpenLabel,
        onPressed: onSettings,
      ),
      const SizedBox(width: 6),
      PageMastheadAction(
        icon: Icons.person_outline,
        tooltip: strings.profileOpenLabel,
        onPressed: onProfile,
      ),
    ],
  );
}

class _SpaceModule extends StatelessWidget {
  const _SpaceModule({
    super.key,
    required this.isDark,
    required this.title,
    required this.entries,
    this.cardKey = 'us-space-module-card',
  });

  final bool isDark;
  final String title;
  final List<_SpaceModuleEntryData> entries;
  final String cardKey;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          // The label sits on the night plate up top and on the pale wash
          // further down, so light mode keeps the cream chip it always had and
          // dark mode keeps bare gold type.
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isDark
                  ? null
                  : tokens.surface.withValues(alpha: 0.84),
              borderRadius: BorderRadius.circular(tokens.radiusSm - 2),
            ),
            child: Padding(
              padding: isDark
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                title,
                style: tokens.typography.overline.copyWith(
                  fontSize: 10.5,
                  letterSpacing: 1.6,
                  color: isDark ? tokens.goldSoft : tokens.roseInk,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          key: ValueKey(cardKey),
          width: double.infinity,
          child: DecoratedBox(
            decoration: _usPaper(context, isDark),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  spacing: 10,
                  runSpacing: 12,
                  children: [
                    for (final entry in entries)
                      SizedBox(
                        width: (constraints.maxWidth - 10) / 2,
                        child: _SpaceModuleEntry(data: entry, isDark: isDark),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SpaceModuleEntryData {
  const _SpaceModuleEntryData({
    required this.icon,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
}

/// Icon over label, the shape this tab has always used. Two of these per card
/// read as a couple's shelf of keepsakes; a chevron list reads as settings.
class _SpaceModuleEntry extends StatelessWidget {
  const _SpaceModuleEntry({required this.data, required this.isDark});

  final _SpaceModuleEntryData data;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final enabled = data.onTap != null;
    final labelColor = enabled
        ? (isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary)
        : (isDark ? AppTheme.warmWhite60 : AppTheme.warmGray400);

    // ShuoPressable already publishes button + label + enabled + onTap;
    // wrapping it in a second Semantics node made screen readers announce
    // every tile twice.
    return ShuoPressable(
        key: ValueKey('us-space-entry-${data.label}'),
        onTap: data.onTap,
        enabled: enabled,
        semanticLabel: data.label,
        minHeight: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusLg),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.42,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? AppTheme.rose.withValues(alpha: 0.14)
                        : AppTheme.blushMist,
                    border: Border.all(
                      color: AppTheme.blush.withValues(
                        alpha: isDark ? 0.30 : 0.50,
                      ),
                      width: 0.9,
                    ),
                  ),
                  child: Icon(
                    data.icon,
                    size: 20,
                    color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  data.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.typography.interactiveLabel.copyWith(
                    fontSize: 12.5,
                    height: 1.3,
                    letterSpacing: 0.1,
                    fontWeight: FontWeight.w500,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

/// Small icon container used in cards.
class _SoftAvatar extends StatelessWidget {
  const _SoftAvatar({required this.label, required this.isDark});

  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  AppTheme.rose.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.04),
                ]
              : const [AppTheme.blushMist, AppTheme.paper],
        ),
        border: Border.all(
          color: AppTheme.blush.withValues(alpha: isDark ? 0.3 : 0.55),
          width: 0.9,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: AppTheme.displaySerif.copyWith(
          fontSize: 19,
          color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
        ),
      ),
    );
  }
}

class _HeroAvatarPair extends StatelessWidget {
  const _HeroAvatarPair({
    required this.selfAvatarLabel,
    required this.partnerAvatarLabel,
    required this.isPaired,
    required this.isDark,
    required this.onTapSelf,
    required this.onTapPartner,
  });

  final String selfAvatarLabel;
  final String partnerAvatarLabel;
  final bool isPaired;
  final bool isDark;
  final VoidCallback onTapSelf;
  final VoidCallback onTapPartner;

  @override
  Widget build(BuildContext context) {
    final heartColor = isDark ? AppTheme.goldSoft : AppTheme.roseDeep;

    return SizedBox(
      width: 170,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 18,
            child: ShuoPressable(
              onTap: onTapSelf,
              semanticLabel: selfAvatarLabel,
              minWidth: 64,
              minHeight: 64,
              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              child: _HeroRelationshipAvatar(
                key: const ValueKey('us-hero-self-slot'),
                label: selfAvatarLabel,
                isDark: isDark,
              ),
            ),
          ),
          Positioned(
            right: 18,
            child: ShuoPressable(
              onTap: onTapPartner,
              semanticLabel: partnerAvatarLabel,
              minWidth: 64,
              minHeight: 64,
              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              child: isPaired
                  ? _HeroRelationshipAvatar(
                      key: const ValueKey('us-hero-partner-slot'),
                      label: partnerAvatarLabel,
                      isDark: isDark,
                      alignRight: true,
                    )
                  : _HeroAddAvatar(
                      key: const ValueKey('us-hero-single-slot'),
                      isDark: isDark,
                    ),
            ),
          ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? AppTheme.nightSurface
                  : Colors.white.withValues(alpha: 0.92),
              border: Border.all(
                color: AppTheme.blush.withValues(alpha: isDark ? 0.3 : 0.5),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: heartColor.withValues(alpha: isDark ? 0.24 : 0.12),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                  spreadRadius: -8,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(
              isPaired ? Icons.favorite_rounded : Icons.favorite_border,
              color: heartColor,
              size: 17,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroRelationshipAvatar extends StatelessWidget {
  const _HeroRelationshipAvatar({
    super.key,
    required this.label,
    required this.isDark,
    this.alignRight = false,
  });

  final String label;
  final bool isDark;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isDark
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.rose.withValues(alpha: 0.24),
                  Colors.white.withValues(alpha: 0.04),
                ],
              )
            : LinearGradient(
                begin: alignRight ? Alignment.topRight : Alignment.topLeft,
                end: alignRight ? Alignment.bottomLeft : Alignment.bottomRight,
                colors: const [AppTheme.blushMist, AppTheme.paper],
              ),
        border: Border.all(
          color: AppTheme.blush.withValues(alpha: isDark ? 0.32 : 0.62),
          width: 1.2,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppTheme.roseInk.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                  spreadRadius: -11,
                ),
              ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: AppTheme.displaySerif.copyWith(
          fontSize: 24,
          color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
        ),
      ),
    );
  }
}

class _HeroAddAvatar extends StatelessWidget {
  const _HeroAddAvatar({super.key, required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DottedCircle(
      size: 64,
      isDark: isDark,
      child: Icon(
        Icons.add,
        size: 24,
        color: isDark ? AppTheme.warmWhite60 : AppTheme.roseDeep,
      ),
    );
  }
}

class _HeroNameLabel extends StatelessWidget {
  const _HeroNameLabel({
    required this.name,
    required this.genderIcon,
    required this.isDark,
    this.isPlaceholder = false,
  });

  final String name;
  final IconData? genderIcon;
  final bool isDark;
  final bool isPlaceholder;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            name,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.displaySerif.copyWith(
              fontSize: 16,
              height: 1.3,
              color: isPlaceholder
                  ? (isDark ? AppTheme.warmWhite60 : AppTheme.brown)
                  : (isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary),
            ),
          ),
        ),
        if (genderIcon != null) ...[
          const SizedBox(width: 4),
          Icon(genderIcon, size: 15, color: colorScheme.primary),
        ],
      ],
    );
  }
}

/// Hero 区关系信号行：以克制的 token 语义色呈现关系温度、互动频率、
/// 共同记忆三项信号，与天数统计形成同一层级的信息补充。
class _HeroSignalRow extends StatelessWidget {
  const _HeroSignalRow({required this.isDark, required this.days});

  final bool isDark;
  final int days;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final strings = AppStrings.of(context);

    // 以天数推导温度档位，避免硬编码具体数值。
    final int temperatureLevel;
    if (days >= 365) {
      temperatureLevel = 3;
    } else if (days >= 90) {
      temperatureLevel = 2;
    } else {
      temperatureLevel = 1;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 关系温度
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? tokens.nightElevated
                : tokens.roseMist.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: isDark ? tokens.nightHairline : tokens.hairline,
              width: tokens.borderDefault,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_outlined,
                size: 13,
                color: isDark ? tokens.goldSoft : tokens.roseDeep,
              ),
              const SizedBox(width: 4),
              Text(
                temperatureLevel == 3
                    ? '温暖'
                    : temperatureLevel == 2
                    ? '稳定'
                    : '初燃',
                style: tokens.typography.caption.copyWith(
                  color: isDark ? tokens.onDarkSoft : tokens.roseInk,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // 互动频率
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? tokens.nightElevated
                : tokens.roseMist.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: isDark ? tokens.nightHairline : tokens.hairline,
              width: tokens.borderDefault,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 13,
                color: isDark ? tokens.goldSoft : tokens.roseDeep,
              ),
              const SizedBox(width: 4),
              Text(
                strings.interactionSectionTitle,
                style: tokens.typography.caption.copyWith(
                  color: isDark ? tokens.onDarkSoft : tokens.roseInk,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // 共同记忆
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? tokens.nightElevated
                : tokens.roseMist.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: isDark ? tokens.nightHairline : tokens.hairline,
              width: tokens.borderDefault,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.photo_album_outlined,
                size: 13,
                color: isDark ? tokens.goldSoft : tokens.roseDeep,
              ),
              const SizedBox(width: 4),
              Text(
                strings.memoriesSectionTitle,
                style: tokens.typography.caption.copyWith(
                  color: isDark ? tokens.onDarkSoft : tokens.roseInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Invite code display box with copy button.
class _InviteCodeBox extends StatelessWidget {
  const _InviteCodeBox({
    required this.code,
    required this.expiryText,
    required this.isDark,
  });

  final String code;
  final String expiryText;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final strings = AppStrings.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? AppTheme.nightMuted.withValues(alpha: 0.4)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.inviteCurrentCodeLabel,
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  code,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFamily: 'monospace',
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(expiryText, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: strings.inviteCopyCodeTooltip,
            child: ShuoPressable(
              key: const ValueKey('invite-code-copy-button'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(strings.inviteCodeCopied)),
                  );
                }
              },
              semanticLabel: strings.inviteCopyCodeTooltip,
              minWidth: 40,
              minHeight: 40,
              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.copy_rounded,
                  size: 19,
                  color: isDark
                      ? AppTheme.warmWhite60
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
