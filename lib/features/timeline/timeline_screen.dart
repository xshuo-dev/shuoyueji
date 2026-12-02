import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/entry_comment.dart';
import '../../data/models/note_record.dart';
import '../../data/models/plan_record.dart';
import '../../data/note_image_storage.dart';
import '../../shared/design/shuo_button.dart';
import '../../shared/design/shuo_pressable.dart';
import '../../shared/design/shuo_segmented_control.dart';
import '../../shared/design/shuo_text_field.dart';
import '../../shared/utils/display_name.dart';
import '../../shared/widgets/page_visual_language.dart';
import '../../shared/widgets/journal_page_heading.dart';
import '../../shared/widgets/journal_empty_illustration.dart';
import '../../shared/widgets/journal_state_view.dart';
import '../../shared/scenes/scene_art_assets.dart';
import '../../shared/scenes/scene_kind.dart';
import '../../shared/design/shuo_motion.dart';
import '../../shared/design/shuo_tokens.dart';
import '../search/memory_search_screen.dart';
import 'entry_comments_section.dart';
import 'note_image_gallery.dart';
import 'note_media.dart';
import 'plans_notes_repository.dart';
import 'write_note_dialog.dart';

enum PlansNotesMode { overview, plan, note }

bool _isSupabaseUnavailable(Object error) {
  final description = error.toString();
  return description.contains('initialize the supabase instance') ||
      description.contains('_isInitialized');
}

class PlansNotesScreen extends StatefulWidget {
  const PlansNotesScreen({
    super.key,
    this.mode = PlansNotesMode.overview,
    this.repository,
    this.focusEntryType,
    this.focusEntryId,
    this.focusCommentId,
  });

  final PlansNotesMode mode;
  final PlansNotesRepository? repository;
  final String? focusEntryType;
  final String? focusEntryId;
  final String? focusCommentId;

  @override
  State<PlansNotesScreen> createState() => PlansNotesScreenState();
}

