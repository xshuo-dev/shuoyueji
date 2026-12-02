import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../app/perf_probe.dart';
import '../../shared/design/shuo_button.dart';
import '../../shared/design/shuo_interactive_card.dart';
import '../../shared/design/shuo_pressable.dart';
import '../../shared/design/shuo_tokens.dart';
import '../../shared/utils/display_name.dart';
import 'home_cover.dart';
import '../../shared/widgets/ambient_effect.dart';
import '../../shared/widgets/cached_storage_image.dart';
import '../../shared/widgets/dreamy_scene_backdrop.dart';
import '../../shared/widgets/journal_state_view.dart';
import '../../shared/widgets/page_visual_language.dart';
import 'cover_album_controller.dart';
import 'cover_album_sheet.dart';
import 'cover_carousel.dart';
import 'cover_photo_picker.dart';
import 'home_data_source.dart';
import 'home_day_math.dart';
import 'home_snapshot_cache.dart';
import 'light_interactions_controller.dart';
import 'light_interactions_repository.dart';
import 'partner_activity.dart';
import 'today_together_card.dart';
import '../../shared/design/shuo_accents.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenCalendar,
    required this.onOpenPlansNotes,
    required this.onOpenUs,
    required this.onCreatePlan,
    required this.onWriteNote,
    this.onOpenNotifications,
    this.dataSource,
    this.snapshotCache,
    this.lightRepository,
    this.enableLightInteractions = true,
  });

  /// Injectable seams used by the home performance regression tests. In the
  /// running app they stay null and the defaults in [_HomeScreenState] apply.
  final HomeDataSource? dataSource;
  final HomeSnapshotCache? snapshotCache;
  final LightInteractionsRepository? lightRepository;

  /// Test seam: when false the light-interaction card never touches Supabase,
  /// so widget tests can exercise the home loaders without a live client.
  final bool enableLightInteractions;

  final VoidCallback onOpenCalendar;
  final VoidCallback onOpenPlansNotes;
  final VoidCallback onOpenUs;
  final VoidCallback onCreatePlan;
  final VoidCallback onWriteNote;
  final VoidCallback? onOpenNotifications;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _HomeSectionStatus { idle, loading, ready, failed }

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _loadThrottle = Duration(minutes: 5);

  String? _quote;
  String? _dailyQuote;
  _AnniversaryCountdown? _nextAnniversary;
  DateTime? _relationshipStartDate;
  _RecentEntry? _recentNote;
  _RecentEntry? _recentPlan;
  List<PartnerActivityItem> _partnerActivity = const [];
  String? _coverOwnerSignature;
  bool _coverProcessing = false;
  _HomeSectionStatus _anniversariesStatus = _HomeSectionStatus.idle;
  _HomeSectionStatus _recentStatus = _HomeSectionStatus.idle;
  bool _anniversariesInFlight = false;
  bool _recentInFlight = false;
  bool _activityInFlight = false;
  bool _firstFrameMarked = false;
  String? _hydratedKey;
  HomeDataSource? _fallbackDataSource;
  HomeSnapshotCache? _fallbackSnapshotCache;
  DateTime? _lastLoadTime;
  String? _lastSignature;
  int _anniversariesRequestId = 0;
  int _recentRequestId = 0;
  int _activityRequestId = 0;
  DateTime? _lastActivityLoadAt;
  String? _hydratedUserKey;
  String? _hydratedSpaceKey;
  AppController? _controller;
  LightInteractionsController? _lightInteractions;
  String? _lightSpaceId;
  Timer? _activityTimer;
  final ScrollController _homeScrollController = ScrollController();
  bool _showStickySignature = false;
  static const double _stickySignatureRevealOffset = 232;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _homeScrollController.addListener(_onHomeScroll);

    _activityTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      final controller = _controller;
      final spaceId = controller?.currentSpaceId;
      if (controller == null || spaceId == null) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      unawaited(_loadPartnerActivitySection(spaceId, controller));
    });
    Future.microtask(() {
      if (mounted) _refreshHomeSections();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshHomeSections(force: true);
      // 回到前台只做一次「是否需要核对」的判断：60 秒内刚刷过就不再发请求。
      unawaited(_lightInteractions?.onAppForeground());
      unawaited(_controller?.refreshNotificationUnreadCount());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context);
    final coverOwner =
        '${controller.selfProfileId}|${controller.currentSpaceId}';
    _coverOwnerSignature = coverOwner;
    if (!identical(_controller, controller)) {
      _controller?.removeListener(_onControllerChanged);
      _controller = controller;
      controller.addListener(_onControllerChanged);
    }
    _ensureLightInteractions(controller);
    _hydrateFromCache(controller);
    final strings = AppStrings.of(context);
    _quote ??= _pickQuote(strings.homeHeroQuotes);
    _dailyQuote ??= _pickQuote(strings.homeHeroQuotes, excluding: _quote);
  }

  /// Reveals the compact couple signature once the cover has scrolled away,
  /// so the emotional anchor of the page does not disappear with the hero.
  void _onHomeScroll() {
    if (!_homeScrollController.hasClients) return;
    final shouldShow =
        _homeScrollController.offset > _stickySignatureRevealOffset;
    if (shouldShow == _showStickySignature) return;
    setState(() => _showStickySignature = shouldShow);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activityTimer?.cancel();
    _homeScrollController.removeListener(_onHomeScroll);
    _homeScrollController.dispose();

    _controller?.removeListener(_onControllerChanged);
    _lightInteractions?.dispose();
    super.dispose();
  }

  /// Builds the light-interaction controller once the couple space is known.
  /// Solo and signed-out states keep the card hidden instead of hammering RPCs.
  void _ensureLightInteractions(AppController controller) {
    if (!controller.supabaseReady ||
        !controller.hasActiveCoupleSpace ||
        controller.memberCount < 2) {
      return;
    }
    final spaceId = controller.currentSpaceId;
    if (spaceId == null) return;
    if (!widget.enableLightInteractions) return;
    _lightInteractions ??= LightInteractionsController(
      widget.lightRepository ?? SupabaseLightInteractionsRepository(),
    );
    if (_lightSpaceId == spaceId) return;
    _lightSpaceId = spaceId;
    final light = _lightInteractions!;
    Future.microtask(() {
      if (mounted && identical(_lightInteractions, light)) {
        light.load(spaceId);
      }
    });
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final controller = _controller;
    if (controller == null) return;
    _ensureLightInteractions(controller);
    final signature = _signatureOf(controller);
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    _hydrateFromCache(controller);
    _refreshHomeSections(force: true);
  }

  HomeDataSource get _dataSource =>
      widget.dataSource ?? (_fallbackDataSource ??= SupabaseHomeDataSource());

  HomeSnapshotCache get _snapshotCache =>
      widget.snapshotCache ?? (_fallbackSnapshotCache ??= HomeSnapshotCache());

  /// Paints the cached cards for this user+space before any request starts.
  /// The cache key doubles as the invalidation token: a partner switch or a
  /// sign-out changes it, so stale cards are never reused.
  void _hydrateFromCache(AppController controller) {
    final spaceId = controller.currentSpaceId;
    final userId = controller.selfProfileId;
    if (spaceId == null || userId == null) return;
    final key = '$userId|$spaceId';
    if (_hydratedKey == key) return;
    final previousUser = _hydratedUserKey;
    final previousSpace = _hydratedSpaceKey;
    _hydratedKey = key;
    _hydratedUserKey = userId;
    _hydratedSpaceKey = spaceId;
    if (previousUser != null &&
        previousSpace != null &&
        (previousUser != userId || previousSpace != spaceId)) {
      _invalidateSectionRequests();
      // Unbind / rebind or account switch: the previous pair's cards must not
      // survive on disk for the next identity.
      unawaited(
        _snapshotCache.clearSpace(userId: previousUser, spaceId: previousSpace),
      );
    }
    unawaited(_applySnapshot(key, userId, spaceId));
  }

  Future<void> _applySnapshot(String key, String userId, String spaceId) async {
    final started = DateTime.now();
    final snapshot = await _snapshotCache.read(
      userId: userId,
      spaceId: spaceId,
    );
    if (!mounted || _hydratedKey != key) return;
    if (snapshot == null) {
      debugPrint('[Home] cache miss key=$key');
      return;
    }
    final now = DateTime.now();
    setState(() {
      _relationshipStartDate =
          _relationshipStartDate ?? snapshot.relationshipStartDate;
      final cachedAnniversary = snapshot.nextAnniversary;
      if (_nextAnniversary == null && cachedAnniversary != null) {
        // Recompute the countdown from the stored date so a cached card never
        // shows a stale number of days.
        _nextAnniversary = _AnniversaryCountdown(
          title: cachedAnniversary.title,
          daysUntil: daysUntilInShanghai(
            cachedAnniversary.date,
            now,
          ).clamp(-1 << 30, 1 << 30),
          date: cachedAnniversary.date,
        );
      }
      final cachedNote = snapshot.recentNote;
      if (_recentNote == null && cachedNote != null) {
        _recentNote = _RecentEntry(
          title: cachedNote.title,
          dateLabel: cachedNote.dateLabel,
          icon: Icons.edit_note_rounded,
          accent: AppTheme.roseDeep,
        );
      }
      final cachedPlan = snapshot.recentPlan;
      if (_recentPlan == null && cachedPlan != null) {
        _recentPlan = _RecentEntry(
          title: cachedPlan.title,
          dateLabel: cachedPlan.dateLabel,
          icon: Icons.event_note_rounded,
          accent: AppTheme.wine,
        );
      }
    });
    perfMark(
      'home.cache.hit ${DateTime.now().difference(started).inMilliseconds}ms',
    );
  }

  Future<void> _persistSnapshot(String spaceId) async {
    final controller = _controller;
    final userId = controller?.selfProfileId;
    if (userId == null) return;
    final anniversary = _nextAnniversary;
    final note = _recentNote;
    final plan = _recentPlan;
    await _snapshotCache.write(
      userId: userId,
      spaceId: spaceId,
      snapshot: HomeSnapshot(
        relationshipStartDate: _relationshipStartDate,
        nextAnniversary: anniversary == null
            ? null
            : HomeAnniversarySnapshot(
                title: anniversary.title,
                date: anniversary.date,
              ),
        recentNote: note == null
            ? null
            : HomeRecentSnapshot(title: note.title, dateLabel: note.dateLabel),
        recentPlan: plan == null
            ? null
            : HomeRecentSnapshot(title: plan.title, dateLabel: plan.dateLabel),
      ),
    );
  }

  /// Fires the three sections independently. Each one owns its own loading,
  /// ready and failed state, so the days card can paint as soon as the
  /// anniversaries request returns instead of waiting for notes, plans and
  /// the partner activity feed.
  Future<void> _refreshHomeSections({bool force = false}) async {
    final controller = _controller ?? AppScope.read(context);
    if (!controller.supabaseReady || !controller.hasActiveCoupleSpace) {
      _resetSections();
      return;
    }
    if (!force &&
        _lastLoadTime != null &&
        DateTime.now().difference(_lastLoadTime!) < _loadThrottle &&
        _anniversariesStatus == _HomeSectionStatus.ready &&
        _recentStatus == _HomeSectionStatus.ready) {
      return;
    }
    final spaceId = controller.currentSpaceId!;
    _lastLoadTime = DateTime.now();
    await Future.wait<void>([
      _loadAnniversariesSection(spaceId),
      _loadRecentSection(spaceId),
      _loadPartnerActivitySection(spaceId, controller),
    ]);
  }

  /// A request for the previous space/account may still be running. Bumping
  /// the generation makes its late result a no-op, and clearing the in-flight
  /// flags keeps the new identity from being blocked behind that request.
  void _invalidateSectionRequests() {
    _anniversariesRequestId += 1;
    _recentRequestId += 1;
    _activityRequestId += 1;
    _anniversariesInFlight = false;
    _recentInFlight = false;
    _activityInFlight = false;
  }

  void _resetSections() {
    if (!mounted) return;
    _invalidateSectionRequests();
    setState(() {
      _nextAnniversary = null;
      _relationshipStartDate = null;
      _recentNote = null;
      _recentPlan = null;
      _partnerActivity = const [];
      _anniversariesStatus = _HomeSectionStatus.idle;
      _recentStatus = _HomeSectionStatus.idle;
      _hydratedKey = null;
      _lastLoadTime = DateTime.now();
      final controller = _controller;
      if (controller != null) _lastSignature = _signatureOf(controller);
    });
  }

  Future<void> _loadAnniversariesSection(String spaceId) async {
    if (_anniversariesInFlight) return;
    _anniversariesInFlight = true;
    final requestId = ++_anniversariesRequestId;
    if (mounted && _relationshipStartDate == null && _nextAnniversary == null) {
      setState(() => _anniversariesStatus = _HomeSectionStatus.loading);
    }
    final started = DateTime.now();
    try {
      final events = await _dataSource.fetchAnniversaries(spaceId);
      // `.timeout` only stops *waiting*; the request keeps running, so a late
      // answer must not overwrite a newer attempt, a switched space or a
      // signed-out state.
      if (!mounted ||
          requestId != _anniversariesRequestId ||
          spaceId != _controller?.currentSpaceId) {
        return;
      }
      final parsed = _parseAnniversaries(events);
      setState(() {
        _relationshipStartDate = parsed.$1;
        _nextAnniversary = parsed.$2;
        _anniversariesStatus = _HomeSectionStatus.ready;
      });
      perfMark(
        'home.anniversaries.done '
        '${DateTime.now().difference(started).inMilliseconds}ms',
      );
      unawaited(_persistSnapshot(spaceId));
    } on HomeRequestTimeout catch (error) {
      debugPrint('[Home] anniversaries timed out: $error');
      perfMark('home.anniversaries.timeout');
      if (mounted && requestId == _anniversariesRequestId) {
        setState(() => _anniversariesStatus = _HomeSectionStatus.failed);
      }
    } catch (error) {
      debugPrint('[Home] anniversaries failed: $error');
      perfMark('home.anniversaries.failed');
      if (mounted && requestId == _anniversariesRequestId) {
        setState(() => _anniversariesStatus = _HomeSectionStatus.failed);
      }
    } finally {
      if (requestId == _anniversariesRequestId) _anniversariesInFlight = false;
    }
  }

  void _retryAnniversaries() {
    final spaceId = _controller?.currentSpaceId;
    if (spaceId == null) return;
    unawaited(_loadAnniversariesSection(spaceId));
  }

  Future<void> _loadRecentSection(String spaceId) async {
    if (_recentInFlight) return;
    _recentInFlight = true;
    final requestId = ++_recentRequestId;
    if (mounted && _recentNote == null && _recentPlan == null) {
      setState(() => _recentStatus = _HomeSectionStatus.loading);
    }
    final started = DateTime.now();
    try {
      final responses = await Future.wait<List<Map<String, dynamic>>>([
        _dataSource.fetchRecentNotes(spaceId),
        _dataSource.fetchRecentPlans(spaceId),
      ]);
      if (!mounted ||
          requestId != _recentRequestId ||
          spaceId != _controller?.currentSpaceId) {
        return;
      }
      final notes = responses[0];
      final plans = responses[1];
      final latestImagePath = _firstImagePath(notes);
      final latestImageUrl = latestImagePath == null
          ? null
          : await _dataSource.signNoteImage(latestImagePath);
      if (!mounted ||
          requestId != _recentRequestId ||
          spaceId != _controller?.currentSpaceId) {
        return;
      }
      final strings = AppStrings.of(context);
      setState(() {
        _recentNote = notes.isEmpty
            ? null
            : _RecentEntry(
                title: _noteTitle(notes.first, strings.homeImageNotePreview),
                dateLabel: _formatEntryDate(notes.first['authored_at']),
                icon: Icons.edit_note_rounded,
                accent: AppTheme.roseDeep,
                imageUrl: latestImageUrl,
              );
        _recentPlan = plans.isEmpty
            ? null
            : _RecentEntry(
                title: _planTitle(plans.first),
                dateLabel: _formatEntryDate(plans.first['created_at']),
                icon: Icons.event_note_rounded,
                accent: AppTheme.wine,
              );
        _recentStatus = _HomeSectionStatus.ready;
      });
      perfMark(
        'home.recent.done '
        '${DateTime.now().difference(started).inMilliseconds}ms',
      );
      unawaited(_persistSnapshot(spaceId));
    } catch (error) {
      debugPrint('[Home] recent content failed: $error');
      perfMark('home.recent.failed');
      if (mounted && requestId == _recentRequestId) {
        setState(() => _recentStatus = _HomeSectionStatus.failed);
      }
    } finally {
      if (requestId == _recentRequestId) _recentInFlight = false;
    }
  }

  Future<void> _loadPartnerActivitySection(
    String spaceId,
    AppController controller,
  ) async {
    final selfId = controller.selfProfileId;
    if (!controller.hasActiveCoupleSpace ||
        controller.memberCount < 2 ||
        selfId == null) {
      if (mounted) setState(() => _partnerActivity = const []);
      return;
    }
    if (_activityInFlight) return;
    final lastActivityLoad = _lastActivityLoadAt;
    if (lastActivityLoad != null &&
        DateTime.now().difference(lastActivityLoad) <
            const Duration(seconds: 45)) {
      // The 20s timer must not stack requests while a slow network drains the
      // battery; one real refresh per 45s is enough for "partner did something".
      return;
    }
    _activityInFlight = true;
    _lastActivityLoadAt = DateTime.now();
    final requestId = ++_activityRequestId;
    final started = DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _partnerActivitySeenKey(spaceId);
      var seenAt = decodePartnerActivityTimestamp(prefs.getString(key));
      if (seenAt == null) {
        seenAt = DateTime.now().toUtc();
        await prefs.setString(key, encodePartnerActivityTimestamp(seenAt));
        if (mounted) setState(() => _partnerActivity = const []);
        return;
      }
      final responses = await Future.wait<List<Map<String, dynamic>>>([
        _dataSource.fetchPartnerPlans(
          spaceId: spaceId,
          selfProfileId: selfId,
          since: seenAt,
        ),
        _dataSource.fetchPartnerNotes(
          spaceId: spaceId,
          selfProfileId: selfId,
          since: seenAt,
        ),
      ]);
      var comments = <Map<String, dynamic>>[];
      try {
        comments = await _dataSource.fetchPartnerComments(
          spaceId: spaceId,
          selfProfileId: selfId,
          since: seenAt,
        );
      } catch (error) {
        // Older deployments without the comments migration still keep plans
        // and notes reminders working.
        debugPrint('[Home] partner comment activity failed: $error');
      }
      if (!mounted ||
          requestId != _activityRequestId ||
          spaceId != _controller?.currentSpaceId) {
        return;
      }
      final strings = AppStrings.of(context);
      final items = parsePartnerActivity(
        plans: responses[0],
        notes: responses[1],
        comments: comments,
        isChinese: strings.isChinese,
      );
      if (mounted) {
        setState(() {
          _partnerActivity = items;
        });
      }
      perfMark(
        'home.activity.done '
        '${DateTime.now().difference(started).inMilliseconds}ms',
      );
    } catch (error) {
      debugPrint('[Home] partner activity failed: $error');
      perfMark('home.activity.failed');
      if (mounted) {
        setState(() {
          _partnerActivity = const [];
        });
      }
    } finally {
      if (requestId == _activityRequestId) _activityInFlight = false;
    }
  }

  static String _signatureOf(AppController controller) {
    return '${controller.supabaseReady}|${controller.currentSpaceId}|'
        '${controller.memberCount}|${controller.partnerDisplayName}';
  }

  String _pickQuote(List<String> quotes, {String? excluding}) {
    final pool = quotes.where((quote) => quote != excluding).toList();
    final candidates = pool.isEmpty ? quotes : pool;
    return candidates[Random().nextInt(candidates.length)];
  }

  (DateTime?, _AnniversaryCountdown?) _parseAnniversaries(
    List<Map<String, dynamic>> events,
  ) {
    final now = DateTime.now();
    final today = shanghaiCalendarDay(now);
    _AnniversaryCountdown? nearest;
    DateTime? relationshipStart;

    for (final event in events) {
      final rawDate = event['date'];
      final date = rawDate is String ? DateTime.tryParse(rawDate) : null;
      if (date == null) continue;

      final type = event['type'] as String? ?? '';
      final title = (event['title'] as String?)?.trim();
      if (type == 'relationship_start') {
        relationshipStart = date;
      }

      final next = nextAnniversaryDate(now, date);
      final daysUntil = shanghaiCalendarDay(next).difference(today).inDays;
      final candidate = _AnniversaryCountdown(
        title: title == null || title.isEmpty ? type : title,
        daysUntil: daysUntil,
        date: next,
      );
      if (nearest == null || candidate.daysUntil < nearest.daysUntil) {
        nearest = candidate;
      }
    }

    return (relationshipStart, nearest);
  }

  String _partnerActivitySeenKey(String spaceId) =>
      'partner_activity_seen_$spaceId';

  Future<void> _markPartnerActivitySeen(String spaceId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _partnerActivitySeenKey(spaceId),
        encodePartnerActivityTimestamp(DateTime.now().toUtc()),
      );
    } catch (error) {
      debugPrint('[Home] save partner activity seen failed: $error');
    }
    if (mounted) setState(() => _partnerActivity = const []);
  }

  Future<void> _openPartnerActivity() async {
    final controller = _controller ?? AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    if (spaceId != null) {
      await _markPartnerActivitySeen(spaceId);
    }
    if (mounted) widget.onOpenPlansNotes();
  }

  static String _noteTitle(Map<String, dynamic> row, String imageNoteFallback) {
    final body = (row['body'] as String?)?.trim() ?? '';
    if (body.isNotEmpty) {
      for (final line in body.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isNotEmpty) return trimmed;
      }
    }
    final paths = row['image_paths'];
    if (paths is List && paths.isNotEmpty) return imageNoteFallback;
    return '—';
  }

  static String? _firstImagePath(Iterable<Map<String, dynamic>> notes) {
    for (final note in notes) {
      final paths = note['image_paths'];
      if (paths is List && paths.isNotEmpty && paths.first is String) {
        return paths.first as String;
      }
    }
    return null;
  }

  static String _planTitle(Map<String, dynamic> row) {
    final title = (row['title'] as String?)?.trim();
    if (title == null || title.isEmpty) return '—';
    return title;
  }

  static String _formatEntryDate(Object? value) {
    final parsed = value is String ? DateTime.tryParse(value) : null;
    if (parsed == null) return '';
    final month = parsed.month.toString().padLeft(2, '0');
    final day = parsed.day.toString().padLeft(2, '0');
    return '$month.$day';
  }

  Future<void> _onRefresh() async {
    await _controller?.refreshAllData();
    await _controller?.refreshNotificationUnreadCount();
    await _lightInteractions?.refresh();
    await _refreshHomeSections(force: true);
  }

  /// A paired space manages its cover as a shared album. A solo user still gets
  /// the single local-preview cover until they invite their partner.
  Future<void> _manageCover() async {
    if (_coverProcessing) return;
    final controller = _controller ?? AppScope.read(context);
    if (controller.coverAlbum.attachedSpaceId != null) {
      await _openAlbumSheet(controller.coverAlbum);
      return;
    }
    await _manageSoloCover(controller);
  }

  Future<void> _openAlbumSheet(CoverAlbumController album) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: CoverAlbumSheet(
            album: album,
            onPickPhotos: () => _pickCovers(album),
          ),
        ),
      ),
    );
  }

  Future<List<CoverPhotoDraft>> _pickCovers(CoverAlbumController album) async {
    final crops = await pickAndCropCovers(context, limit: album.remainingSlots);
    return [
      for (final bytes in crops)
        CoverPhotoDraft(bytes: bytes, type: CoverImageType.png),
    ];
  }

  Future<void> _manageSoloCover(AppController controller) async {
    final strings = AppStrings.of(context);
    final owner = _coverOwnerSignature;
    final hasBytes = controller.homeCoverBytes != null;
    final canRetry = controller.homeCoverCanRetry;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                strings.coverTitle,
                style: const TextStyle(fontSize: 18),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(strings.coverSelect),
              subtitle: Text(strings.coverSelectHint),
              onTap: () => Navigator.pop(sheetContext, 'pick'),
            ),
            if (canRetry)
              ListTile(
                leading: const Icon(Icons.sync_problem_rounded),
                title: Text(strings.coverRetry),
                onTap: () => Navigator.pop(sheetContext, 'retry'),
              ),
            if (hasBytes) ...[
              ListTile(
                leading: const Icon(Icons.fullscreen_rounded),
                title: Text(strings.coverPreview),
                onTap: () => Navigator.pop(sheetContext, 'view'),
              ),
              ListTile(
                leading: const Icon(Icons.remove_circle_outline),
                title: Text(strings.coverRemove),
                onTap: () => Navigator.pop(sheetContext, 'remove'),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!mounted) return;

    void showError(HomeCoverErrorKind kind) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.coverErrorLabel(kind))));
    }

    switch (action) {
      case 'remove':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(strings.coverRemove),
            content: Text(strings.coverRemoveConfirm),
            actions: [
              ShuoButton(
                variant: ShuoButtonVariant.ghost,
                onPressed: () => Navigator.pop(dialogContext, false),
                label: MaterialLocalizations.of(context).cancelButtonLabel,
              ),
              ShuoButton(
                variant: ShuoButtonVariant.primary,
                onPressed: () => Navigator.pop(dialogContext, true),
                label: strings.coverRemove,
              ),
            ],
          ),
        );
        if (confirmed == true) {
          final error = await controller.clearHomeCover();
          if (mounted && error != null) showError(error);
        }
      case 'view':
        final bytes = controller.homeCoverBytes;
        if (bytes == null) return;
        final shared = controller.homeCoverIsShared;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => Dialog(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    cacheWidth: decodePixels(
                      context,
                      MediaQuery.sizeOf(context).width,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    shared
                        ? strings.coverSharedNotice
                        : strings.coverLocalNotice,
                  ),
                ),
              ],
            ),
          ),
        );
      case 'retry':
        final error = await controller.retryHomeCover();
        if (mounted && error != null) showError(error);
      case 'pick':
        setState(() => _coverProcessing = true);
        try {
          final cropped = await pickAndCropCover(context);
          if (!mounted || cropped == null || owner != _coverOwnerSignature) {
            return;
          }
          final error = await controller.publishHomeCover(cropped);
          if (mounted && error != null) showError(error);
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(strings.coverFailed)));
          }
        } finally {
          if (mounted) setState(() => _coverProcessing = false);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final dateLabel = _formatHeaderDate(now);
    final partnerName = _normalizeName(controller.partnerDisplayName);
    final isPaired = controller.memberCount >= 2 && partnerName != null;
    final startDate = _relationshipStartDate;
    final daysTogether = startDate == null
        ? null
        : DateTime.now().difference(startDate).inDays + 1;
    final daysLoading =
        controller.supabaseReady &&
        controller.hasActiveCoupleSpace &&
        _relationshipStartDate == null &&
        (_anniversariesStatus == _HomeSectionStatus.idle ||
            _anniversariesStatus == _HomeSectionStatus.loading);
    final anniversariesFailed =
        _anniversariesStatus == _HomeSectionStatus.failed;
    // The skeleton only animates while a real request is in flight for a live
    // space. Without a ready client nothing will ever resolve, so showing the
    // shimmer would animate forever and strand the page.
    final recentLoading =
        controller.supabaseReady &&
        controller.hasActiveCoupleSpace &&
        (_recentStatus == _HomeSectionStatus.idle ||
            _recentStatus == _HomeSectionStatus.loading);
    if (!_firstFrameMarked) {
      _firstFrameMarked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) perfMark('home.first_frame');
      });
    }
    return Stack(
      children: [
        Positioned.fill(
          child: DreamySceneBackdrop(
            scene: DreamyScene.sunsetMeadow,
            motionEnabled: controller.petalAnimationEnabled,
          ),
        ),
        Positioned.fill(
          child: AmbientEffectOverlay(
            config: AmbientPreset.home,
            enabled: controller.petalAnimationEnabled,
          ),
        ),
        RefreshIndicator(
          onRefresh: _onRefresh,
          color: AppTheme.roseDeep,
          backgroundColor: isDark ? AppTheme.nightSurface : AppTheme.paper,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding = constraints.maxWidth > 760
                  ? (constraints.maxWidth - 760) / 2 + 20
                  : 20.0;
              return ListView(
                controller: _homeScrollController,
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  14,
                  horizontalPadding,
                  112,
                ),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _HomeHeader(
                    dateLabel: dateLabel,
                    selfName: _normalizeName(controller.displayName),
                    partnerName: partnerName,
                    isPaired: isPaired,
                    strings: strings,
                    isDark: isDark,
                    onOpenUs: widget.onOpenUs,
                    onOpenNotifications: widget.onOpenNotifications,
                    unreadCount: controller.notificationUnreadCount,
                  ),
                  if (_partnerActivity.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _PartnerActivityBanner(
                      items: _partnerActivity,
                      strings: strings,
                      onTap: _openPartnerActivity,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _HomeHero(
                    album: controller.coverAlbum,
                    imageBytes: controller.homeCoverBytes,
                    coverProcessing: _coverProcessing,
                    coverBusy: controller.homeCoverBusy,
                    coverStatus: controller.homeCoverStatus,
                    coverShowsCached: controller.homeCoverShowsCachedBytes,
                    onRetryCover: () => controller.retryHomeCover(),
                    onManageCover: _manageCover,
                    onSetDate: widget.onOpenUs,
                    isPaired: isPaired,
                    selfName: _normalizeName(controller.displayName),
                    partnerName: partnerName,
                    daysTogether: daysTogether,
                    relationshipStartDate: startDate,
                    daysLoading: daysLoading,
                    daysFailed: anniversariesFailed,
                    onRetryDays: _retryAnniversaries,
                    strings: strings,
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppTheme.nightElevated
                            : AppTheme.paper.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusFull,
                        ),
                        border: Border.all(
                          color: isDark
                              ? AppTheme.nightBorder
                              : AppTheme.blush.withValues(alpha: 0.48),
                          width: 0.8,
                        ),
                        boxShadow: isDark ? null : AppTheme.shadowCardLight,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              _normalizeName(controller.displayName) ??
                                  strings.selfFallbackName,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                height: 1.2,
                                color: isDark
                                    ? AppTheme.warmWhite90
                                    : AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(
                              Icons.favorite_rounded,
                              size: 11,
                              color: AppTheme.rose,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              partnerName ?? strings.homeHeroWaitingForPartner,
                              key: controller.localCoverBytes == null
                                  ? ValueKey(
                                      partnerName == null
                                          ? 'home-hero-waiting'
                                          : 'home-hero-partner-name',
                                    )
                                  : const ValueKey('home-couple-signature'),
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                height: 1.2,
                                color: isDark
                                    ? AppTheme.warmWhite90
                                    : AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // A cover restored from cache means the partner is already
                  // there; an offline cold start just could not load the list.
                  if (!isPaired && !controller.homeCoverShowsCachedBytes) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ShuoPressable(
                        key: const ValueKey('home-hero-invite'),
                        onTap: widget.onOpenUs,
                        semanticLabel: strings.inviteInvitePartnerTitle,
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusFull,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppTheme.darkBlush
                                : AppTheme.blushMist,
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusFull,
                            ),
                            border: Border.all(
                              color: isDark
                                  ? AppTheme.rose.withValues(alpha: 0.4)
                                  : AppTheme.blush.withValues(alpha: 0.62),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                                color: isDark
                                    ? AppTheme.goldSoft
                                    : AppTheme.roseDeep,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                strings.inviteInvitePartnerTitle,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: isDark
                                      ? AppTheme.warmWhite90
                                      : AppTheme.roseInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 10),
                  _QuickActions(
                    strings: strings,
                    onWriteNote: widget.onWriteNote,
                    onCreatePlan: widget.onCreatePlan,
                    onOpenPlansNotes: widget.onOpenPlansNotes,
                    onOpenCalendar: widget.onOpenCalendar,
                  ),
                  if (isPaired && _lightInteractions != null) ...[
                    const SizedBox(height: 8),
                    TodayTogetherCard(
                      controller: _lightInteractions!,
                      strings: strings,
                      isDark: isDark,
                      coupleSpaceId: controller.currentSpaceId,
                      selfProfileId: controller.selfProfileId,
                      selfDisplayName: controller.displayName,
                      partnerDisplayName: controller.partnerDisplayName,
                      hideHeader: true,
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (daysLoading)
                    const _HomeLoadingBlock(height: 64)
                  else if (anniversariesFailed)
                    JournalStateView.error(
                      compact: true,
                      title: strings.networkCheckConnectionError,
                      retryLabel: strings.authRetryLabel,
                      onRetry: _retryAnniversaries,
                    )
                  else if (_nextAnniversary != null)
                    ShuoPressable(
                      onTap: widget.onOpenCalendar,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      semanticLabel: strings.homeNextDateLabel,
                      child: _NextDateCard(
                        anniversary: _nextAnniversary!,
                        strings: strings,
                      ),
                    )
                  else
                    ShuoPressable(
                      onTap: widget.onOpenCalendar,
                      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
                      semanticLabel: strings.homeNextDateLabel,
                      child: PageSurfaceCard(
                        variant: PageSurfaceVariant.secondary,
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? AppTheme.darkBlush
                                    : AppTheme.blushMist,
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.white,
                                  width: 0.8,
                                ),
                              ),
                              child: Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                                color: isDark
                                    ? AppTheme.goldSoft
                                    : AppTheme.roseDeep,
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                strings.nextDateEmpty,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.displaySerif.copyWith(
                                  fontSize: 17,
                                  height: 1.2,
                                  color: isDark
                                      ? AppTheme.warmWhite90
                                      : AppTheme.ink,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.subtitleInk,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  _RecentSection(
                    strings: strings,
                    note: _recentNote,
                    plan: _recentPlan,
                    loading: recentLoading,
                    onOpenAll: widget.onOpenPlansNotes,
                  ),
                  const SizedBox(height: 32),
                  _DailyQuoteCard(
                    quote: _dailyQuote ?? _quote ?? '',
                    dateLabel: dateLabel,
                    strings: strings,
                  ),
                  const SizedBox(height: 40),
                  _BrandFooter(strings: strings),
                ],
              );
            },
          ),
        ),
        // Compact, non-scrolling signature anchor that fades in once the
        // cover scrolls out of view. It is only built while visible and only
        // when a partner actually exists, so the brand signature stays a
        // single element in the tree at any scroll position.
        if (_showStickySignature && partnerName != null)
          Positioned(
            top: 6,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: tokens.durationBase,
                curve: tokens.curveEntrance,
                builder: (context, value, child) =>
                    Opacity(opacity: value, child: child),
                child: Center(
                  child: _HomeStickySignature(
                    selfName:
                        _normalizeName(controller.displayName) ??
                        strings.selfFallbackName,
                    partnerName: partnerName,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static String _formatHeaderDate(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}.$month.$day';
  }

  static String? _normalizeName(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    return normalized;
  }
}

// ─── Header ───────────────────────────────────────────────────────────

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.dateLabel,
    required this.selfName,
    required this.partnerName,
    required this.isPaired,
    required this.strings,
    required this.isDark,
    required this.onOpenUs,
    this.onOpenNotifications,
    this.unreadCount = 0,
  });

  final String dateLabel;
  final String? selfName;
  final String? partnerName;
  final bool isPaired;
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onOpenUs;
  final VoidCallback? onOpenNotifications;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = isDark ? AppTheme.warmWhite90 : AppTheme.ink;
    final muted = isDark ? AppTheme.warmWhite60 : AppTheme.subtitleInk;

    return Padding(
      key: const ValueKey('home-header'),
      padding: const EdgeInsets.only(top: 0, bottom: 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? AppTheme.goldSoft.withValues(alpha: 0.16)
                            : AppTheme.blushMist,
                      ),
                      child: Icon(
                        Icons.nightlight_round,
                        size: 17,
                        color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$dateLabel · ${strings.spaceSection}',
                            style: AppTheme.labelOverline.copyWith(
                              fontSize: 9,
                              letterSpacing: 1.2,
                              color: isDark
                                  ? AppTheme.goldSoft
                                  : AppTheme.roseDeep,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            strings.brandName,
                            style: AppTheme.displaySerif.copyWith(
                              fontSize: 25,
                              height: 1.04,
                              letterSpacing: 0.4,
                              color: ink,
                            ),
                          ),
                          Text(
                            'Between Us',
                            style: TextStyle(
                              fontFamily: AppTheme.serifFamily,
                              fontFamilyFallback: AppTheme.serifFallback,
                              fontSize: 8.6,
                              height: 1.25,
                              letterSpacing: 2.2,
                              fontStyle: FontStyle.italic,
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  strings.brandSlogan,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.45,
                    letterSpacing: 0.1,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (onOpenNotifications != null) ...[
            _HomeNotificationBell(
              count: unreadCount,
              isDark: isDark,
              strings: strings,
              onTap: onOpenNotifications!,
            ),
            const SizedBox(width: 4),
          ],
          // The cluster is a pair of initials plus an ampersand; announcing
          // those glyphs adds nothing to "去我们", so the children are dropped.
          Semantics(
            button: true,
            label: strings.goUsLabel,
            excludeSemantics: true,
            onTap: onOpenUs,
            child: GestureDetector(
              key: const ValueKey('home-header-pair'),
              behavior: HitTestBehavior.opaque,
              onTap: onOpenUs,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: SizedBox(
                  width: 74,
                  height: 46,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        top: 3,
                        child: _InitialAvatar(
                          initial: _initialOf(
                            selfName,
                            strings.selfFallbackName,
                          ),
                          isSelf: true,
                          isDark: isDark,
                        ),
                      ),
                      Positioned(
                        left: 29,
                        top: 3,
                        child: _InitialAvatar(
                          initial: isPaired
                              ? _initialOf(
                                  partnerName,
                                  strings.partnerFallbackName,
                                )
                              : '+',
                          isSelf: false,
                          isDark: isDark,
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark ? AppTheme.goldSoft : AppTheme.rose,
                            border: Border.all(
                              color: isDark
                                  ? AppTheme.deepNight
                                  : AppTheme.cream,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            '&',
                            style: TextStyle(
                              fontFamily: AppTheme.serifFamily,
                              fontFamilyFallback: AppTheme.serifFallback,
                              fontSize: 8,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppTheme.deepNight
                                  : AppTheme.warmWhite,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _initialOf(String? name, String fallback) =>
      displayInitial(name, fallback: fallback);
}

class _HomeNotificationBell extends StatelessWidget {
  const _HomeNotificationBell({
    required this.count,
    required this.isDark,
    required this.strings,
    required this.onTap,
  });

  final int count;
  final bool isDark;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = count > 99 ? '99+' : '$count';
    // The badge is drawn as text inside the button; the count already lives in
    // the label, so the digit must not be announced a second time.
    return Semantics(
      button: true,
      label: count > 0
          ? '${strings.notificationsTitle}，$count'
          : strings.notificationsTitle,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: const ValueKey('home-notifications-bell'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 4, right: 2),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 7,
                  top: 7,
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : AppTheme.warmWhite.withValues(alpha: 0.68),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.13)
                            : AppTheme.blush.withValues(alpha: 0.42),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 18,
                      color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                    ),
                  ),
                ),
                if (count > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(count),
                      tween: Tween(begin: 0.72, end: 1),
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) =>
                          Transform.scale(scale: value, child: child),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 16),
                        height: 16,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppTheme.roseDeep,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSm,
                          ),
                          border: Border.all(
                            color: isDark ? AppTheme.deepNight : AppTheme.cream,
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          badge,
                          style: const TextStyle(
                            fontSize: 8.5,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.warmWhite,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PartnerActivityBanner extends StatelessWidget {
  const _PartnerActivityBanner({
    required this.items,
    required this.strings,
    required this.onTap,
  });

  final List<PartnerActivityItem> items;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return ShuoPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      semanticLabel: strings.homePartnerActivityLabel,
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.nightElevated : AppTheme.paper,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : AppTheme.blush.withValues(alpha: 0.55),
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? AppTheme.rose.withValues(alpha: 0.22)
                    : AppTheme.blushMist.withValues(alpha: 0.8),
              ),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 19,
                color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.partnerActivityTitle(items.length),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    items.first.preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              strings.partnerActivityHint,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
            ),
          ],
        ),
      ),
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({
    required this.initial,
    required this.isSelf,
    required this.isDark,
  });

  final String initial;
  final bool isSelf;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final background = isSelf
        ? (isDark ? AppTheme.darkBlush : AppTheme.rose)
        : (isDark ? AppTheme.nightMuted : AppTheme.blushMist);
    final foreground = isSelf
        ? (isDark ? AppTheme.warmWhite90 : AppTheme.warmWhite)
        : (isDark ? AppTheme.warmWhite90 : AppTheme.roseInk);

    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        border: Border.all(
          color: isDark ? AppTheme.deepNight : AppTheme.cream,
          width: 2,
        ),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: AppTheme.serifFamily,
          fontFamilyFallback: AppTheme.serifFallback,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

// ─── Hero card ────────────────────────────────────────────────────────

DateTime nextAnniversaryDate(DateTime now, DateTime anniversaryDate) {
  final today = DateTime(now.year, now.month, now.day);
  final upcoming = DateTime(
    today.year,
    anniversaryDate.month,
    anniversaryDate.day,
  );
  if (upcoming.isBefore(today)) {
    return DateTime(today.year + 1, anniversaryDate.month, anniversaryDate.day);
  }
  return upcoming;
}

class _AnniversaryCountdown {
  const _AnniversaryCountdown({
    required this.title,
    required this.daysUntil,
    required this.date,
  });

  final String title;
  final int daysUntil;
  final DateTime date;
}

class _RecentEntry {
  const _RecentEntry({
    required this.title,
    required this.dateLabel,
    required this.icon,
    required this.accent,
    this.imageUrl,
  });

  final String title;
  final String dateLabel;
  final IconData icon;
  final Color accent;
  final String? imageUrl;
}

class _CoverStatusBadge extends StatelessWidget {
  const _CoverStatusBadge({
    required this.status,
    required this.showsCached,
    required this.strings,
    required this.onRetry,
  });

  final HomeCoverStatus status;
  final bool showsCached;
  final AppStrings strings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final label = strings.coverStatusLabel(status, showsCached: showsCached);
    if (label.isEmpty) return const SizedBox.shrink();
    final isFailed = status == HomeCoverStatus.failed;
    final isBusy =
        status == HomeCoverStatus.uploading ||
        status == HomeCoverStatus.syncing;
    final icon = switch (status) {
      HomeCoverStatus.failed =>
        showsCached ? Icons.cloud_off_rounded : Icons.sync_problem_rounded,
      HomeCoverStatus.localPreview => Icons.photo_outlined,
      _ => Icons.cloud_done_outlined,
    };
    final badge = Container(
      key: const ValueKey('home-cover-status'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: isFailed ? 0.42 : 0.26),
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 0.7,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isBusy)
            const SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                strokeWidth: 1.3,
                color: Colors.white,
              ),
            )
          else
            Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              letterSpacing: 0.6,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
    if (!isFailed) return badge;
    return GestureDetector(onTap: onRetry, child: badge);
  }
}

class _MonogramWatermark extends StatelessWidget {
  const _MonogramWatermark({
    required this.selfInitial,
    required this.partnerInitial,
    required this.isDark,
  });

  final String selfInitial;
  final String partnerInitial;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final color = (isDark ? AppTheme.goldSoft : AppTheme.roseDeep).withValues(
      alpha: isDark ? 0.22 : 0.16,
    );
    final style = TextStyle(
      fontFamily: AppTheme.serifFamily,
      fontFamilyFallback: AppTheme.serifFallback,
      fontSize: 34,
      height: 1,
      fontWeight: FontWeight.w600,
      color: color,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(selfInitial, style: style),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Text('×', style: style.copyWith(fontSize: 20)),
        ),
        Text(partnerInitial, style: style),
      ],
    );
  }
}