class PlansNotesScreenState extends State<PlansNotesScreen>
    with WidgetsBindingObserver {
  static const int _pageSize = 20;
  static const NoteImageStorage _imageStorage = NoteImageStorage();

  late PlansNotesMode _activeMode;
  late final PlansNotesRepository _repository;
  String _planFilter = 'all';

  final List<PlanRecord> _plans = [];
  final List<NoteRecord> _notes = [];
  final Set<String> _updatingPlanIds = {};
  bool _plansLoading = false;
  bool _notesLoading = false;
  bool _plansLoadingMore = false;
  bool _notesLoadingMore = false;
  bool _editorOpen = false;
  bool _plansFailed = false;
  bool _notesFailed = false;
  bool _plansHasMore = false;
  bool _notesHasMore = false;
  bool _hasLoaded = false;
  int _loadGeneration = 0;
  int _plansLimit = _pageSize;
  int _notesLimit = _pageSize;
  String? _controllerSignature;
  List<PlanRecord>? _plansFromStream;
  List<NoteRecord>? _notesFromStream;
  StreamSubscription<List<NoteRecord>>? _notesSub;
  StreamSubscription<List<PlanRecord>>? _plansSub;
  StreamSubscription<List<EntryComment>>? _commentsSub;
  final List<EntryComment> _comments = [];
  String? _subscribedSpaceId;
  final GlobalKey _focusCardKey = GlobalKey();
  final ScrollController _pageScrollController = ScrollController();
  String? _focusAppliedKey;
  int _focusAttempts = 0;
  static const int _focusRetryLimit = 20;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repository = widget.repository ?? CachingPlansNotesRepository();
    _activeMode = widget.mode == PlansNotesMode.overview
        ? PlansNotesMode.plan
        : widget.mode;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    // Realtime covers plans and notes while the socket is up, but the socket is
    // dropped whenever Android freezes the process, and nothing replays what was
    // missed. Re-fetching is what stops a backgrounded tab from reopening onto a
    // timeline that is hours out of date.
    _loadPlans(notify: false);
    _loadNotes(notify: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context);
    final signature = _signatureOf(controller);
    final changed =
        _controllerSignature != null && _controllerSignature != signature;
    _controllerSignature = signature;
    if (!_hasLoaded || changed) {
      _hasLoaded = true;
      _resetData();
      _loadPlans(notify: false);
      _loadNotes(notify: false);
      _loadComments(notify: false);
    }
    _syncRealtimeSubscriptions(controller);
  }

  static String _signatureOf(AppController controller) =>
      '${controller.supabaseReady}|${controller.currentSpaceId}|'
      '${controller.hasActiveCoupleSpace}';

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelSubscriptions();
    _pageScrollController.dispose();
    super.dispose();
  }

  void _syncRealtimeSubscriptions(AppController controller) {
    final spaceId = controller.currentSpaceId;
    if (controller.hasActiveCoupleSpace &&
        spaceId != null &&
        controller.supabaseReady) {
      _setupRealtimeSubscriptions(spaceId);
    } else {
      _cancelSubscriptions();
    }
  }

  void _setupRealtimeSubscriptions(String spaceId) {
    if (_subscribedSpaceId == spaceId) return;
    _cancelSubscriptions();
    _subscribedSpaceId = spaceId;
    try {
      _notesSub = _repository
          .watchNotes(spaceId)
          .listen(
            _applyNotes,
            onError: (Object error) =>
                debugPrint('[PlansNotes] notes stream error: $error'),
          );
      _plansSub = _repository
          .watchPlans(spaceId)
          .listen(
            _applyPlans,
            onError: (Object error) =>
                debugPrint('[PlansNotes] plans stream error: $error'),
          );
      _commentsSub = _repository
          .watchComments(spaceId)
          .listen(
            _applyComments,
            onError: (Object error) =>
                debugPrint('[PlansNotes] comments stream error: $error'),
          );
    } catch (error) {
      debugPrint('[PlansNotes] realtime subscribe failed: $error');
      _cancelSubscriptions();
    }
  }

  void _cancelSubscriptions() {
    _notesSub?.cancel();
    _notesSub = null;
    _plansSub?.cancel();
    _plansSub = null;
    _commentsSub?.cancel();
    _commentsSub = null;
    _subscribedSpaceId = null;
  }

  void _resetData() {
    _loadGeneration++;
    _plans.clear();
    _notes.clear();
    _comments.clear();
    _plansFromStream = null;
    _notesFromStream = null;
    _plansLimit = _pageSize;
    _notesLimit = _pageSize;
    _plansLoading = false;
    _notesLoading = false;
    _plansLoadingMore = false;
    _notesLoadingMore = false;
    _plansFailed = false;
    _notesFailed = false;
    _plansHasMore = false;
    _notesHasMore = false;
    _updatingPlanIds.clear();
  }

  void _applyPlans(List<PlanRecord> rows) {
    if (!mounted) return;
    _plansFromStream = rows;
    final visible = rows.take(_plansLimit).toList();
    setState(() {
      _plans
        ..clear()
        ..addAll(visible);
      _plansHasMore = rows.length > _plansLimit;
      _plansLoading = false;
    });
  }

  void _applyNotes(List<NoteRecord> rows) {
    if (!mounted) return;
    _notesFromStream = rows;
    final visible = rows.take(_notesLimit).toList();
    setState(() {
      _notes
        ..clear()
        ..addAll(visible);
      _notesHasMore = rows.length > _notesLimit;
      _notesLoading = false;
    });
  }

  void _applyComments(List<EntryComment> rows) {
    if (!mounted) return;
    setState(() {
      _comments
        ..clear()
        ..addAll(rows);
    });
  }

  Future<void> _loadComments({bool notify = true}) async {
    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    if (!controller.hasActiveCoupleSpace ||
        !controller.supabaseReady ||
        spaceId == null) {
      if (notify && mounted) setState(_comments.clear);
      return;
    }
    try {
      final rows = await _repository.fetchSpaceComments(spaceId);
      if (!mounted) return;
      setState(() {
        _comments
          ..clear()
          ..addAll(rows);
      });
    } catch (error) {
      debugPrint('[PlansNotes] load comments failed: $error');
    }
  }

  Future<void> _createInlineComment({
    required String entryType,
    required String entryId,
    required String body,
    String? parentCommentId,
    String? replyToProfileId,
  }) async {
    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    final selfId = controller.selfProfileId;
    if (!controller.hasActiveCoupleSpace || spaceId == null || selfId == null) {
      throw StateError('comments require an active couple space');
    }
    await _repository.createComment(
      spaceId: spaceId,
      entryType: entryType,
      entryId: entryId,
      authorId: selfId,
      body: body,
      parentCommentId: parentCommentId,
      replyToProfileId: replyToProfileId,
      // Client-generated key: a double tap or a timeout retry lands at most one
      // comment instead of two identical rows.
      id: const Uuid().v4(),
    );
    await _loadComments(notify: false);
  }

  List<EntryComment> _commentsFor(String entryType, String entryId) {
    return _comments
        .where(
          (comment) =>
              comment.entryType == entryType && comment.entryId == entryId,
        )
        .toList();
  }

  Future<void> _deleteInlineComment(EntryComment comment) async {
    await _repository.archiveComment(comment.id);
    if (mounted) {
      setState(() {
        for (var i = 0; i < _comments.length; i++) {
          if (_comments[i].id == comment.id) {
            _comments[i] = _comments[i].markDeleted(DateTime.now());
            break;
          }
        }
      });
    }
    await _loadComments(notify: false);
  }

  void _clearPlans({bool notify = true}) {
    _plans.clear();
    _plansFromStream = null;
    _plansLimit = _pageSize;
    _plansHasMore = false;
    if (notify && mounted) setState(() {});
  }

  void _clearNotes({bool notify = true}) {
    _notes.clear();
    _notesFromStream = null;
    _notesLimit = _pageSize;
    _notesHasMore = false;
    if (notify && mounted) setState(() {});
  }

  /// Paints the last confirmed first page while the network request is
  /// still in flight, so reopening the timeline on a slow connection shows
  /// the couple's own rows instead of an empty spinner.
  Future<void> _paintCachedPlans(String spaceId, int generation) async {
    if (_plans.isNotEmpty) return;
    final repository = _repository;
    if (repository is! PlansNotesLocalReader) return;
    final reader = repository as PlansNotesLocalReader;
    try {
      final cached = await reader.readCachedPlans(spaceId, limit: _pageSize);
      if (!mounted || generation != _loadGeneration) return;
      if (cached == null || cached.items.isEmpty) return;
      setState(() {
        _plans
          ..clear()
          ..addAll(cached.items);
        _plansLimit = _pageSize;
        _plansHasMore = cached.hasMore;
        _plansLoading = false;
      });
    } catch (_) {
      // A cache read must never break the page.
    }
  }

  Future<void> _paintCachedNotes(String spaceId, int generation) async {
    if (_notes.isNotEmpty) return;
    final repository = _repository;
    if (repository is! PlansNotesLocalReader) return;
    final reader = repository as PlansNotesLocalReader;
    try {
      final cached = await reader.readCachedNotes(spaceId, limit: _pageSize);
      if (!mounted || generation != _loadGeneration) return;
      if (cached == null || cached.items.isEmpty) return;
      setState(() {
        _notes
          ..clear()
          ..addAll(cached.items);
        _notesLimit = _pageSize;
        _notesHasMore = cached.hasMore;
        _notesLoading = false;
      });
    } catch (_) {
      // A cache read must never break the page.
    }
  }

  Future<void> _loadPlans({bool notify = true}) async {
    final generation = _loadGeneration;
    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    if (!controller.hasActiveCoupleSpace ||
        !controller.supabaseReady ||
        spaceId == null) {
      _clearPlans(notify: notify);
      _plansFailed = false;
      if (notify && mounted) setState(() {});
      return;
    }

    await _paintCachedPlans(spaceId, generation);
    _plansLoading = _plans.isEmpty;
    _plansFailed = false;
    if (notify && mounted) setState(() {});

    try {
      final page = await _repository.fetchPlans(
        spaceId,
        limit: _pageSize,
        offset: 0,
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _plans
          ..clear()
          ..addAll(page.items);
        _plansLimit = _pageSize;
        _plansHasMore = page.hasMore;
        _plansLoading = false;
        _plansFailed = false;
      });
    } catch (error) {
      debugPrint('[PlansNotes] fetchPlans failed: $error');
      if (!mounted || generation != _loadGeneration) return;
      final unavailable = _isSupabaseUnavailable(error);
      setState(() {
        _plansLoading = false;
        _plansFailed = !unavailable;
        if (unavailable) {
          _plans.clear();
          _plansFromStream = null;
          _plansHasMore = false;
        }
      });
    }
  }

  Future<void> _loadNotes({bool notify = true}) async {
    final generation = _loadGeneration;
    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    if (!controller.hasActiveCoupleSpace ||
        !controller.supabaseReady ||
        spaceId == null) {
      _clearNotes(notify: notify);
      _notesFailed = false;
      if (notify && mounted) setState(() {});
      return;
    }

    await _paintCachedNotes(spaceId, generation);
    _notesLoading = _notes.isEmpty;
    _notesFailed = false;
    if (notify && mounted) setState(() {});

    try {
      final page = await _repository.fetchNotes(
        spaceId,
        limit: _pageSize,
        offset: 0,
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _notes
          ..clear()
          ..addAll(page.items);
        _notesLimit = _pageSize;
        _notesHasMore = page.hasMore;
        _notesLoading = false;
        _notesFailed = false;
      });
    } catch (error) {
      debugPrint('[PlansNotes] fetchNotes failed: $error');
      if (!mounted || generation != _loadGeneration) return;
      final unavailable = _isSupabaseUnavailable(error);
      setState(() {
        _notesLoading = false;
        _notesFailed = !unavailable;
        if (unavailable) {
          _notes.clear();
          _notesFromStream = null;
          _notesHasMore = false;
        }
      });
    }
  }

  Future<void> _loadMorePlans() async {
    if (_plansLoadingMore || !_plansHasMore) return;
    final streamRows = _plansFromStream;
    if (streamRows != null) {
      setState(() {
        _plansLimit += _pageSize;
        _plans
          ..clear()
          ..addAll(streamRows.take(_plansLimit));
        _plansHasMore = streamRows.length > _plansLimit;
      });
      return;
    }

    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    if (spaceId == null || !controller.hasActiveCoupleSpace) return;
    final generation = _loadGeneration;
    setState(() => _plansLoadingMore = true);

    try {
      final page = await _repository.fetchPlans(
        spaceId,
        limit: _pageSize,
        offset: _plans.length,
      );
      if (!mounted || generation != _loadGeneration) return;
      final existingIds = _plans.map((plan) => plan.id).toSet();
      final appended = page.items
          .where((plan) => !existingIds.contains(plan.id))
          .toList();
      setState(() {
        _plans.addAll(appended);
        _plansLimit = _plans.length;
        _plansHasMore = page.hasMore;
      });
    } catch (error) {
      debugPrint('[PlansNotes] loadMorePlans failed: $error');
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _plansLoadingMore = false);
      }
    }
  }

  Future<void> _loadMoreNotes() async {
    if (_notesLoadingMore || !_notesHasMore) return;
    final streamRows = _notesFromStream;
    if (streamRows != null) {
      setState(() {
        _notesLimit += _pageSize;
        _notes
          ..clear()
          ..addAll(streamRows.take(_notesLimit));
        _notesHasMore = streamRows.length > _notesLimit;
      });
      return;
    }

    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    if (spaceId == null || !controller.hasActiveCoupleSpace) return;
    final generation = _loadGeneration;
    setState(() => _notesLoadingMore = true);

    try {
      final page = await _repository.fetchNotes(
        spaceId,
        limit: _pageSize,
        offset: _notes.length,
      );
      if (!mounted || generation != _loadGeneration) return;
      final existingIds = _notes.map((note) => note.id).toSet();
      final appended = page.items
          .where((note) => !existingIds.contains(note.id))
          .toList();
      setState(() {
        _notes.addAll(appended);
        _notesLimit = _notes.length;
        _notesHasMore = page.hasMore;
      });
    } catch (error) {
      debugPrint('[PlansNotes] loadMoreNotes failed: $error');
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _notesLoadingMore = false);
      }
    }
  }

  void _reloadPlans() {
    unawaited(_loadPlans());
  }

  void _reloadNotes() {
    unawaited(_loadNotes());
  }

  Future<PlansNotesWriteOutcome> _savePlan({
    PlanRecord? plan,
    required String title,
    required String body,
    String? clientId,
  }) async {
    final controller = AppScope.read(context);
    final spaceId = controller.currentSpaceId;
    final userId = controller.selfProfileId;
    if (title.trim().isEmpty ||
        !controller.hasActiveCoupleSpace ||
        spaceId == null ||
        userId == null) {
      return PlansNotesWriteOutcome.failed;
    }

    try {
      if (plan == null) {
        await _repository.createPlan(
          id: clientId ?? const Uuid().v4(),
          spaceId: spaceId,
          createdBy: userId,
          title: title.trim(),
          body: body.trim().isEmpty ? null : body.trim(),
        );
      } else {
        await _repository.updatePlan(
          planId: plan.id,
          title: title.trim(),
          body: body.trim().isEmpty ? null : body.trim(),
          // Optimistic lock: only write if the row has not moved since we read
          // it. A partner edit then surfaces as a conflict instead of being
          // silently overwritten.
          expectedUpdatedAt: plan.updatedAt,
        );
      }
      _reloadPlans();
      return PlansNotesWriteOutcome.success;
    } catch (e) {
      debugPrint('[PlansNotes] savePlan failed: $e');
      return _outcomeOf(e);
    }
  }

  Future<PlansNotesWriteOutcome> _setPlanStatus(
    PlanRecord plan,
    String status,
  ) async {
    try {
      await _repository.updatePlanStatus(
        planId: plan.id,
        status: status,
        expectedUpdatedAt: plan.updatedAt,
      );
      _reloadPlans();
      return PlansNotesWriteOutcome.success;
    } catch (e) {
      debugPrint('[PlansNotes] setPlanStatus failed: $e');
      return _outcomeOf(e);
    }
  }

  Future<PlansNotesWriteOutcome> _updateNoteBody(
    NoteRecord note,
    String body,
  ) async {
    if (body.trim().isEmpty) return PlansNotesWriteOutcome.failed;
    try {
      await _repository.updateNoteBody(
        noteId: note.id,
        body: body.trim(),
        expectedUpdatedAt: note.updatedAt,
      );
      _reloadNotes();
      return PlansNotesWriteOutcome.success;
    } catch (e) {
      debugPrint('[PlansNotes] updateNote failed: $e');
      return _outcomeOf(e);
    }
  }

  Future<PlansNotesWriteOutcome> _archivePlan(PlanRecord plan) async {
    try {
      await _repository.archivePlan(
        plan.id,
        expectedUpdatedAt: plan.updatedAt,
      );
      _reloadPlans();
      return PlansNotesWriteOutcome.success;
    } catch (e) {
      debugPrint('[PlansNotes] archivePlan failed: $e');
      return _outcomeOf(e);
    }
  }

  Future<PlansNotesWriteOutcome> _archiveNote(NoteRecord note) async {
    try {
      await _repository.archiveNote(
        note.id,
        expectedUpdatedAt: note.updatedAt,
      );
      _reloadNotes();
      return PlansNotesWriteOutcome.success;
    } catch (e) {
      debugPrint('[PlansNotes] archiveNote failed: $e');
      return _outcomeOf(e);
    }
  }

  Future<void> _confirmAndDeletePlan(PlanRecord plan) async {
    final strings = AppStrings.of(context);
    final isChinese = strings.isChinese;
    final confirmed = await _confirmDestructive(
      context: context,
      title: strings.planDeleteDialogTitle,
      message: strings.deleteDialogMessage,
      confirmLabel: strings.deleteAction,
      cancelLabel: strings.cancelAction,
    );
    if (!confirmed || !mounted) return;
    final outcome = await _archivePlan(plan);
    if (!mounted) return;
    if (outcome != PlansNotesWriteOutcome.success) {
      _showWriteFeedback(
        plansNotesWriteCopy(
          outcome,
          isChinese: isChinese,
          zhFallback: '删除失败，请重试',
          enFallback: 'Failed to delete. Please try again.',
        ),
      );
    }
  }

  Future<void> _confirmAndDeleteNote(NoteRecord note) async {
    final strings = AppStrings.of(context);
    final isChinese = strings.isChinese;
    final confirmed = await _confirmDestructive(
      context: context,
      title: strings.noteDeleteDialogTitle,
      message: strings.deleteDialogMessage,
      confirmLabel: strings.deleteAction,
      cancelLabel: strings.cancelAction,
    );
    if (!confirmed || !mounted) return;
    final outcome = await _archiveNote(note);
    if (!mounted) return;
    if (outcome != PlansNotesWriteOutcome.success) {
      _showWriteFeedback(
        plansNotesWriteCopy(
          outcome,
          isChinese: isChinese,
          zhFallback: '删除失败，请重试',
          enFallback: 'Failed to delete. Please try again.',
        ),
      );
    }
  }

  void _openMemorySearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemorySearchScreen(repository: _repository),
      ),
    );
  }

  void _showWriteFeedback(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _togglePlanStatus(PlanRecord plan) async {
    if (_updatingPlanIds.contains(plan.id)) return;
    setState(() => _updatingPlanIds.add(plan.id));
    try {
      final outcome = await _setPlanStatus(plan, nextPlanStatus(plan.status));
      if (outcome != PlansNotesWriteOutcome.success && mounted) {
        final strings = AppStrings.of(context);
        _showWriteFeedback(
          plansNotesWriteCopy(
            outcome,
            isChinese: strings.isChinese,
            zhFallback: '更新失败，请重试',
            enFallback: 'Update failed. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _updatingPlanIds.remove(plan.id));
      }
    }
  }

  void _showPlanDialog({PlanRecord? plan}) {
    final isChinese = AppStrings.of(context).isChinese;
    unawaited(
      _withEditorPaused(
        showDialog<void>(
          context: context,
          builder: (_) => _PlanEditorDialog(
            plan: plan,
            isChinese: isChinese,
            onSubmit: (title, body, clientId) => _savePlan(
              plan: plan,
              title: title,
              body: body,
              clientId: clientId,
            ),
          ),
        ),
      ),
    );
  }

  /// Keeps the ambient drift still for as long as an editor owns the screen.
  Future<T> _withEditorPaused<T>(Future<T> editor) async {
    setState(() => _editorOpen = true);
    try {
      return await editor;
    } finally {
      if (mounted) setState(() => _editorOpen = false);
    }
  }

  Future<PlansNotesWriteOutcome> _submitNote(
    String body,
    List<XFile> images,
  ) async {
    if (!canPublishNote(body: body, imageCount: images.length)) {
      return PlansNotesWriteOutcome.failed;
    }
    final controller = AppScope.read(context);
    final coupleSpaceId = controller.currentSpaceId;
    final userId = controller.selfProfileId;
    if (!controller.hasActiveCoupleSpace ||
        coupleSpaceId == null ||
        userId == null) {
      return PlansNotesWriteOutcome.failed;
    }

    final uploadedPaths = <String>[];
    try {
      final noteId = const Uuid().v4();
      final authoredAt = DateTime.now();

      for (var index = 0; index < images.length; index++) {
        uploadedPaths.add(
          await _imageStorage.uploadImage(
            file: images[index],
            coupleSpaceId: coupleSpaceId,
            userId: userId,
            noteId: noteId,
            index: index,
          ),
        );
      }

      await _repository.createNote(
        id: noteId,
        spaceId: coupleSpaceId,
        authorId: userId,
        body: body.trim(),
        imagePaths: uploadedPaths,
        authoredAt: authoredAt,
      );

      _reloadNotes();
      return PlansNotesWriteOutcome.success;
    } catch (e) {
      debugPrint('[PlansNotes] submitNote failed: $e');
      final outcome = _outcomeOf(e);
      // A queued note keeps its uploaded paths: the outbox will replay the row
      // that points at them. Only a write that was NOT persisted discards the
      // orphaned bytes.
      if (outcome != PlansNotesWriteOutcome.queuedLocally) {
        try {
          await _imageStorage.removeImages(uploadedPaths);
        } catch (cleanupError) {
          debugPrint('[PlansNotes] note image cleanup failed: $cleanupError');
        }
      }
      return outcome;
    }
  }

  Future<void> _showWriteNoteDialog() {
    final strings = AppStrings.of(context);
    // Draft scope is `<userId>|<spaceId>|note` so a shared phone can never
    // restore one account's half-written note for another.
    final controller = AppScope.of(context);
    final userId = controller.selfProfileId;
    final spaceId = controller.currentSpaceId;
    final draftScope = userId == null || spaceId == null
        ? null
        : '$userId|$spaceId|note';
    return _withEditorPaused(
      showDialog<void>(
        context: context,
        builder: (_) => WriteNoteDialog(
          isChinese: strings.isChinese,
          draftScope: draftScope,
          onSubmit: _submitNote,
        ),
      ),
    );
  }

  Future<void> _showEditNoteDialog(NoteRecord note) {
    final strings = AppStrings.of(context);
    return _withEditorPaused(
      showDialog<void>(
        context: context,
        builder: (_) => WriteNoteDialog(
          isChinese: strings.isChinese,
          initialBody: note.body,
          heading: strings.isChinese ? '编辑随记' : 'Edit note',
          submitLabel: strings.isChinese ? '保存' : 'Save',
          isEditing: true,
          allowImages: false,
          onSubmit: (body, _) => _updateNoteBody(note, body),
        ),
      ),
    );
  }

  void switchMode(PlansNotesMode mode) {
    if (mode == PlansNotesMode.overview) return;
    if (mode == _activeMode) return;
    setState(() => _activeMode = mode);
    _anchorPageToSection();
  }

  /// The two sections have very different heights, so a mode change must
  /// return to the top of the section instead of staying at an offset that
  /// belongs to the section the reader just left.
  void _anchorPageToSection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageScrollController.hasClients) return;
      final controller = _pageScrollController.position;
      if (controller.pixels <= 0) return;
      if (shuoReduceMotion(context)) {
        _pageScrollController.jumpTo(0);
        return;
      }
      final tokens = ShuoTokens.of(context);
      _pageScrollController.animateTo(
        0,
        duration: tokens.durationPage,
        curve: tokens.curveEntrance,
      );
    });
  }

  @override
  void didUpdateWidget(PlansNotesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != PlansNotesMode.overview &&
        widget.mode != oldWidget.mode) {
      _activeMode = widget.mode;
    }
    if (widget.focusEntryType != oldWidget.focusEntryType ||
        widget.focusEntryId != oldWidget.focusEntryId ||
        widget.focusCommentId != oldWidget.focusCommentId) {
      _focusAppliedKey = null;
      _focusAttempts = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyFocus());
    }
  }

  void _applyFocus() {
    if (!mounted) return;
    final type = widget.focusEntryType;
    final id = widget.focusEntryId;
    if (type == null || id == null) return;
    final key = '$type:$id';
    if (_focusAppliedKey == key) return;
    final targetContext = _focusCardKey.currentContext;
    if (targetContext == null) {
      // The card may still be loading; retry for a short window before
      // telling the user the entry is gone or no longer visible to them.
      if (_focusAttempts < _focusRetryLimit) {
        _focusAttempts++;
        WidgetsBinding.instance.addPostFrameCallback((_) => _applyFocus());
      } else {
        _focusAttempts = 0;
        _focusAppliedKey = key;
        _showWriteFeedback(AppStrings.of(context).timelineEntryUnavailable);
      }
      return;
    }
    _focusAttempts = 0;
    _focusAppliedKey = key;
    Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      alignment: 0.18,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyFocus());
    final isPlanMode = _activeMode == PlansNotesMode.plan;
    final isPaired = AppScope.of(context).hasActiveCoupleSpace;

    final body = PageAtmosphere(
      scene: SceneKind.autumnMaple,
      sceneAnimationEnabled: _ambientEnabled(context),
      sceneTopScrim: true,
      useRasterSceneArt: SceneArtAssets.enabled,
      enableSceneMotion: SceneArtAssets.motionEnabled,
      child: CustomScrollView(
        controller: _pageScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Page masthead ──
                  _PlansMasthead(
                    title: strings.plansNotesPageTitle,
                    subtitle: isPlanMode
                        ? strings.plansSectionSubtitle
                        : strings.notesSectionSubtitle,
                    actionTooltip: isPlanMode
                        ? strings.addPlanLabel
                        : strings.writeNoteLabel,
                    isPaired: isPaired,
                    onCreate: isPlanMode
                        ? _showPlanDialog
                        : _showWriteNoteDialog,
                    onSearch: _openMemorySearch,
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          // ── Sticky mode toggle (pinned, survives scroll) ──
          SliverPersistentHeader(
            pinned: true,
            delegate: _ModeHeaderDelegate(
              activeMode: _activeMode,
              planCount: _plans.length,
              noteCount: _notes.length,
              onChanged: switchMode,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isPaired) ...[
                    // ── Single mode: lightweight empty state ──
                    _PendingPartnerEmptyState(
                      isChinese: strings.isChinese,
                      isPlanMode: isPlanMode,
                    ),
                  ] else if (isPlanMode) ...[
                    // ── Plans section ──
                    _buildPlansSection(strings),
                    const SizedBox(height: 24),
                    _SecondaryHint(
                      label: strings.switchToNotesHint,
                      onTap: () => switchMode(PlansNotesMode.note),
                    ),
                  ] else ...[
                    // ── Notes section (paired mode only) ──
                    _buildNotesSection(strings),
                    const SizedBox(height: 24),
                    _SecondaryHint(
                      label: strings.switchToPlansHint,
                      onTap: () => switchMode(PlansNotesMode.plan),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return body;
  }

  /// Editing owns the whole screen, so the paper-sliver drift stops for it.
  ///
  /// A page-level flag is the only reliable signal here: `Scaffold` strips the
  /// bottom `viewInsets` from its body, so the keyboard is invisible to us.
  bool _ambientEnabled(BuildContext context) {
    if (_editorOpen) return false;
    return AppScope.of(context).petalAnimationEnabled;
  }

  Widget _buildPlansSection(AppStrings strings) {
    final isChinese = strings.isChinese;
    final theme = Theme.of(context);
    if (_plansLoading && _plans.isEmpty) {
      return JournalStateView.loading(
        compact: true,
        title: isChinese ? '正在加载计划' : 'Loading plans',
      );
    }
    if (_plansFailed && _plans.isEmpty) {
      return JournalStateView.error(
        compact: true,
        title: strings.networkCheckConnectionError,
        retryLabel: strings.authRetryLabel,
        onRetry: _reloadPlans,
      );
    }
    if (_plans.isEmpty) {
      return Column(
        children: [
          _PlansEmptyState(isChinese: isChinese),
          const SizedBox(height: 16),
          _CreatePlanButton(isChinese: isChinese, onPressed: _showPlanDialog),
        ],
      );
    }

    final controller = AppScope.read(context);
    final openCount = _plans.where((plan) => plan.status != 'done').length;
    final doneCount = _plans.length - openCount;
    final filteredPlans = switch (_planFilter) {
      'open' => _plans.where((plan) => plan.status != 'done').toList(),
      'done' => _plans.where((plan) => plan.status == 'done').toList(),
      _ => _plans,
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ShuoSegmentedControl<String>(
            segments: [
              ShuoSegment<String>(
                value: 'all',
                label: isChinese ? '全部' : 'All',
                count: _plans.length,
              ),
              ShuoSegment<String>(
                value: 'open',
                label: isChinese ? '待完成' : 'Open',
                count: openCount,
              ),
              ShuoSegment<String>(
                value: 'done',
                label: isChinese ? '已完成' : 'Done',
                count: doneCount,
              ),
            ],
            selected: _planFilter,
            onChanged: (value) => setState(() => _planFilter = value),
            semanticLabel: isChinese ? '计划筛选' : 'Filter plans',
          ),
        ),
        if (_plansFailed) ...[
          JournalStateView.error(
            compact: true,
            title: strings.networkCheckConnectionError,
            retryLabel: strings.authRetryLabel,
            onRetry: _reloadPlans,
          ),
          const SizedBox(height: 12),
        ],
        if (filteredPlans.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Text(
              isChinese ? '没有符合筛选条件的计划' : 'No plans match this filter',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.warmGray600,
              ),
            ),
          )
        else
          ...filteredPlans.map((plan) {
            final canManage = plan.createdBy == controller.selfProfileId;
            final updating = _updatingPlanIds.contains(plan.id);
            return Padding(
              key:
                  widget.focusEntryType == 'plan' &&
                      widget.focusEntryId == plan.id
                  ? _focusCardKey
                  : null,
              padding: const EdgeInsets.only(bottom: 14),
              child: _StaggeredRiseIn(
                key: ValueKey('plan-${plan.id}'),
                staggerIndex: filteredPlans.indexOf(plan),
                child: _PlanCard(
                  plan: PlanItemCopy(
                    title: plan.title,
                    body: plan.body ?? '',
                    statusLabel: _planStatusLabel(
                      plan.status,
                      isChinese: isChinese,
                    ),
                    helperLabel: '',
                  ),
                  createdBy: plan.createdBy,
                  isDone: plan.status == 'done',
                  comments: _commentsFor('plan', plan.id),
                  entryOwnerId: plan.createdBy,
                  focusCommentId: widget.focusCommentId,
                  onSubmitComment:
                      ({
                        required String body,
                        String? parentCommentId,
                        String? replyToProfileId,
                      }) => _createInlineComment(
                        entryType: 'plan',
                        entryId: plan.id,
                        body: body,
                        parentCommentId: parentCommentId,
                        replyToProfileId: replyToProfileId,
                      ),
                  onDeleteComment: _deleteInlineComment,
                  onEdit: canManage ? () => _showPlanDialog(plan: plan) : null,
                  onDelete: canManage
                      ? () => _confirmAndDeletePlan(plan)
                      : null,
                  onToggleStatus: canManage && !updating
                      ? () => _togglePlanStatus(plan)
                      : null,
                  actionKey: ValueKey('plan-actions-${plan.id}'),
                ),
              ),
            );
          }),
        if (_plansHasMore) ...[
          const SizedBox(height: 4),
          _LoadMoreButton(
            key: const ValueKey('plans-load-more'),
            label: isChinese ? '加载更多' : 'Load more',
            loading: _plansLoadingMore,
            onPressed: _loadMorePlans,
          ),
        ],
        const SizedBox(height: 4),
        _CreatePlanButton(isChinese: isChinese, onPressed: _showPlanDialog),
      ],
    );
  }

  Widget _buildNotesSection(AppStrings strings) {
    final isChinese = strings.isChinese;
    if (_notesLoading && _notes.isEmpty) {
      return JournalStateView.loading(
        compact: true,
        title: isChinese ? '正在加载随记' : 'Loading notes',
      );
    }
    if (_notesFailed && _notes.isEmpty) {
      return JournalStateView.error(
        compact: true,
        title: strings.networkCheckConnectionError,
        retryLabel: strings.authRetryLabel,
        onRetry: _reloadNotes,
      );
    }
    if (_notes.isEmpty) {
      return Column(
        children: [
          _NotesEmptyState(isChinese: isChinese),
          const SizedBox(height: 16),
          _WriteNoteButton(
            isChinese: isChinese,
            onPressed: _showWriteNoteDialog,
          ),
        ],
      );
    }

    final controller = AppScope.read(context);
    return Column(
      children: [
        if (_notesFailed) ...[
          JournalStateView.error(
            compact: true,
            title: strings.networkCheckConnectionError,
            retryLabel: strings.authRetryLabel,
            onRetry: _reloadNotes,
          ),
          const SizedBox(height: 12),
        ],
        ..._notes.map(
          (note) => Padding(
            key:
                widget.focusEntryType == 'note' &&
                    widget.focusEntryId == note.id
                ? _focusCardKey
                : null,
            padding: const EdgeInsets.only(bottom: 14),
            child: _StaggeredRiseIn(
              key: ValueKey('note-${note.id}'),
              staggerIndex: _notes.indexOf(note),
              child: _NoteCard(
                note: NoteItemCopy(
                  author: resolveNoteAuthorName(
                    note.authorProfileId,
                    controller: controller,
                    isChinese: isChinese,
                  ),
                  timeLabel: _formatTimeLabel(
                    note.authoredAt,
                    isChinese: isChinese,
                  ),
                  text: note.body,
                  imagePaths: note.imagePaths,
                ),
                onEdit:
                    canManageNote(
                      selfProfileId: controller.selfProfileId,
                      authorProfileId: note.authorProfileId,
                    )
                    ? () => _showEditNoteDialog(note)
                    : null,
                comments: _commentsFor('note', note.id),
                entryOwnerId: note.authorProfileId,
                focusCommentId: widget.focusCommentId,
                onSubmitComment:
                    ({
                      required String body,
                      String? parentCommentId,
                      String? replyToProfileId,
                    }) => _createInlineComment(
                      entryType: 'note',
                      entryId: note.id,
                      body: body,
                      parentCommentId: parentCommentId,
                      replyToProfileId: replyToProfileId,
                    ),
                onDeleteComment: _deleteInlineComment,
                onDelete:
                    canManageNote(
                      selfProfileId: controller.selfProfileId,
                      authorProfileId: note.authorProfileId,
                    )
                    ? () => _confirmAndDeleteNote(note)
                    : null,
                actionKey: ValueKey('note-actions-${note.id}'),
              ),
            ),
          ),
        ),
        if (_notesHasMore) ...[
          const SizedBox(height: 4),
          _LoadMoreButton(
            key: const ValueKey('notes-load-more'),
            label: isChinese ? '加载更多' : 'Load more',
            loading: _notesLoadingMore,
            onPressed: _loadMoreNotes,
          ),
        ],
        const SizedBox(height: 4),
        _WriteNoteButton(isChinese: isChinese, onPressed: _showWriteNoteDialog),
      ],
    );
  }
}

// ─── Page Masthead ──────────────────────────────────────────────────────

class _PlansMasthead extends StatelessWidget {
  const _PlansMasthead({
    required this.title,
    required this.subtitle,
    required this.actionTooltip,
    required this.isPaired,
    required this.onCreate,
    required this.onSearch,
  });

  final String title;
  final String subtitle;
  final String actionTooltip;
  final bool isPaired;
  final VoidCallback onCreate;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => JournalPageHeading(
    title: title,
    subtitle: subtitle,
    // Two 48dp actions share this row; 30pt would orphan the last glyph.
    titleFontSize: 25,
    actions: [
      if (isPaired)
        PageMastheadAction(
          icon: Icons.search_rounded,
          onPressed: onSearch,
          tooltip: AppStrings.of(context).memorySearchEntry,
        ),
      if (isPaired)
        PageMastheadAction(
          icon: Icons.add,
          onPressed: onCreate,
          tooltip: actionTooltip,
          filled: true,
        ),
    ],
  );
}

class _ModeHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _ModeHeaderDelegate({
    required this.activeMode,
    required this.planCount,
    required this.noteCount,
    required this.onChanged,
  });

  final PlansNotesMode activeMode;
  final int planCount;
  final int noteCount;
  final ValueChanged<PlansNotesMode> onChanged;

  @override
  double get maxExtent => 68;

  @override
  double get minExtent => 68;

  @override
  bool shouldRebuild(covariant _ModeHeaderDelegate oldDelegate) {
    return activeMode != oldDelegate.activeMode ||
        planCount != oldDelegate.planCount ||
        noteCount != oldDelegate.noteCount;
  }

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final strings = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: _ModeTabs(
        activeMode: activeMode,
        planCount: planCount,
        noteCount: noteCount,
        onChanged: onChanged,
        strings: strings,
      ),
    );
  }
}