class _HomeHero extends StatelessWidget {
  /// Height of the shared-photo frame. Kept compact so the question card and
  /// quick actions can reach the first screen on a 360×640 logical viewport.
  static const double _photoHeight = 184;

  const _HomeHero({
    required this.album,
    required this.imageBytes,
    required this.coverProcessing,
    required this.coverBusy,
    required this.coverStatus,
    required this.coverShowsCached,
    required this.onRetryCover,
    required this.onManageCover,
    required this.onSetDate,
    required this.isPaired,
    required this.selfName,
    required this.partnerName,
    required this.daysTogether,
    required this.relationshipStartDate,
    required this.daysLoading,
    required this.daysFailed,
    required this.onRetryDays,
    required this.strings,
  });

  final CoverAlbumController album;
  final Uint8List? imageBytes;
  final bool coverProcessing;
  final bool coverBusy;
  final HomeCoverStatus coverStatus;
  final bool coverShowsCached;
  final VoidCallback onRetryCover;
  final VoidCallback onManageCover;
  final VoidCallback onSetDate;
  final bool isPaired;
  final String? selfName;
  final String? partnerName;
  final int? daysTogether;
  final DateTime? relationshipStartDate;
  final bool daysLoading;
  final bool daysFailed;
  final VoidCallback onRetryDays;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: album,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final firstAlbumPhoto = album.photos.isNotEmpty ? album.photos.first : null;
    final albumHasPhotos =
        firstAlbumPhoto != null && album.photoBytes(firstAlbumPhoto.id) != null;
    final hasPhoto = albumHasPhotos || imageBytes != null;
    final inkColor = hasPhoto || isDark ? AppTheme.warmWhite90 : AppTheme.ink;

    final showDaysCard = isPaired && daysTogether != null;

    final paperBackdrop = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? [
                ShuoAccents.heroShadeTop.withValues(alpha: 0.82),
                ShuoAccents.heroShadeMid.withValues(alpha: 0.78),
                ShuoAccents.heroShadeBottom.withValues(alpha: 0.86),
              ]
            : [
                AppTheme.blushMist.withValues(alpha: 0.96),
                AppTheme.creamDark.withValues(alpha: 0.94),
                AppTheme.paper.withValues(alpha: 0.98),
              ],
        stops: const [0, 0.55, 1],
      ),
    );

    // Without a real photo the cover is set as typography: the pair's names
    // carry the card and their initials sit behind them as a paper watermark.
    final paperCover = Container(
      key: const ValueKey('home-cover-empty'),
      height: _photoHeight,
      decoration: paperBackdrop,
      padding: EdgeInsets.fromLTRB(20, 18, 20, showDaysCard ? 44 : 20),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -10,
            bottom: -16,
            child: BotanicalSprig(
              size: 124,
              opacity: isDark ? 0.2 : 0.26,
              flip: true,
            ),
          ),
          if (isPaired)
            Positioned(
              right: 16,
              top: 10,
              child: _MonogramWatermark(
                selfInitial: _HomeHeader._initialOf(
                  selfName,
                  strings.selfFallbackName,
                ),
                partnerInitial: _HomeHeader._initialOf(
                  partnerName,
                  strings.partnerFallbackName,
                ),
                isDark: isDark,
              ),
            ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 34,
                  color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                ),
                const SizedBox(height: 10),
                Text(
                  strings.coverEmptyTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  strings.coverEmptyHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SHUO & YUE  /  OUR STORY',
                style: AppTheme.labelOverline.copyWith(
                  color: isDark ? AppTheme.goldSoft : AppTheme.roseInk,
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (!hasPhoto) {
      final cover = ShuoPressable(
        onTap: onManageCover,
        semanticLabel: strings.coverChange,
        borderRadius: BorderRadius.circular(AppTheme.radius2xl),
        child: paperCover,
      );
      return _overlapDays(
        hero: _polaroid(
          context,
          coverProcessing
              ? Stack(
                  children: [
                    cover,
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.18),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: isDark
                                ? AppTheme.goldSoft
                                : AppTheme.roseDeep,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : cover,
        ),
        showDaysCard: showDaysCard,
        daysTogether: daysTogether,
        startDate: relationshipStartDate,
        daysLoading: daysLoading,
        daysFailed: daysFailed,
        onRetryDays: onRetryDays,
        strings: strings,
      );
    }

    final hero = ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      child: SizedBox(
        height: _photoHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(decoration: paperBackdrop),
            // The shared album rotates inside the same hero frame. Couples
            // whose cover predates the album keep showing that single photo.
            if (albumHasPhotos)
              CoverCarousel(
                album: album,
                strings: strings,
                height: _photoHeight,
                showArrows: true,
                onPhotoTap: onManageCover,
              )
            else
              Image.memory(
                imageBytes!,
                fit: BoxFit.cover,
                // One axis only: a hero-sized decode keeps the photo's aspect
                // ratio, so the 250dp frame crops instead of stretching.
                cacheWidth: decodePixels(
                  context,
                  MediaQuery.sizeOf(context).width,
                ),
                errorBuilder: (context, error, stackTrace) => ColoredBox(
                  color: isDark ? AppTheme.nightSurface : AppTheme.blushMist,
                  child: Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      size: 34,
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.roseInk,
                    ),
                  ),
                ),
              ),
            // Sits above the carousel for text legibility. IgnorePointer is
            // required: a DecoratedBox hit-tests true inside its paint bounds,
            // so an unprotected overlay silently ate every carousel swipe.
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.24),
                      Colors.black.withValues(alpha: 0.02),
                      AppTheme.ink.withValues(alpha: 0.62),
                    ],
                    stops: const [0, 0.44, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              top: 10,
              child: _CoverStatusBadge(
                status: coverStatus,
                showsCached: coverShowsCached,
                strings: strings,
                onRetry: onRetryCover,
              ),
            ),
            Positioned(
              left: 12,
              top: 10,
              child: ShuoPressable(
                onTap: coverProcessing || coverBusy ? null : onManageCover,
                semanticLabel: albumHasPhotos
                    ? strings.coverAlbumManage
                    : strings.coverChange,
                minHeight: 32,
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius:
                        BorderRadius.circular(AppTheme.radiusFull),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.tune_rounded, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        albumHasPhotos
                            ? strings.coverAlbumManage
                            : strings.coverChange,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // A photo restored from cache proves the couple space exists, even
            // when an offline cold start could not load the member list yet.
            if (!isPaired && !coverShowsCached)
              Positioned(
                left: 20,
                right: 20,
                bottom: showDaysCard ? 52 : 22,
                child: Text(
                  strings.homeHeroWaitingForPartner,
                  key: const ValueKey('home-hero-waiting'),
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 22,
                    height: 1.25,
                    color: inkColor,
                  ),
                ),
              ),
            if (coverProcessing)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.35),
                  child: const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return _overlapDays(
      hero: _polaroid(context, hero),
      showDaysCard: showDaysCard,
      daysTogether: daysTogether,
      startDate: relationshipStartDate,
      daysLoading: daysLoading,
      daysFailed: daysFailed,
      onRetryDays: onRetryDays,
      strings: strings,
    );
  }

  Widget _polaroid(BuildContext context, Widget child) {
    final tokens = ShuoTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.radiusXl),
        boxShadow: tokens.elevation3,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.radiusXl),
        child: child,
      ),
    );
  }

  Widget _overlapDays({
    required Widget hero,
    required bool showDaysCard,
    required int? daysTogether,
    required DateTime? startDate,
    required bool daysLoading,
    required bool daysFailed,
    required VoidCallback onRetryDays,
    required AppStrings strings,
  }) {
    final days = daysLoading
        ? const _HomeLoadingBlock(height: 64)
        : daysFailed && !showDaysCard
        ? JournalStateView.error(
            compact: true,
            title: strings.networkCheckConnectionError,
            retryLabel: strings.authRetryLabel,
            onRetry: onRetryDays,
          )
        : showDaysCard
        ? _TogetherDaysCard(
            daysTogether: daysTogether!,
            startDate: startDate,
            strings: strings,
            compact: true,
          )
        : ShuoPressable(
            onTap: onSetDate,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            semanticLabel: strings.relationshipStartEmpty,
            child: _HomeDaysPrompt(label: strings.relationshipStartEmpty),
          );

    return SizedBox(
      height: _photoHeight + 44,
      child: Stack(
        children: [
          Positioned(top: 0, left: 0, right: 0, child: hero),
          Positioned(left: 12, right: 12, bottom: 0, child: days),
        ],
      ),
    );
  }
}