/// The original cream pill pair: two equal halves inside one glass shell, the
/// active half filled with rose. It is the page's only mode control, so it keeps
/// the full width and the 48dp touch target instead of shrinking to bare labels.
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.activeMode,
    required this.planCount,
    required this.noteCount,
    required this.onChanged,
    required this.strings,
  });

  final PlansNotesMode activeMode;
  final int planCount;
  final int noteCount;
  final ValueChanged<PlansNotesMode> onChanged;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shell = isDark
        ? t.nightElevated.withValues(alpha: 0.45)
        : t.surface.withValues(alpha: 0.62);
    final border = isDark
        ? t.nightHairline
        : t.hairline.withValues(alpha: 0.9);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: shell,
        borderRadius: BorderRadius.circular(t.radiusPill),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tab(
              context,
              mode: PlansNotesMode.plan,
              label: strings.plansSectionTitle,
              count: planCount,
              tabKey: const ValueKey('plans-notes-mode-plan'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _tab(
              context,
              mode: PlansNotesMode.note,
              label: strings.notesSectionTitle,
              count: noteCount,
              tabKey: const ValueKey('plans-notes-mode-note'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tab(
    BuildContext context, {
    required PlansNotesMode mode,
    required String label,
    required int count,
    required Key tabKey,
  }) {
    final t = ShuoTokens.of(context);
    final active = mode == activeMode;
    return Semantics(
      selected: active,
      button: true,
      child: ShuoPressable(
        key: tabKey,
        onTap: active ? null : () => onChanged(mode),
        enabled: !active,
        minHeight: t.tapTarget,
        borderRadius: BorderRadius.circular(t.radiusPill),
        semanticLabel: '$label $count',
        child: AnimatedContainer(
          duration: t.durationBase,
          curve: t.curveStandard,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? t.rose : Colors.transparent,
            borderRadius: BorderRadius.circular(t.radiusPill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                label,
                style: t.typography.section.copyWith(
                  fontSize: 16,
                  color: active ? Colors.white : t.inkSoft,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              SizedBox(width: t.spaceXs + 2),
              Text(
                '$count',
                style: t.typography.caption.copyWith(
                  color: active
                      ? Colors.white.withValues(alpha: 0.82)
                      : t.inkMute,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Plan Editor Dialog ─────────────────────────────────────────────────

class _PlanEditorDialog extends StatefulWidget {
  const _PlanEditorDialog({
    required this.plan,
    required this.isChinese,
    required this.onSubmit,
  });

  final PlanRecord? plan;
  final bool isChinese;
  final Future<PlansNotesWriteOutcome> Function(
    String title,
    String body,
    String? clientId,
  )
  onSubmit;

  @override
  State<_PlanEditorDialog> createState() => _PlanEditorDialogState();
}

class _PlanEditorDialogState extends State<_PlanEditorDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  var _saving = false;

  /// Minted once per editor session and reused on every retry, so a create
  /// whose response was lost cannot be stored twice.
  late final String? _clientId = widget.plan == null ? const Uuid().v4() : null;

  bool get _isEditing => widget.plan != null;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.plan?.title ?? '');
    _bodyController = TextEditingController(text: widget.plan?.body ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_titleController.text.trim().isEmpty) {
      _showMessage(
        widget.isChinese ? '先给计划起个标题' : 'Give the plan a title first.',
      );
      return;
    }
    setState(() => _saving = true);
    final outcome = await widget.onSubmit(
      _titleController.text,
      _bodyController.text,
      _clientId,
    );
    if (!mounted) return;
    if (outcome == PlansNotesWriteOutcome.success) {
      Navigator.pop(context);
      return;
    }
    if (outcome == PlansNotesWriteOutcome.queuedLocally) {
      // The text is durable on this device: close the editor and say so,
      // instead of leaving the user believing the plan was lost.
      final messenger = ScaffoldMessenger.of(context);
      final copy = plansNotesWriteCopy(
        outcome,
        isChinese: widget.isChinese,
        zhFallback: '',
        enFallback: '',
      );
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(copy)));
      return;
    }
    setState(() => _saving = false);
    _showMessage(
      plansNotesWriteCopy(
        outcome,
        isChinese: widget.isChinese,
        zhFallback: _isEditing ? '保存失败，请重试' : '创建失败，请重试',
        enFallback: _isEditing
            ? 'Failed to save. Please try again.'
            : 'Failed to create. Please try again.',
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isChinese = widget.isChinese;

    return AlertDialog(
      scrollable: true,
      title: Text(
        _isEditing
            ? (isChinese ? '编辑计划' : 'Edit plan')
            : (isChinese ? '加一个计划' : 'Add a plan'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DialogFieldLabel(text: isChinese ? '标题' : 'Title'),
          ShuoTextField(
            controller: _titleController,
            hintText: isChinese ? '想做什么...' : 'What do you want to do...',
            textStyle: AppTheme.displaySerif.copyWith(
              fontSize: 16,
              height: 1.4,
              color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
            ),
            autofocus: true,
          ),
          const SizedBox(height: 14),
          DialogFieldLabel(text: isChinese ? '补充说明' : 'Details'),
          ShuoTextField(
            controller: _bodyController,
            hintText: isChinese ? '补充说明（可选）' : 'Details (optional)',
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        ShuoButton(
          label: isChinese ? '取消' : 'Cancel',
          onPressed: _saving ? null : () => Navigator.pop(context),
          variant: ShuoButtonVariant.ghost,
          compact: true,
        ),
        ShuoButton(
          label: _isEditing
              ? (isChinese ? '保存' : 'Save')
              : (isChinese ? '创建' : 'Create'),
          loading: _saving,
          onPressed: _saving ? null : _submit,
          compact: true,
        ),
      ],
    );
  }
}

// ─── Plan Card ──────────────────────────────────────────────────────────

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.entryOwnerId,
    this.createdBy,
    this.isDone = false,
    this.comments = const [],
    this.focusCommentId,
    this.onSubmitComment,
    this.onDeleteComment,
    this.onEdit,
    this.onDelete,
    this.onToggleStatus,
    this.actionKey,
  });

  final PlanItemCopy plan;
  final String entryOwnerId;
  final String? createdBy;
  final bool isDone;
  final List<EntryComment> comments;
  final String? focusCommentId;
  final CommentSubmitCallback? onSubmitComment;
  final CommentDeleteCallback? onDeleteComment;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onToggleStatus;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: _pageCard(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (onToggleStatus != null)
                ShuoPressable(
                  onTap: onToggleStatus,
                  semanticLabel: isDone
                      ? strings.planReopenAction
                      : strings.planMarkDoneAction,
                  minWidth: 44,
                  minHeight: 44,
                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDone
                          ? AppTheme.mint.withValues(
                              alpha: isDark ? 0.28 : 0.18,
                            )
                          : AppTheme.gold.withValues(
                              alpha: isDark ? 0.16 : 0.10,
                            ),
                      border: Border.all(
                        color: (isDone ? AppTheme.mint : AppTheme.gold)
                            .withValues(alpha: isDone ? 0.72 : 0.32),
                        width: isDone ? 1.2 : 0.8,
                      ),
                    ),
                    child: Icon(
                      isDone ? Icons.check_rounded : Icons.route_outlined,
                      size: 20,
                      color: isDone
                          ? (isDark ? AppTheme.sageLight : AppTheme.mint)
                          : (isDark ? AppTheme.goldSoft : AppTheme.gold),
                    ),
                  ),
                )
              else
                const _EntryGlyphDisc(
                  icon: Icons.route_outlined,
                  color: AppTheme.rose,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  plan.title,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 17,
                    height: 1.32,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                    decorationColor: isDark
                        ? AppTheme.warmWhite60
                        : AppTheme.warmGray400,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusBadge(label: plan.statusLabel, isDone: isDone),
              if (onEdit != null ||
                  onToggleStatus != null ||
                  onDelete != null) ...[
                const SizedBox(width: 2),
                _EntryActionsButton(
                  key: actionKey,
                  isDark: isDark,
                  entries: [
                    if (onToggleStatus != null)
                      _EntryAction(
                        label: isDone
                            ? strings.planReopenAction
                            : strings.planMarkDoneAction,
                        onSelected: onToggleStatus!,
                      ),
                    if (onEdit != null)
                      _EntryAction(
                        label: strings.editAction,
                        onSelected: onEdit!,
                      ),
                    if (onDelete != null)
                      _EntryAction(
                        label: strings.deleteAction,
                        destructive: true,
                        onSelected: onDelete!,
                      ),
                  ],
                ),
              ],
            ],
          ),
          if (plan.body.isNotEmpty) ...[
            const SizedBox(height: 9),
            Padding(
              padding: const EdgeInsets.only(left: 48),
              child: Text(
                plan.body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.55,
                  color: isDark
                      ? AppTheme.warmWhite60
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (plan.helperLabel.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(plan.helperLabel, style: theme.textTheme.bodySmall),
          ],
          if (createdBy != null &&
              AppScope.of(context).hasActiveCoupleSpace) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 48),
              child: _buildAuthorLabel(context, createdBy!),
            ),
          ],
          if (onSubmitComment != null &&
              onDeleteComment != null &&
              AppScope.of(context).selfProfileId != null)
            EntryCommentsSection(
              entryOwnerId: entryOwnerId,
              comments: comments,
              selfProfileId: AppScope.of(context).selfProfileId!,
              resolveAuthorName: (profileId) => commentEntryAuthorName(
                profileId,
                AppScope.of(context),
                strings,
              ),
              onSubmit: onSubmitComment!,
              onDelete: onDeleteComment!,
              highlightCommentId: focusCommentId,
            ),
        ],
      ),
    );
  }

  Widget _buildAuthorLabel(BuildContext context, String creatorId) {
    final controller = AppScope.of(context);
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    final name = creatorId == controller.selfProfileId
        ? (controller.displayName ?? (strings.isChinese ? '我' : 'Me'))
        : (controller.partnerDisplayName ??
              (strings.isChinese ? 'TA' : 'Partner'));

    return Row(
      children: [
        Container(
          width: 16,
          height: 1,
          color: isDark
              ? AppTheme.warmWhite60.withValues(alpha: 0.4)
              : AppTheme.blush.withValues(alpha: 0.8),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            strings.createdByLabel(name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              letterSpacing: 0.2,
              color: isDark
                  ? AppTheme.warmWhite60
                  : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared soft-paper decoration for the plans & notes cards.
BoxDecoration _pageCard(bool isDark, {bool isNote = false}) => BoxDecoration(
  color: isDark ? AppTheme.nightElevated : AppTheme.paper,
  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
  border: Border.all(
    color: isDark
        ? AppTheme.nightBorder
        : (isNote
              ? AppTheme.goldSoft.withValues(alpha: 0.40)
              : AppTheme.blush.withValues(alpha: 0.40)),
    width: 0.8,
  ),
  boxShadow: isDark ? null : AppTheme.shadowCardLight,
);

/// Staggered rise-in that only plays once per card identity.
///
/// Uses a [ValueKey] derived from the item id so that real-time stream
/// rebuilds preserve existing card state and skip the entrance animation,
/// while newly inserted cards animate in with a stagger delay.
class _StaggeredRiseIn extends StatefulWidget {
  const _StaggeredRiseIn({
    super.key,
    required this.child,
    this.staggerIndex = 0,
  });

  final Widget child;
  final int staggerIndex;

  @override
  State<_StaggeredRiseIn> createState() => _StaggeredRiseInState();
}

class _StaggeredRiseInState extends State<_StaggeredRiseIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _offset;
  late Animation<double> _opacity;
  bool _forwarded = false;

  @override
  void initState() {
    super.initState();
    // Default duration; the real token-driven duration is applied in
    // didChangeDependencies, where reading inherited widgets is allowed.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tokens = ShuoTokens.of(context);
    final duration = shuoMotionDuration(context, tokens.durationSlow);
    final reduce = shuoReduceMotion(context);
    final staggerMs = reduce ? 0 : 40 * widget.staggerIndex;

    // Stagger via an Interval on the curve: the value stays at its start until
    // the delay elapses, then animates. Timer-based delays are flaky under
    // pumpAndSettle; an Interval is fully deterministic in tests.
    final delayFraction = duration.inMilliseconds == 0
        ? 0.0
        : (staggerMs / duration.inMilliseconds).clamp(0.0, 0.9);
    _controller.duration = duration;
    _offset = CurvedAnimation(
      parent: _controller,
      curve: Interval(delayFraction, 1.0, curve: tokens.curveEntrance),
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: Interval(delayFraction, 1.0, curve: tokens.curveEntrance),
    );

    if (!_forwarded) {
      _forwarded = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.translate(
            offset: Offset(0, (1.0 - _offset.value) * 12),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _EntryGlyphDisc extends StatelessWidget {
  const _EntryGlyphDisc({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark
            ? color.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.72),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Icon(
        icon,
        size: 17,
        color: isDark
            ? Color.lerp(color, Colors.white, 0.32)
            : Color.lerp(color, AppTheme.roseInk, 0.28),
      ),
    );
  }
}

class _EntryAction {
  const _EntryAction({
    required this.label,
    required this.onSelected,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onSelected;
  final bool destructive;
}

class _EntryActionsButton extends StatelessWidget {
  const _EntryActionsButton({
    super.key,
    required this.isDark,
    required this.entries,
  });

  final bool isDark;
  final List<_EntryAction> entries;

  Future<void> _open(BuildContext context) async {
    final selected = await showModalBottomSheet<_EntryAction>(
      context: context,
      backgroundColor: isDark ? AppTheme.nightSurface : AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusLg),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : AppTheme.hairline,
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              ),
            ),
            const SizedBox(height: 6),
            for (final entry in entries)
              ListTile(
                dense: true,
                title: Text(
                  entry.label,
                  style: TextStyle(
                    fontSize: 14,
                    color: entry.destructive
                        ? (isDark
                              ? AppTheme.darkBlushAccent
                              : AppTheme.roseDeep)
                        : null,
                  ),
                ),
                onTap: () => Navigator.pop(sheetContext, entry),
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (selected != null) selected.onSelected();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return ShuoPressable(
      onTap: () => _open(context),
      semanticLabel: strings.moreActionsLabel,
      minWidth: 48,
      minHeight: 48,
      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      child: Center(
        child: Icon(
          Icons.more_horiz,
          size: 18,
          color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
        ),
      ),
    );
  }
}

// ─── Note Card ──────────────────────────────────────────────────────────

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.entryOwnerId,
    this.comments = const [],
    this.focusCommentId,
    this.onSubmitComment,
    this.onDeleteComment,
    this.onEdit,
    this.onDelete,
    this.actionKey,
  });

  final NoteItemCopy note;
  final String entryOwnerId;
  final List<EntryComment> comments;
  final String? focusCommentId;
  final CommentSubmitCallback? onSubmitComment;
  final CommentDeleteCallback? onDeleteComment;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final strings = AppStrings.of(context);
    final initial = displayInitial(note.author, fallback: '·');
    final noteLines = note.text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final noteTitle = noteLines.isEmpty ? '' : noteLines.first;
    final noteBody = noteLines.length > 1 ? noteLines.skip(1).join('\n') : '';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: _pageCard(isDark, isNote: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [
                            AppTheme.rose.withValues(alpha: 0.26),
                            Colors.white.withValues(alpha: 0.04),
                          ]
                        : const [AppTheme.blushMist, AppTheme.paper],
                  ),
                  border: Border.all(
                    color: AppTheme.blush.withValues(
                      alpha: isDark ? 0.34 : 0.62,
                    ),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  initial,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  note.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    letterSpacing: 0.3,
                    color: isDark
                        ? AppTheme.warmWhite60
                        : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                note.timeLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  letterSpacing: 0.2,
                  color: isDark ? AppTheme.goldSoft : AppTheme.champagne,
                ),
              ),
              if (onEdit != null || onDelete != null) ...[
                const SizedBox(width: 2),
                _EntryActionsButton(
                  key: actionKey,
                  isDark: isDark,
                  entries: [
                    if (onEdit != null)
                      _EntryAction(
                        label: strings.editAction,
                        onSelected: onEdit!,
                      ),
                    if (onDelete != null)
                      _EntryAction(
                        label: strings.deleteAction,
                        destructive: true,
                        onSelected: onDelete!,
                      ),
                  ],
                ),
              ],
            ],
          ),
          if (noteTitle.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              noteTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ShuoTokens.of(context).typography.noteTitle.copyWith(
                color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
              ),
            ),
          ],
          if (noteBody.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              noteBody,
              style: AppTheme.displaySerif.copyWith(
                fontSize: 14.5,
                height: 1.66,
                color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
              ),
            ),
          ],
          if (note.imagePaths.isNotEmpty) ...[
            const SizedBox(height: 13),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : AppTheme.warmGray50.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppTheme.hairline,
                  width: 0.8,
                ),
              ),
              child: NoteImageGallery(imagePaths: note.imagePaths),
            ),
          ],
          if (onSubmitComment != null &&
              onDeleteComment != null &&
              AppScope.of(context).selfProfileId != null)
            EntryCommentsSection(
              entryOwnerId: entryOwnerId,
              comments: comments,
              selfProfileId: AppScope.of(context).selfProfileId!,
              resolveAuthorName: (profileId) => commentEntryAuthorName(
                profileId,
                AppScope.of(context),
                strings,
              ),
              onSubmit: onSubmitComment!,
              onDelete: onDeleteComment!,
              highlightCommentId: focusCommentId,
            ),
        ],
      ),
    );
  }
}

String commentEntryAuthorName(
  String profileId,
  AppController controller,
  AppStrings strings,
) {
  if (profileId == controller.selfProfileId) {
    return controller.displayName ?? (strings.isChinese ? '我' : 'Me');
  }
  return controller.partnerDisplayName ??
      (strings.isChinese ? 'TA' : 'Partner');
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, this.isDone = false});

  final String label;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isDone
            ? AppTheme.mint.withValues(alpha: isDark ? 0.22 : 0.14)
            : (isDark
                  ? AppTheme.champagne.withValues(alpha: 0.14)
                  : AppTheme.goldSoft.withValues(alpha: 0.62)),
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
        border: Border.all(
          color: isDone
              ? AppTheme.mint.withValues(alpha: 0.48)
              : (isDark
                    ? AppTheme.champagne.withValues(alpha: 0.26)
                    : AppTheme.gold.withValues(alpha: 0.55)),
          width: 0.7,
        ),
      ),
      child: Text(
        label,
        style: AppTheme.labelOverline.copyWith(
          fontSize: 10,
          letterSpacing: 0.9,
          color: isDone
              ? (isDark ? AppTheme.sageLight : AppTheme.mint)
              : (isDark ? AppTheme.goldSoft : AppTheme.gold),
        ),
      ),
    );
  }
}