/// Floating couple signature shown above the content once the cover scrolls
/// away. Keeps the "who this space belongs to" anchor reachable at all times.
class _HomeStickySignature extends StatelessWidget {
  const _HomeStickySignature({
    required this.selfName,
    required this.partnerName,
    required this.isDark,
  });

  final String selfName;
  final String partnerName;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final textStyle = TextStyle(
      fontSize: 11,
      height: 1.2,
      letterSpacing: 0.2,
      fontWeight: FontWeight.w600,
      color: isDark ? tokens.onDark : tokens.inkSoft,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: isDark
            ? tokens.nightElevated.withValues(alpha: 0.94)
            : tokens.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: Border.all(
          color: isDark ? tokens.nightHairline : tokens.hairline,
          width: tokens.borderHairline,
        ),
        boxShadow: isDark ? tokens.elevation1 : tokens.elevation2,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 96),
            child: Text(
              selfName,
              overflow: TextOverflow.ellipsis,
              style: textStyle,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Icon(
              Icons.favorite_rounded,
              size: 10,
              color: isDark ? tokens.goldSoft : tokens.rose,
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 96),
            child: Text(
              partnerName,
              overflow: TextOverflow.ellipsis,
              style: textStyle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Branded prompt shown under the cover when the couple has not set a
/// relationship start date yet. Replaces the stock Material [Card]/[ListTile]
/// pair so the empty state keeps the paper-and-rose language of the page.
class _HomeDaysPrompt extends StatelessWidget {
  const _HomeDaysPrompt({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? tokens.nightElevated : tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(
          color: isDark ? tokens.nightHairline : tokens.hairline,
          width: tokens.borderDefault,
        ),
        boxShadow: isDark ? tokens.elevation1 : tokens.elevation2,
      ),
      child: Row(
        children: [
          Icon(
            Icons.favorite_border_rounded,
            size: tokens.iconSm,
            color: isDark ? tokens.goldSoft : tokens.roseInk,
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: tokens.typography.bodySmall.fontSize,
                color: isDark ? tokens.onDark : tokens.inkSoft,
              ),
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: tokens.iconSm,
            color: tokens.inkMute,
          ),
        ],
      ),
    );
  }
}

class _TogetherDaysCard extends StatelessWidget {
  const _TogetherDaysCard({
    required this.daysTogether,
    required this.startDate,
    required this.strings,
    this.compact = false,
  });