// ─── Empty States ───────────────────────────────────────────────────────

class _PlansEmptyState extends StatelessWidget {
  const _PlansEmptyState({required this.isChinese});

  final bool isChinese;

  @override
  Widget build(BuildContext context) => _PageEmptyState(
    icon: Icons.lightbulb_outline,
    accent: AppTheme.roseDeep,
    title: isChinese ? '还没有计划' : 'No plans yet',
    subtitle: isChinese ? '想做的事先记在这里' : 'Jot down what you want to do',
  );
}

class _PendingPartnerEmptyState extends StatelessWidget {
  const _PendingPartnerEmptyState({
    required this.isChinese,
    required this.isPlanMode,
  });

  final bool isChinese;
  final bool isPlanMode;

  @override
  Widget build(BuildContext context) => _PageEmptyState(
    icon: isPlanMode ? Icons.lightbulb_outline : Icons.note_alt_outlined,
    accent: isPlanMode ? AppTheme.mint : AppTheme.blush,
    title: isPlanMode
        ? (isChinese ? '还没有计划' : 'No plans yet')
        : (isChinese ? '还没有随记' : 'No notes yet'),
    subtitle: isChinese
        ? '邀请对方加入后，即可开始使用'
        : 'Invite your partner to start using',
  );
}

class _NotesEmptyState extends StatelessWidget {
  const _NotesEmptyState({required this.isChinese});

  final bool isChinese;

  @override
  Widget build(BuildContext context) => _PageEmptyState(
    icon: Icons.note_alt_outlined,
    accent: AppTheme.blush,
    title: isChinese ? '还没有随记' : 'No notes yet',
    subtitle: isChinese ? '写一条给对方看看吧' : 'Leave one for your partner',
  );
}

class _PageEmptyState extends StatelessWidget {
  const _PageEmptyState({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        children: [
          JournalEmptyIllustration(icon: icon),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTheme.displaySerif.copyWith(
              fontSize: 21,
              height: 1.3,
              color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 14,
              height: 1.5,
              color: isDark
                  ? AppTheme.warmWhite60
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Action Buttons ─────────────────────────────────────────────────────

class _CreatePlanButton extends StatelessWidget {
  const _CreatePlanButton({required this.isChinese, required this.onPressed});

  final bool isChinese;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _AddEntryButton(
    onPressed: onPressed,
    icon: Icons.add,
    label: isChinese ? '加一个计划' : 'Add a plan',
  );
}

class _WriteNoteButton extends StatelessWidget {
  const _WriteNoteButton({required this.isChinese, required this.onPressed});

  final bool isChinese;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _AddEntryButton(
    onPressed: onPressed,
    icon: Icons.edit_outlined,
    label: isChinese ? '写随记' : 'Write a note',
  );
}

class _AddEntryButton extends StatelessWidget {
  const _AddEntryButton({
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final foreground = isDark ? AppTheme.warmWhite90 : AppTheme.roseInk;

    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : AppTheme.blush.withValues(alpha: 0.42),
            width: 0.8,
          ),
        ),
        child: ShuoPressable(
          onTap: onPressed,
          minHeight: 48,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isDark ? AppTheme.nightElevated : AppTheme.paper,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? AppTheme.rose.withValues(alpha: 0.18)
                          : AppTheme.blushMist.withValues(alpha: 0.75),
                      border: Border.all(
                        color: AppTheme.blush.withValues(
                          alpha: isDark ? 0.3 : 0.6,
                        ),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      icon,
                      size: 15,
                      color: isDark
                          ? AppTheme.darkBlushAccent
                          : AppTheme.roseDeep,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displaySerif.copyWith(
                        fontSize: 15,
                        height: 1.3,
                        color: foreground,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: foreground.withValues(alpha: 0.42),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Load More ──────────────────────────────────────────────────────────

class _LoadMoreButton extends StatelessWidget {
  const _LoadMoreButton({
    super.key,
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ShuoButton(
      label: label,
      onPressed: loading ? null : onPressed,
      variant: ShuoButtonVariant.secondary,
      loading: loading,
      expand: true,
      semanticLabel: label,
    );
  }
}

// ─── Secondary Hint ─────────────────────────────────────────────────────

class _SecondaryHint extends StatelessWidget {
  const _SecondaryHint({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final foreground = isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600;

    return ShuoPressable(
      onTap: onTap,
      semanticLabel: label,
      minHeight: 48,
      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 22,
              height: 1,
              color: foreground.withValues(alpha: 0.35),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  letterSpacing: 0.3,
                  color: foreground,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 22,
              height: 1,
              color: foreground.withValues(alpha: 0.35),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Helpers ────────────────────────────────────────────────────────────

String _formatTimeLabel(DateTime dateTime, {required bool isChinese}) {
  final now = DateTime.now();
  final difference = now.difference(dateTime);

  if (difference.inMinutes < 1) {
    return isChinese ? '刚刚' : 'Just now';
  } else if (difference.inHours < 1) {
    return isChinese
        ? '${difference.inMinutes} 分钟前'
        : '${difference.inMinutes} min ago';
  } else if (difference.inDays < 1) {
    return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  } else if (difference.inDays < 7) {
    final weekdays = isChinese
        ? ['周一', '周二', '周三', '周四', '周五', '周六', '周日']
        : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${weekdays[dateTime.weekday - 1]} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  } else {
    if (isChinese) {
      return '${dateTime.month}月${dateTime.day}日';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dateTime.month - 1]} ${dateTime.day}';
  }
}

String _planStatusLabel(String status, {required bool isChinese}) {
  return switch (status) {
    'idea' => isChinese ? '想法中' : 'Idea',
    'discussing' => isChinese ? '待讨论' : 'Discussing',
    'scheduled' => isChinese ? '已安排' : 'Scheduled',
    'done' => isChinese ? '已完成' : 'Done',
    'archived' => isChinese ? '已归档' : 'Archived',
    _ => status,
  };
}

bool canManageNote({
  required String? selfProfileId,
  required String authorProfileId,
}) {
  return selfProfileId != null && selfProfileId == authorProfileId;
}

String nextPlanStatus(String status) =>
    status == 'done' || status == 'archived' ? 'idea' : 'done';

/// 解析随记作者显示名称。
/// 当前用户返回"我/Me"，伴侣返回昵称或 fallback。
String resolveNoteAuthorName(
  String authorProfileId, {
  required AppController controller,
  required bool isChinese,
}) {
  if (authorProfileId == controller.selfProfileId) {
    return isChinese ? '我' : 'Me';
  }
  return controller.partnerDisplayName ?? (isChinese ? 'TA' : 'Partner');
}

PlansNotesWriteOutcome _outcomeOf(Object error) {
  if (error is PlansNotesWriteQueuedException) {
    return PlansNotesWriteOutcome.queuedLocally;
  }
  if (error is PlansNotesConflictException) {
    return PlansNotesWriteOutcome.conflicted;
  }
  if (error is PlansNotesWriteNotPersistedException) {
    return PlansNotesWriteOutcome.failed;
  }
  return error is PlansNotesWriteRejectedException
      ? PlansNotesWriteOutcome.rejected
      : PlansNotesWriteOutcome.failed;
}

Future<bool> _confirmDestructive({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        ShuoButton(
          key: const ValueKey('destructive-cancel'),
          variant: ShuoButtonVariant.ghost,
          onPressed: () => Navigator.pop(dialogContext, false),
          label: cancelLabel,
        ),
        ShuoButton(
          key: const ValueKey('destructive-confirm'),
          variant: ShuoButtonVariant.danger,
          onPressed: () => Navigator.pop(dialogContext, true),
          label: confirmLabel,
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