  final int daysTogether;
  final DateTime? startDate;
  final AppStrings strings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = ShuoTokens.of(context);
    final gradientStart = Color.lerp(
      tokens.ink,
      tokens.roseInk,
      0.34,
    )!.withValues(alpha: 0.86);
    final gradientEnd = Color.lerp(
      tokens.ink,
      tokens.wine,
      0.24,
    )!.withValues(alpha: 0.74);
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(14, 8, 14, 8)
          : const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradientStart, gradientEnd],
        ),
        borderRadius: BorderRadius.circular(tokens.radiusXl),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.20),
            blurRadius: 26,
            offset: const Offset(0, 12),
            spreadRadius: -14,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            strings.homeHeroDaysTogetherLabel,
            style: AppTheme.labelOverline.copyWith(
              fontSize: compact ? 8.5 : 10,
              letterSpacing: compact ? 1.8 : 2.4,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
          SizedBox(height: compact ? 2 : 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$daysTogether',
                key: const ValueKey('home-hero-days'),
                style: AppTheme.displaySerif.copyWith(
                  fontSize: compact ? 34 : 54,
                  height: 0.96,
                  letterSpacing: 0.8,
                  color: AppTheme.goldSoft,
                  shadows: [
                    Shadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: EdgeInsets.only(bottom: compact ? 3 : 7),
                child: Text(
                  strings.homeHeroDaysUnit,
                  style: TextStyle(
                    fontSize: compact ? 9 : 10,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 2,
                    color: Colors.white.withValues(alpha: 0.86),
                  ),
                ),
              ),
            ],
          ),
          if (startDate != null) ...[
            SizedBox(height: compact ? 2 : 5),
            Text(
              '${strings.homeSincePrefix} '
              '${_HomeScreenState._formatHeaderDate(startDate!)}',
              style: TextStyle(
                fontSize: compact ? 9 : 10.5,
                letterSpacing: 0.6,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Quick actions ────────────────────────────────────────────────────

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.strings,
    required this.onWriteNote,
    required this.onCreatePlan,
    required this.onOpenPlansNotes,
    required this.onOpenCalendar,
  });

  final AppStrings strings;
  final VoidCallback onWriteNote;
  final VoidCallback onCreatePlan;
  final VoidCallback onOpenPlansNotes;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    // Two columns, not four. A four-across row at 412dp shrinks every tile to
    // an icon-sized square, and the labels stop reading as actions; the 2x2
    // grid keeps the icon-plus-label pairing legible over the busy plate.
    Widget pair(Widget left, Widget right) {
      return Row(
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      );
    }

    return Column(
      children: [
        pair(
          _DreamyQuickTile(
            key: const ValueKey('home-quick-note'),
            icon: Icons.edit_note_rounded,
            label: strings.writeNoteLabel,
            onTap: onWriteNote,
          ),
          _DreamyQuickTile(
            key: const ValueKey('home-quick-plan'),
            icon: Icons.add_circle_outline_rounded,
            label: strings.createPlanLabel,
            onTap: onCreatePlan,
          ),
        ),
        const SizedBox(height: 10),
        pair(
          _DreamyQuickTile(
            key: const ValueKey('home-quick-calendar'),
            icon: Icons.calendar_month_outlined,
            label: strings.goCalendarLabel,
            onTap: onOpenCalendar,
          ),
          _DreamyQuickTile(
            key: const ValueKey('home-quick-plans'),
            icon: Icons.auto_stories_outlined,
            label: strings.plansNotesTab,
            onTap: onOpenPlansNotes,
          ),
        ),
      ],
    );
  }
}

class _DreamyQuickTile extends StatelessWidget {
  const _DreamyQuickTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = icon == Icons.calendar_month_outlined
        ? AppTheme.roseDeep
        : icon == Icons.favorite_border_rounded
        ? AppTheme.rose
        : AppTheme.wine;
    return ShuoInteractiveCard(
      onTap: onTap,
      semanticLabel: label,
      accent: accent,
      minHeight: 76,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: isDark ? 0.24 : 0.10),
            ),
            child: Icon(
              icon,
              size: 16,
              color: isDark ? AppTheme.goldSoft : accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 11,
              height: 1.15,
              fontWeight: FontWeight.w600,
              color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Next date ────────────────────────────────────────────────────────

class _NextDateCard extends StatelessWidget {
  const _NextDateCard({required this.anniversary, required this.strings});

  final _AnniversaryCountdown anniversary;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return PageSurfaceCard(
      key: const ValueKey('home-next-date'),
      variant: PageSurfaceVariant.secondary,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? AppTheme.darkBlush : AppTheme.blushMist,
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white,
                width: 0.8,
              ),
            ),
            child: Icon(
              Icons.card_giftcard_rounded,
              size: 18,
              color: isDark ? AppTheme.goldSoft : AppTheme.rose,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.nextDateSection,
                  style: AppTheme.labelOverline.copyWith(
                    fontSize: 10.5,
                    letterSpacing: 1.5,
                    color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  anniversary.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 19,
                    height: 1.2,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _HomeScreenState._formatHeaderDate(anniversary.date),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    letterSpacing: 0.5,
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${anniversary.daysUntil}',
                style: AppTheme.displaySerif.copyWith(
                  fontSize: 32,
                  height: 0.98,
                  letterSpacing: 0.1,
                  color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${strings.nextDateCountdownLabel} ${strings.homeDaysUnitShort}',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.4,
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Recent ───────────────────────────────────────────────────────────

class _RecentSection extends StatelessWidget {
  const _RecentSection({
    required this.strings,
    required this.note,
    required this.plan,
    required this.loading,
    required this.onOpenAll,
  });

  final AppStrings strings;
  final _RecentEntry? note;
  final _RecentEntry? plan;
  final bool loading;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEmpty = note == null && plan == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: PageSectionHeader(title: strings.homeRecentTitle)),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ShuoPressable(
                onTap: onOpenAll,
                semanticLabel: strings.viewAllLabel,
                minHeight: 48,
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.nightElevated.withValues(alpha: 0.86)
                        : AppTheme.paper.withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : AppTheme.blush.withValues(alpha: 0.52),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    strings.viewAllLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      letterSpacing: 0.4,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (loading)
          const _HomeLoadingBlock(height: 96)
        else
          PageSurfaceCard(
            padding: EdgeInsets.symmetric(
              horizontal: 18,
              vertical: isEmpty ? 22 : 6,
            ),
            child: isEmpty
                ? Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? AppTheme.nightMuted
                              : AppTheme.blushMist.withValues(alpha: 0.6),
                        ),
                        child: Icon(
                          Icons.local_florist_outlined,
                          size: 18,
                          color: isDark ? AppTheme.goldSoft : AppTheme.rose,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          strings.homeRecentEmpty,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.6,
                            color: isDark
                                ? AppTheme.warmWhite60
                                : AppTheme.brown,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      if (note != null)
                        _RecentRow(
                          key: const ValueKey('home-recent-note'),
                          entry: note!,
                          onTap: onOpenAll,
                        ),
                      if (note != null && plan != null)
                        const PageDivider(indent: 48),
                      if (plan != null)
                        _RecentRow(
                          key: const ValueKey('home-recent-plan'),
                          entry: plan!,
                          onTap: onOpenAll,
                        ),
                    ],
                  ),
          ),
      ],
    );
  }
}

class _HomeLoadingBlock extends StatelessWidget {
  const _HomeLoadingBlock({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(
          color: isDark ? AppTheme.nightBorder : AppTheme.hairline,
        ),
      ),
      child: SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({super.key, required this.entry, required this.onTap});

  final _RecentEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);

    return ShuoPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      semanticLabel: strings.homeRecentEntryLabel,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radiusMd + 2),
              child: SizedBox(
                width: 54,
                height: 54,
                child: entry.imageUrl != null
                    ? SignedStorageImage(
                        url: entry.imageUrl!,
                        // 54dp slot: decode one axis at 54dp so a 16:9 photo
                        // stays 16:9 and BoxFit.cover crops it.
                        spec: const StorageImageSpec(
                          role: StorageImageRole.thumbnail,
                          fit: BoxFit.cover,
                          decodePolicy: ImageDecodePolicy.fitWidth,
                        ),
                        placeholder: _RecentIcon(entry: entry, isDark: isDark),
                        errorBuilder: (_, _, _) =>
                            _RecentIcon(entry: entry, isDark: isDark),
                      )
                    : _RecentIcon(entry: entry, isDark: isDark),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displaySerif.copyWith(
                      fontSize: 15.5,
                      height: 1.35,
                      color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark ? AppTheme.goldSoft : AppTheme.rose,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        entry.dateLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          letterSpacing: 1.0,
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 11,
              color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentIcon extends StatelessWidget {
  const _RecentIcon({required this.entry, required this.isDark});

  final _RecentEntry entry;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: entry.accent.withValues(alpha: isDark ? 0.18 : 0.09),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd + 2),
      ),
      child: Center(
        child: Icon(
          entry.icon,
          size: 21,
          color: isDark ? AppTheme.goldSoft : entry.accent,
        ),
      ),
    );
  }
}

// ─── Daily quote ──────────────────────────────────────────────────────

class _DailyQuoteCard extends StatelessWidget {
  const _DailyQuoteCard({
    required this.quote,
    required this.dateLabel,
    required this.strings,
  });

  final String quote;
  final String dateLabel;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return PageSurfaceCard(
      key: const ValueKey('home-daily-quote'),
      variant: PageSurfaceVariant.secondary,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
      child: Stack(
        children: [
          Positioned(
            right: -6,
            top: -10,
            child: BotanicalSprig(
              size: 70,
              opacity: isDark ? 0.14 : 0.16,
              flip: true,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.homeDailyQuoteLabel,
                style: AppTheme.labelOverline.copyWith(
                  fontSize: 9.5,
                  letterSpacing: 2.2,
                  color: isDark ? AppTheme.goldSoft : AppTheme.roseDeep,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                quote,
                style: AppTheme.displaySerif.copyWith(
                  fontSize: 20.5,
                  height: 1.6,
                  letterSpacing: 0.15,
                  color: isDark ? AppTheme.warmWhite90 : AppTheme.ink,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 18,
                    height: 1,
                    color: AppTheme.champagne.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dateLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      letterSpacing: 1.6,
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BrandFooter extends StatelessWidget {
  const _BrandFooter({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? AppTheme.warmWhite60 : AppTheme.subtitleInk;

    return Center(
      child: Column(
        children: [
          Container(
            width: 28,
            height: 1,
            color: AppTheme.champagne.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 12),
          Text(
            strings.brandName,
            style: AppTheme.labelOverline.copyWith(
              letterSpacing: 4,
              color: muted,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            strings.brandWordmark,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.6,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}
