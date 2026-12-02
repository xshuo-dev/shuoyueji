import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/calendar_event_record.dart';
import '../../data/models/cycle_record.dart';
import '../../shared/design/shuo_pressable.dart';
import '../../shared/design/shuo_button.dart';
import '../../shared/design/shuo_segmented_control.dart';
import '../../shared/design/shuo_tokens.dart';
import '../../shared/widgets/ambient_effect.dart';
import '../../shared/widgets/journal_state_view.dart';
import '../../shared/widgets/page_visual_language.dart';
import '../../shared/widgets/journal_page_heading.dart';
import '../../shared/widgets/dreamy_scene_backdrop.dart';
import '../calendar/china_calendar.dart';
import '../calendar/china_day_label.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

enum _CalendarSaveOutcome {
  success,
  emptyTitle,
  noActiveSpace,
  networkError,
  sessionExpired,
  serverError,
}

bool _isNetworkFailure(Object error) {
  final description = error.toString();
  return description.contains('ClientException') ||
      description.contains('SocketException') ||
      description.contains('Failed host lookup') ||
      description.contains('Connection closed') ||
      description.contains('Connection reset');
}

bool _isSupabaseUnavailable(Object error) {
  final description = error.toString();
  return description.contains('initialize the supabase instance') ||
      description.contains('_isInitialized');
}

class _CalendarScreenState extends State<CalendarScreen> {
  final ScrollController _calendarScrollController = ScrollController();
  final GlobalKey _calendarMastheadKey = GlobalKey();
  DateTime? _selectedDate;
  late DateTime _displayMonth;
  List<CalendarEventRecord> _events = [];
  List<CycleRecord> _cycleRecords = [];
  List<CalendarEntryData> _anniversaries = [];
  Map<String, String> _eventCreators = {};
  bool _submitting = false;

  /// Reused across retries of one create: a timed-out insert that the server
  /// already stored must not become a second calendar event.
  String? _pendingEventId;
  bool _eventsLoaded = false;
  bool _loadingEvents = false;
  bool _reloadAfterCurrentLoad = false;
  bool _loadFailed = false;
  String? _controllerSignature;
  String? _loadedSpaceId;
  DateTime? _lastLoadTime;
  CalendarFilter _activeFilter = CalendarFilter.all;
  StreamSubscription<List<Map<String, dynamic>>>? _eventsSub;
  StreamSubscription<List<Map<String, dynamic>>>? _cycleRecordsSub;
  StreamSubscription<List<Map<String, dynamic>>>? _anniversariesSub;
  String? _subscribedSpaceId;
  bool _listeningToController = false;

  @visibleForTesting
  void debugSetEvents(List<CalendarEventRecord> events) {
    setState(() {
      _events = events;
      _eventCreators = {for (final e in events) e.id: e.createdBy};
      _eventsLoaded = true;
    });
  }

  @visibleForTesting
  void debugSetCycleRecords(List<CycleRecord> records) {
    setState(() {
      _cycleRecords = records;
      _eventsLoaded = true;
    });
  }

  @visibleForTesting
  void debugSetAnniversaries(List<CalendarEntryData> anniversaries) {
    setState(() {
      _anniversaries = anniversaries;
      _eventsLoaded = true;
    });
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _displayMonth = DateTime(now.year, now.month);
    _selectedDate = _dateOnly(now);
  }

  void _previousMonth() {
    setState(() {
      _displayMonth = DateTime(_displayMonth.year, _displayMonth.month - 1);
      _selectedDate = _dateOnly(_displayMonth);
    });
  }

  void _nextMonth() {
    setState(() {
      _displayMonth = DateTime(_displayMonth.year, _displayMonth.month + 1);
      _selectedDate = _dateOnly(_displayMonth);
    });
  }

  void _selectCalendarDay(DateTime day) {
    final normalized = _dateOnly(day);
    setState(() {
      _selectedDate = normalized;
      if (_displayMonth.year != normalized.year ||
          _displayMonth.month != normalized.month) {
        _displayMonth = DateTime(normalized.year, normalized.month);
      }
    });
  }

  void _toggleCalendarHeader(double collapseDistance) {
    if (!_calendarScrollController.hasClients) return;
    final position = _calendarScrollController.position;
    // The header sits below the page masthead, so the offset that fully
    // collapses it is the masthead height plus the header's own collapse range.
    final collapsedOffset = _calendarMastheadExtent + collapseDistance;
    final targetOffset = position.pixels >= collapsedOffset - 1
        ? 0.0
        : math.min(collapsedOffset, position.maxScrollExtent);
    _calendarScrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  double get _calendarMastheadExtent {
    final box = _calendarMastheadKey.currentContext?.findRenderObject();
    return box is RenderBox ? box.size.height : 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context);
    if (!_listeningToController) {
      _listeningToController = true;
      controller.addListener(_onControllerChanged);
    }
    final signature = _signatureOf(controller);
    final changed =
        _controllerSignature != null && _controllerSignature != signature;
    _controllerSignature = signature;
    if (!_eventsLoaded || changed) {
      _eventsLoaded = true;
      _loadEvents(force: changed);
    }
    _syncRealtimeSubscriptions(controller);
  }

  static String _signatureOf(AppController controller) =>
      '${controller.supabaseReady}|${controller.currentSpaceId}|'
      '${controller.hasActiveCoupleSpace}';

  @override
  void dispose() {
    if (_listeningToController) {
      _listeningToController = false;
      try {
        AppScope.read(context).removeListener(_onControllerChanged);
      } catch (_) {}
    }
    _cancelSubscriptions();
    _calendarScrollController.dispose();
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
    try {
      final client = Supabase.instance.client;
      _eventsSub = client
          .from('calendar_events')
          .stream(primaryKey: ['id'])
          .eq('couple_space_id', spaceId)
          .listen(
            _applyEventRows,
            onError: (Object error) =>
                debugPrint('[Calendar] events stream error: $error'),
          );
      _cycleRecordsSub = client
          .from('cycle_records')
          .stream(primaryKey: ['id'])
          .eq('couple_space_id', spaceId)
          .listen(
            _applyCycleRows,
            onError: (Object error) =>
                debugPrint('[Calendar] cycle stream error: $error'),
          );
      _anniversariesSub = client
          .from('anniversaries')
          .stream(primaryKey: ['id'])
          .eq('couple_space_id', spaceId)
          .listen(
            _applyAnniversaryRows,
            onError: (Object error) =>
                debugPrint('[Calendar] anniversary stream error: $error'),
          );
      _subscribedSpaceId = spaceId;
    } catch (e) {
      debugPrint('[Calendar] realtime subscribe failed: $e');
      _cancelSubscriptions();
    }
  }

  void _cancelSubscriptions() {
    _eventsSub?.cancel();
    _eventsSub = null;
    _cycleRecordsSub?.cancel();
    _cycleRecordsSub = null;
    _anniversariesSub?.cancel();
    _anniversariesSub = null;
    _subscribedSpaceId = null;
  }

  void _applyEventRows(List<Map<String, dynamic>> rows) {
    if (!mounted) return;
    debugPrint('[Calendar] events stream: ${rows.length} rows');
    final events =
        rows
            .where((row) => row['deleted_at'] == null)
            .map(CalendarEventRecord.fromJson)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    setState(() {
      _events = events;
      _eventCreators = {for (final e in events) e.id: e.createdBy};
    });
  }

  void _applyCycleRows(List<Map<String, dynamic>> rows) {
    if (!mounted) return;
    debugPrint('[Calendar] cycle stream: ${rows.length} rows');
    final records =
        rows
            .where((row) => row['deleted_at'] == null)
            .map(CycleRecord.fromJson)
            .toList()
          ..sort((a, b) => a.periodStartDate.compareTo(b.periodStartDate));
    setState(() => _cycleRecords = records);
  }

  void _applyAnniversaryRows(List<Map<String, dynamic>> rows) {
    if (!mounted) return;
    debugPrint('[Calendar] anniversary stream: ${rows.length} rows');
    final anniversaries = rows.map(_anniversaryToEntry).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    setState(() => _anniversaries = anniversaries);
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncRealtimeSubscriptions(AppScope.read(context));
  }

  Future<void> _onRefresh() async {
    final controller = AppScope.read(context);
    await controller.refreshAllData();
    await _loadEvents(force: true);
  }

  Future<void> _loadEvents({bool force = false}) async {
    if (!force &&
        _lastLoadTime != null &&
        DateTime.now().difference(_lastLoadTime!).inMinutes < 5) {
      return;
    }
    if (_loadingEvents) {
      if (force) _reloadAfterCurrentLoad = true;
      return;
    }
    _loadingEvents = true;

    try {
      final controller = AppScope.read(context);
      final coupleSpaceId = controller.currentSpaceId;
      if (!controller.hasActiveCoupleSpace || coupleSpaceId == null) {
        if (mounted) {
          setState(() {
            _events = [];
            _cycleRecords = [];
            _anniversaries = [];
            _eventCreators = {};
            _loadFailed = false;
            _loadedSpaceId = null;
          });
        }
        _lastLoadTime = DateTime.now();
        return;
      }

      if (_loadedSpaceId != null && _loadedSpaceId != coupleSpaceId) {
        if (mounted) {
          setState(() {
            _events = [];
            _cycleRecords = [];
            _anniversaries = [];
            _eventCreators = {};
            _loadFailed = false;
          });
        }
      }

      final response = await Supabase.instance.client
          .from('calendar_events')
          .select()
          .eq('couple_space_id', coupleSpaceId)
          .isFilter('deleted_at', null)
          .order('starts_at', ascending: true);
      final records = (response as List)
          .map(
            (json) =>
                CalendarEventRecord.fromJson(json as Map<String, dynamic>),
          )
          .toList();
      final cycleResponse = await Supabase.instance.client
          .from('cycle_records')
          .select()
          .eq('couple_space_id', coupleSpaceId)
          .isFilter('deleted_at', null)
          .order('period_start_date', ascending: true);
      final cycleRecords = (cycleResponse as List)
          .map((json) => CycleRecord.fromJson(json as Map<String, dynamic>))
          .toList();
      final anniversaryResponse = await Supabase.instance.client
          .from('anniversaries')
          .select('id, type, title, date')
          .eq('couple_space_id', coupleSpaceId)
          .order('date', ascending: true);
      final anniversaries = (anniversaryResponse as List)
          .map((json) => _anniversaryToEntry(json as Map<String, dynamic>))
          .toList();
      if (mounted) {
        setState(() {
          _events = records;
          _cycleRecords = cycleRecords;
          _anniversaries = anniversaries;
          _eventCreators = {for (final e in records) e.id: e.createdBy};
          _loadFailed = false;
          _loadedSpaceId = coupleSpaceId;
        });
      }
      _lastLoadTime = DateTime.now();
    } catch (e) {
      debugPrint('[Calendar] loadEvents failed: $e');
      if (mounted && !_isSupabaseUnavailable(e)) {
        setState(() => _loadFailed = true);
      }
    } finally {
      _loadingEvents = false;
      if (_reloadAfterCurrentLoad) {
        _reloadAfterCurrentLoad = false;
        await _loadEvents(force: true);
      }
    }
  }

  Future<_CalendarSaveOutcome> _submitEvent({
    required String title,
    String? description,
    required DateTime startsAt,
    required String eventType,
    required String recurrence,
    bool allDay = false,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) return _CalendarSaveOutcome.emptyTitle;
    if (!AppScope.read(context).hasActiveCoupleSpace) {
      return _CalendarSaveOutcome.noActiveSpace;
    }

    final user = Supabase.instance.client.auth.currentUser;
    final coupleSpaceId = AppScope.read(context).currentSpaceId;
    if (user == null) return _CalendarSaveOutcome.sessionExpired;
    if (coupleSpaceId == null) return _CalendarSaveOutcome.noActiveSpace;

    setState(() => _submitting = true);

    final eventId = _pendingEventId ??= const Uuid().v4();
    try {
      final inserted = await Supabase.instance.client
          .from('calendar_events')
          .insert({
            'id': eventId,
            'couple_space_id': coupleSpaceId,
            'created_by': user.id,
            'event_type': eventType,
            'title': trimmedTitle,
            'description': description?.trim(),
            'starts_at': startsAt.toIso8601String(),
            'all_day': allDay,
            'recurrence': recurrence,
          })
          .select()
          .single()
          .timeout(const Duration(seconds: 15));

      _pendingEventId = null;
      if (mounted) {
        _upsertEventLocally(CalendarEventRecord.fromJson(inserted));
      }
      await _loadEvents(force: true);
      return _CalendarSaveOutcome.success;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        // The first attempt landed; the retry is a no-op, not a failure.
        _pendingEventId = null;
        await _loadEvents(force: true);
        return _CalendarSaveOutcome.success;
      }
      debugPrint(
        '[Calendar] submitEvent PostgrestException: ${e.code} ${e.message}',
      );
      if (e.code == 'PGRST301' || e.code == '401') {
        return _CalendarSaveOutcome.sessionExpired;
      }
      return _CalendarSaveOutcome.serverError;
    } on AuthException catch (e) {
      debugPrint('[Calendar] submitEvent AuthException: ${e.message}');
      return _CalendarSaveOutcome.sessionExpired;
    } on TimeoutException {
      debugPrint('[Calendar] submitEvent timed out');
      return _CalendarSaveOutcome.networkError;
    } on SocketException catch (e) {
      debugPrint('[Calendar] submitEvent SocketException: ${e.message}');
      return _CalendarSaveOutcome.networkError;
    } catch (e) {
      debugPrint('[Calendar] submitEvent failed: $e');
      return _isNetworkFailure(e)
          ? _CalendarSaveOutcome.networkError
          : _CalendarSaveOutcome.serverError;
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<bool> _submitCycleRecord({
    String? id,
    required DateTime periodStartDate,
    DateTime? periodEndDate,
    String? note,
  }) async {
    final controller = AppScope.read(context);
    if (!controller.canUseCycleRecords) return false;
    if (_hasOverlappingCycleRecord(
      ownerProfileId: controller.selfProfileId,
      recordId: id,
      startDate: periodStartDate,
      endDate: periodEndDate,
    )) {
      return false;
    }

    setState(() => _submitting = true);

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return false;
      final coupleSpaceId = controller.currentSpaceId;
      if (coupleSpaceId == null) return false;

      final payload = {
        'period_start_date': _formatDateForStorage(periodStartDate),
        'period_end_date': periodEndDate == null
            ? null
            : _formatDateForStorage(periodEndDate),
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
      };

      if (id == null) {
        await Supabase.instance.client.from('cycle_records').insert({
          ...payload,
          'couple_space_id': coupleSpaceId,
          'owner_profile_id': user.id,
          'shared_with_partner': controller.cycleSharingEnabled,
        });
      } else {
        await Supabase.instance.client
            .from('cycle_records')
            .update(payload)
            .eq('id', id)
            .eq('couple_space_id', coupleSpaceId)
            .eq('owner_profile_id', user.id);
      }

      await _loadEvents(force: true);
      return true;
    } catch (e) {
      debugPrint('[Calendar] submitCycleRecord failed: $e');
      return false;
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _deleteEvent(String eventId) async {
    if (!AppScope.read(context).hasActiveCoupleSpace) return;
    final coupleSpaceId = AppScope.read(context).currentSpaceId;
    if (coupleSpaceId == null) return;

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      final event = _eventById(eventId);
      final targetSpaceId = event?.coupleSpaceId ?? coupleSpaceId;
      final deletedRows = await Supabase.instance.client
          .from('calendar_events')
          .update({'deleted_at': DateTime.now().toIso8601String()})
          .eq('id', eventId)
          .eq('couple_space_id', targetSpaceId)
          .eq('created_by', userId)
          .isFilter('deleted_at', null)
          .select('id');
      if ((deletedRows as List).isEmpty) {
        throw StateError(
          'calendar_events soft delete matched 0 rows: '
          'eventId=$eventId, coupleSpaceId=$targetSpaceId, userId=$userId',
        );
      }

      if (mounted) {
        _removeEventLocally(eventId);
      }
      await _loadEvents(force: true);
    } catch (e) {
      debugPrint('[Calendar] deleteEvent failed: $e');
      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.calendarDeleteFailedError)),
        );
      }
    }
  }

  Future<void> _deleteCycleRecord(String recordId) async {
    final controller = AppScope.read(context);
    if (!controller.canUseCycleRecords) return;
    final coupleSpaceId = controller.currentSpaceId;
    if (coupleSpaceId == null) return;

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      final deletedRows = await Supabase.instance.client
          .from('cycle_records')
          .update({'deleted_at': DateTime.now().toIso8601String()})
          .eq('id', recordId)
          .eq('couple_space_id', coupleSpaceId)
          .eq('owner_profile_id', userId)
          .isFilter('deleted_at', null)
          .select('id');
      if ((deletedRows as List).isEmpty) {
        throw StateError(
          'cycle_records soft delete matched 0 rows: '
          'recordId=$recordId, coupleSpaceId=$coupleSpaceId, userId=$userId',
        );
      }

      if (mounted) {
        setState(() {
          _cycleRecords = _cycleRecords
              .where((record) => record.id != recordId)
              .toList();
        });
      }
      await _loadEvents(force: true);
    } catch (e) {
      debugPrint('[Calendar] deleteCycleRecord failed: $e');
      if (mounted) {
        final strings = AppStrings.of(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(strings.cycleDeleteFailedError)));
      }
    }
  }

  CalendarEventRecord? _eventById(String eventId) {
    for (final event in _events) {
      if (event.id == eventId) return event;
    }
    return null;
  }

  void _upsertEventLocally(CalendarEventRecord record) {
    setState(() {
      _events = [..._events.where((event) => event.id != record.id), record]
        ..sort((left, right) => left.startsAt.compareTo(right.startsAt));
      _eventCreators = {for (final event in _events) event.id: event.createdBy};
    });
  }

  void _removeEventLocally(String eventId) {
    setState(() {
      _events = _events.where((event) => event.id != eventId).toList();
      _eventCreators.remove(eventId);
    });
  }

  void _confirmDeleteEvent(String eventId, String title) {
    final strings = AppStrings.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.calendarDeleteConfirmTitle),
        content: Text(strings.calendarDeleteConfirmBody),
        actions: [
          ShuoButton(
            label: strings.profileCancelLabel,
            onPressed: () => Navigator.pop(dialogContext),
            variant: ShuoButtonVariant.ghost,
            compact: true,
          ),
          ShuoButton(
            label: strings.calendarDeleteButton,
            onPressed: () {
              Navigator.pop(dialogContext);
              _deleteEvent(eventId);
            },
            variant: ShuoButtonVariant.danger,
            compact: true,
          ),
        ],
      ),
    );
  }

  void _confirmDeleteCycleRecord(CycleRecord record) {
    final strings = AppStrings.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.cycleDeleteConfirmTitle),
        content: Text(strings.cycleDeleteConfirmBody),
        actions: [
          ShuoButton(
            label: strings.profileCancelLabel,
            onPressed: () => Navigator.pop(dialogContext),
            variant: ShuoButtonVariant.ghost,
            compact: true,
          ),
          ShuoButton(
            label: strings.calendarDeleteButton,
            onPressed: () {
              Navigator.pop(dialogContext);
              _deleteCycleRecord(record.id);
            },
            variant: ShuoButtonVariant.danger,
            compact: true,
          ),
        ],
      ),
    );
  }

  void _showCreateDialog({String initialType = 'date_plan'}) {
    final strings = AppStrings.of(context);
    final canUseCycleRecords = AppScope.read(context).canUseCycleRecords;
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    DateTime selectedDate = _selectedDate ?? DateTime.now();
    TimeOfDay selectedTime = TimeOfDay.now();
    String selectedType = initialType;
    bool isAllDay = false;
    String? titleError;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AlertDialog(
            title: Text(strings.calendarCreateDialogTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DialogFieldLabel(text: strings.fieldTypeLabel),
                  ShuoSegmentedControl<String>(
                    segments: [
                      ShuoSegment<String>(
                        value: 'date_plan',
                        label: strings.calendarTypeLabel(
                          CalendarEntryType.datePlan,
                        ),
                      ),
                      ShuoSegment<String>(
                        value: 'reminder',
                        label: strings.calendarTypeLabel(
                          CalendarEntryType.reminder,
                        ),
                      ),
                      if (canUseCycleRecords)
                        ShuoSegment<String>(
                          value: 'cycle',
                          label: strings.calendarTypeLabel(
                            CalendarEntryType.cycle,
                          ),
                        ),
                    ],
                    selected: selectedType,
                    semanticLabel: strings.fieldTypeLabel,
                    onChanged: (value) {
                      // Cycle records have their own dedicated form, so this
                      // segment hands off instead of switching in place.
                      if (value == 'cycle') {
                        Navigator.pop(context);
                        _showCycleDialog();
                        return;
                      }
                      setDialogState(() {
                        selectedType = value;
                        isAllDay = false;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  DialogFieldLabel(text: strings.fieldTitleLabel),
                  TextField(
                    controller: titleController,
                    maxLength: 120,
                    onChanged: (_) {
                      if (titleError != null) {
                        setDialogState(() => titleError = null);
                      }
                    },
                    style: AppTheme.displaySerif.copyWith(
                      fontSize: 16,
                      height: 1.45,
                      color: isDark
                          ? AppTheme.warmWhite90
                          : AppTheme.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: strings.calendarTitleHint,
                      errorText: titleError,
                      counterText: '',
                    ),
                    autofocus: true,
                  ),
                  const SizedBox(height: 14),
                  DialogFieldLabel(text: strings.fieldDetailLabel),
                  TextField(
                    controller: descriptionController,
                    decoration: InputDecoration(
                      hintText: strings.calendarDescriptionHint,
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 16),
                  DialogPickerRow(
                    icon: Icons.calendar_today_outlined,
                    label: strings.calendarDateLabel,
                    value: _formatDateForStorage(selectedDate),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                  ),
                  if (!isAllDay) ...[
                    const SizedBox(height: 10),
                    DialogPickerRow(
                      icon: Icons.schedule_outlined,
                      label: strings.calendarTimeLabel,
                      value:
                          '${selectedTime.hour.toString().padLeft(2, '0')}:${selectedTime.minute.toString().padLeft(2, '0')}',
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: selectedTime,
                        );
                        if (picked != null) {
                          setDialogState(() => selectedTime = picked);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              ShuoButton(
                label: strings.profileCancelLabel,
                onPressed: () => Navigator.pop(context),
                variant: ShuoButtonVariant.ghost,
                compact: true,
              ),
              ShuoButton(
                label: strings.calendarCreateButton,
                loading: _submitting,
                compact: true,
                onPressed: _submitting
                    ? null
                    : () async {
                        final startsAt = isAllDay
                            ? DateTime(
                                selectedDate.year,
                                selectedDate.month,
                                selectedDate.day,
                              )
                            : DateTime(
                                selectedDate.year,
                                selectedDate.month,
                                selectedDate.day,
                                selectedTime.hour,
                                selectedTime.minute,
                              );

                        final outcome = await _submitEvent(
                          title: titleController.text,
                          description: descriptionController.text.isEmpty
                              ? null
                              : descriptionController.text,
                          startsAt: startsAt,
                          eventType: selectedType,
                          recurrence: 'none',
                          allDay: isAllDay,
                        );

                        if (!context.mounted) return;

                        if (outcome == _CalendarSaveOutcome.success) {
                          Navigator.pop(context);
                          return;
                        }
                        if (outcome == _CalendarSaveOutcome.emptyTitle) {
                          setDialogState(
                            () =>
                                titleError = strings.calendarTitleRequiredError,
                          );
                          return;
                        }

                        final message = switch (outcome) {
                          _CalendarSaveOutcome.noActiveSpace =>
                            strings.calendarCreateNoSpaceError,
                          _CalendarSaveOutcome.networkError =>
                            strings.calendarCreateNetworkError,
                          _CalendarSaveOutcome.sessionExpired =>
                            strings.calendarSessionExpiredError,
                          _ => strings.calendarCreateFailedError,
                        };
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(message)));
                      },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showCycleDialog({CycleRecord? record}) {
    final strings = AppStrings.of(context);
    final noteController = TextEditingController(text: record?.note ?? '');
    DateTime startDate =
        record?.periodStartDate ?? _selectedDate ?? DateTime.now();
    DateTime? endDate = record?.periodEndDate;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            record == null
                ? strings.cycleCreateDialogTitle
                : strings.cycleEditDialogTitle,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DialogPickerRow(
                  icon: Icons.calendar_today_outlined,
                  label: strings.cycleStartDateLabel,
                  value: _formatDateLabel(context, startDate),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: startDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setDialogState(() {
                        startDate = _dateOnly(picked);
                        if (endDate != null && endDate!.isBefore(startDate)) {
                          endDate = startDate;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                DialogPickerRow(
                  icon: Icons.event_available_outlined,
                  label: strings.cycleEndDateLabel,
                  value: endDate == null
                      ? strings.cycleEndDateUnsetLabel
                      : _formatDateLabel(context, endDate!),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: endDate ?? startDate,
                      firstDate: startDate,
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setDialogState(() => endDate = _dateOnly(picked));
                    }
                  },
                  trailing: endDate == null
                      ? null
                      : Tooltip(
                          message: strings.cycleEndDateUnsetLabel,
                          child: ShuoPressable(
                            onTap: () {
                              setDialogState(() => endDate = null);
                            },
                            semanticLabel: strings.cycleEndDateUnsetLabel,
                            minWidth: 40,
                            minHeight: 40,
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusFull,
                            ),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.close,
                                size: 18,
                                color: AppTheme.brown,
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                DialogFieldLabel(text: strings.fieldDetailLabel),
                TextField(
                  controller: noteController,
                  decoration: InputDecoration(hintText: strings.cycleNoteHint),
                  maxLines: 3,
                ),
              ],
            ),
          ),
          actions: [
            ShuoButton(
              label: strings.profileCancelLabel,
              onPressed: () => Navigator.pop(context),
              variant: ShuoButtonVariant.ghost,
              compact: true,
            ),
            ShuoButton(
              label: strings.cycleSaveButton,
              loading: _submitting,
              compact: true,
              onPressed: _submitting
                  ? null
                  : () async {
                      final success = await _submitCycleRecord(
                        id: record?.id,
                        periodStartDate: startDate,
                        periodEndDate: endDate,
                        note: noteController.text,
                      );

                      if (success && context.mounted) {
                        Navigator.pop(context);
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(strings.cycleCreateFailedError),
                          ),
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  /// V016-E3: the drift is never silently dropped for large text or narrow
  /// screens — that hid the atmosphere entirely for users who need it most.
  /// The shared overlay already respects reduce-motion, tab visibility and the
  /// global switch; the calendar preset keeps its petals in the side margins so
  /// the month grid stays fully readable.
  bool _ambientEnabled(BuildContext context) {
    return AppScope.of(context).petalAnimationEnabled;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = ShuoTokens.of(context);
    final isPaired = AppScope.of(context).hasActiveCoupleSpace;

    if (!isPaired) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: DreamySceneBackdrop(
              scene: DreamyScene.moonLake,
              motionEnabled: _ambientEnabled(context),
            ),
          ),
          Positioned.fill(
            child: AmbientEffectOverlay(
              config: AmbientPreset.calendar,
              enabled: _ambientEnabled(context),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  JournalPageHeading(
                    title: strings.calendarPageTitle,
                    subtitle: strings.brandSlogan,
                    // The moonlit-lake plate is a night scene in both themes.
                    onDarkBackground: true,
                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 18),
                  ),
                  // Let the moon and its reflection breathe in a clear band
                  // between the masthead and the card, instead of hiding the
                  // scene's only focal point behind a paper block.
                  const SizedBox(height: 96),
                  PageSurfaceCard(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                    child: _CalendarPendingEmptyState(strings: strings),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final visibleDays = strings.calendarVisibleDaysForMonth(_displayMonth);
    final now = DateTime.now();

    final entries = [..._anniversaries, ..._events.map(_recordToEntry)];
    final visibleCycleRecords = _visibleCycleRecords(AppScope.of(context));

    final filteredEntries = _filterEntries(entries);
    final filteredCycleRecords = _filterCycleRecords(visibleCycleRecords);

    final entriesByDay = _groupEntriesByDay(
      entries: filteredEntries,
      visibleDays: visibleDays,
    );
    final cycleRecordsByDay = _groupCycleRecordsByDay(
      records: filteredCycleRecords,
      visibleDays: visibleDays,
    );
    final selectedEntries =
        filteredEntries
            .where((entry) => entry.occursOn(_selectedDate!))
            .toList()
          ..sort(
            (left, right) => _occurrenceOnDay(
              left,
              _selectedDate!,
            ).compareTo(_occurrenceOnDay(right, _selectedDate!)),
          );
    final selectedCycleRecords =
        filteredCycleRecords
            .where((record) => _cycleOccursOn(record, _selectedDate!))
            .toList()
          ..sort(
            (left, right) =>
                left.periodStartDate.compareTo(right.periodStartDate),
          );
    final upcomingEntries = _getUpcomingEntries(filteredEntries, now);
    final nextAnniversary =
        _activeFilter == CalendarFilter.anniversary &&
            upcomingEntries.isNotEmpty
        ? upcomingEntries.first
        : null;

    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final calendarMetrics = _CalendarHeaderMetrics.forTextScale(
      textScale,
      weekCount: visibleDays.length ~/ 7,
    );
    final calendarCollapseDistance =
        calendarMetrics.maxExtent - calendarMetrics.minExtent;

    return Stack(
      children: [
        Positioned.fill(
          child: DreamySceneBackdrop(
            scene: DreamyScene.moonLake,
            motionEnabled: _ambientEnabled(context),
          ),
        ),
        // Matches the Us tab: the moon-lake indigo gets the same blush veil so
        // both night pages sit in one warm-plum family.
        Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(color: AppTheme.blush.withValues(alpha: 0.06)),
          ),
        ),
        // Three side-lane petals plus one or two soft glows, under the month
        // card. The moon-water shimmer lives in DreamySceneBackdrop, so this
        // layer only adds the approved ambient drift.
        Positioned.fill(
          child: AmbientEffectOverlay(
            config: AmbientPreset.calendar,
            enabled: _ambientEnabled(context),
          ),
        ),
        // Ambient drift now renders above the page: behind the opaque cards it
        // was effectively invisible (V016-E3 root cause). Its lanes live in the
        // outer margins, so dates, lunar labels and holidays stay untouched.
        RefreshIndicator(
          onRefresh: _onRefresh,
          child: CustomScrollView(
            key: const ValueKey('calendar-scroll-view'),
            controller: _calendarScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _CalendarMasthead(
                  key: _calendarMastheadKey,
                  strings: strings,
                  isDark: isDark,
                  onCreateReminder: () =>
                      _showCreateDialog(initialType: 'reminder'),
                  onCreateEvent: _showCreateDialog,
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _CalendarHeaderDelegate(
                  metrics: calendarMetrics,
                  displayMonth: _displayMonth,
                  visibleDays: visibleDays,
                  selectedDate: _selectedDate!,
                  entriesByDay: entriesByDay,
                  cycleRecordsByDay: cycleRecordsByDay,
                  onToggleExpanded: () =>
                      _toggleCalendarHeader(calendarCollapseDistance),
                  onSelectDate: _selectCalendarDay,
                  onPreviousMonth: _previousMonth,
                  onNextMonth: _nextMonth,
                  isDark: isDark,
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  tokens.gutter,
                  tokens.spaceMd,
                  tokens.gutter,
                  120,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Event type filter chips ──
                      CalendarFilterBar(
                        activeFilter: _activeFilter,
                        onSelected: (filter) {
                          setState(() => _activeFilter = filter);
                        },
                      ),
                      SizedBox(height: tokens.spaceSm),
                      _CalendarLegend(strings: strings, isDark: isDark),
                      SizedBox(height: tokens.spaceMd),
                      if (_loadFailed) ...[
                        JournalStateView.error(
                          compact: true,
                          title: strings.networkCheckConnectionError,
                          retryLabel: strings.authRetryLabel,
                          onRetry: () => _loadEvents(force: true),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── Selected date details ──
                      PageSectionHeader(
                        title: strings.calendarDetailsTitle,
                        onDarkBackground: true,
                      ),
                      const SizedBox(height: 10),
                      PageSurfaceCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                tokens.gutter,
                                tokens.spaceLg,
                                tokens.spaceSm,
                                tokens.spaceMd,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 50,
                                    height: 50,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: isDark
                                            ? [
                                                AppTheme.rose.withValues(
                                                  alpha: 0.22,
                                                ),
                                                Colors.white.withValues(
                                                  alpha: 0.03,
                                                ),
                                              ]
                                            : [
                                                AppTheme.blushMist,
                                                AppTheme.paper,
                                              ],
                                      ),
                                      border: Border.all(
                                        color: AppTheme.rose.withValues(
                                          alpha: isDark ? 0.28 : 0.3,
                                        ),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      '${_selectedDate!.day}'.padLeft(2, '0'),
                                      key: const ValueKey(
                                        'calendar-selected-date-label',
                                      ),
                                      style: AppTheme.displaySerif.copyWith(
                                        fontSize: 21,
                                        height: 1,
                                        color: isDark
                                            ? AppTheme.warmWhite90
                                            : AppTheme.roseInk,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          strings.formatCalendarDate(
                                            _selectedDate!,
                                            includeWeekday: true,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.typography.section
                                              .copyWith(
                                                height: 1.35,
                                                color: isDark
                                                    ? AppTheme.warmWhite90
                                                    : AppTheme.textPrimary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PageMastheadAction(
                                    key: const ValueKey(
                                      'calendar-create-reminder',
                                    ),
                                    icon: Icons.notifications_none_rounded,
                                    onPressed: () => _showCreateDialog(
                                      initialType: 'reminder',
                                    ),
                                    tooltip:
                                        strings.calendarCreateReminderTooltip,
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              child: PageDivider(),
                            ),
                            SizedBox(height: tokens.spaceXs),
                            if (selectedEntries.isEmpty &&
                                selectedCycleRecords.isEmpty)
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.gutter,
                                ),
                                child: _SelectedDayEmptyState(
                                  strings: strings,
                                  isDark: isDark,
                                  nextAnniversary: nextAnniversary,
                                  onViewNextAnniversary: nextAnniversary == null
                                      ? null
                                      : () => _selectCalendarDay(
                                          nextAnniversary.occurrence,
                                        ),
                                ),
                              )
                            else
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.gutter,
                                ),
                                child: Column(
                                  children: [
                                    ...selectedCycleRecords.map((record) {
                                      final isOwner =
                                          record.ownerProfileId ==
                                          AppScope.of(context).selfProfileId;
                                      return _SelectedCycleRecordCard(
                                        record: record,
                                        isDark: isDark,
                                        isOwner: isOwner,
                                        onEdit: isOwner
                                            ? () => _showCycleDialog(
                                                record: record,
                                              )
                                            : null,
                                        onDelete: isOwner
                                            ? () => _confirmDeleteCycleRecord(
                                                record,
                                              )
                                            : null,
                                      );
                                    }),
                                    ...selectedEntries.map(
                                      (entry) => _SelectedEntryCard(
                                        entry: entry,
                                        occurrence: _occurrenceOnDay(
                                          entry,
                                          _selectedDate!,
                                        ),
                                        isDark: isDark,
                                        onDelete:
                                            _eventCreators[entry.id] ==
                                                AppScope.of(
                                                  context,
                                                ).selfProfileId
                                            ? () => _confirmDeleteEvent(
                                                entry.id,
                                                entry.title,
                                              )
                                            : null,
                                        createdBy: _eventCreators[entry.id],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                tokens.gutter,
                                tokens.spaceMd,
                                tokens.gutter,
                                tokens.spaceLg,
                              ),
                              child: SizedBox(
                                width: double.infinity,
                                child: ShuoButton(
                                  key: const ValueKey(
                                    'calendar-arrange-together',
                                  ),
                                  label: strings.calendarArrangeTogether,
                                  icon: Icons.favorite_outline_rounded,
                                  onPressed: () => _showCreateDialog(),
                                  expand: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: tokens.space2xl),

                      // ── Upcoming events ──
                      PageSectionHeader(title: strings.calendarUpcomingTitle),
                      SizedBox(height: tokens.spaceMd),
                      if (upcomingEntries.isEmpty)
                        _UpcomingEmptyState(strings: strings, isDark: isDark)
                      else
                        Column(
                          children: [
                            for (final upcoming in upcomingEntries) ...[
                              _UpcomingEventCard(
                                entry: upcoming.entry,
                                occurrence: upcoming.occurrence,
                                isDark: isDark,
                                onDelete:
                                    _eventCreators[upcoming.entry.id] ==
                                        AppScope.of(context).selfProfileId
                                    ? () => _confirmDeleteEvent(
                                        upcoming.entry.id,
                                        upcoming.entry.title,
                                      )
                                    : null,
                                createdBy: _eventCreators[upcoming.entry.id],
                              ),
                              SizedBox(height: tokens.spaceSm),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  CalendarEntryData _recordToEntry(CalendarEventRecord record) {
    return CalendarEntryData(
      id: record.id,
      type: _parseEventType(record.eventType),
      title: record.title,
      description: record.description ?? '',
      startsAt: record.startsAt,
      repeatRule: _parseRecurrence(record.recurrence),
    );
  }

  CalendarEntryData _anniversaryToEntry(Map<String, dynamic> row) {
    return CalendarEntryData(
      id: row['id'] as String,
      type: CalendarEntryType.anniversary,
      title: row['title'] as String,
      description: '',
      startsAt: DateTime.parse(row['date'] as String),
      repeatRule: CalendarRepeatRule.yearly,
    );
  }

  CalendarEntryType _parseEventType(String type) {
    return switch (type) {
      'anniversary' => CalendarEntryType.anniversary,
      'date_plan' => CalendarEntryType.datePlan,
      'reminder' => CalendarEntryType.reminder,
      _ => CalendarEntryType.reminder,
    };
  }

  CalendarRepeatRule _parseRecurrence(String recurrence) {
    return switch (recurrence) {
      'yearly' => CalendarRepeatRule.yearly,
      _ => CalendarRepeatRule.none,
    };
  }

  List<CalendarEntryOccurrence> _getUpcomingEntries(
    List<CalendarEntryData> entries,
    DateTime reference,
  ) {
    final upcoming = [
      for (final entry in entries)
        if (entry.nextOccurrenceFrom(reference) case final occurrence?)
          CalendarEntryOccurrence(entry: entry, occurrence: occurrence),
    ];
    upcoming.sort((a, b) => a.occurrence.compareTo(b.occurrence));
    return upcoming;
  }

  Map<String, List<CalendarEntryData>> _groupEntriesByDay({
    required List<CalendarEntryData> entries,
    required List<DateTime> visibleDays,
  }) {
    final grouped = <String, List<CalendarEntryData>>{};

    for (final day in visibleDays) {
      final items = entries.where((entry) => entry.occursOn(day)).toList();
      if (items.isNotEmpty) {
        grouped[_dateKey(day)] = items;
      }
    }

    return grouped;
  }

  Map<String, List<CycleRecord>> _groupCycleRecordsByDay({
    required List<CycleRecord> records,
    required List<DateTime> visibleDays,
  }) {
    final grouped = <String, List<CycleRecord>>{};

    for (final day in visibleDays) {
      final items = records.where((record) => _cycleOccursOn(record, day));
      for (final item in items) {
        (grouped[_dateKey(day)] ??= []).add(item);
      }
    }

    return grouped;
  }

  bool _hasOverlappingCycleRecord({
    required String? ownerProfileId,
    required String? recordId,
    required DateTime startDate,
    required DateTime? endDate,
  }) {
    if (ownerProfileId == null) {
      return true;
    }
    final newStart = _dateOnly(startDate);
    final newEnd = _dateOnly(endDate ?? startDate);
    return _cycleRecords.any((record) {
      if (record.deletedAt != null ||
          record.ownerProfileId != ownerProfileId ||
          record.id == recordId) {
        return false;
      }
      final existingStart = _dateOnly(record.periodStartDate);
      final existingEnd = _dateOnly(
        record.periodEndDate ?? record.periodStartDate,
      );
      return !newStart.isAfter(existingEnd) && !newEnd.isBefore(existingStart);
    });
  }

  List<CycleRecord> _visibleCycleRecords(AppController controller) {
    final selfId = controller.selfProfileId;
    if (selfId == null) {
      return const [];
    }
    return _cycleRecords
        .where(
          (record) =>
              record.deletedAt == null &&
              (record.ownerProfileId == selfId || record.sharedWithPartner),
        )
        .where(
          (record) =>
              record.ownerProfileId == selfId ||
              record.ownerCycleSharingEnabled,
        )
        .toList();
  }

  List<CalendarEntryData> _filterEntries(List<CalendarEntryData> entries) {
    if (_activeFilter == CalendarFilter.all) return entries;
    final targetType = switch (_activeFilter) {
      CalendarFilter.anniversary => CalendarEntryType.anniversary,
      CalendarFilter.datePlan => CalendarEntryType.datePlan,
      CalendarFilter.reminder => CalendarEntryType.reminder,
      CalendarFilter.cycle => null,
      CalendarFilter.all => null,
    };
    if (targetType == null) return const [];
    return entries.where((e) => e.type == targetType).toList();
  }

  List<CycleRecord> _filterCycleRecords(List<CycleRecord> records) {
    if (_activeFilter == CalendarFilter.all ||
        _activeFilter == CalendarFilter.cycle) {
      return records;
    }
    return const [];
  }

  static bool _cycleOccursOn(CycleRecord record, DateTime day) {
    final date = _dateOnly(day);
    final start = _dateOnly(record.periodStartDate);
    final end = _dateOnly(record.periodEndDate ?? record.periodStartDate);
    return !date.isBefore(start) && !date.isAfter(end);
  }

  static DateTime _occurrenceOnDay(CalendarEntryData entry, DateTime day) {
    if (entry.repeatRule == CalendarRepeatRule.yearly) {
      return DateTime(
        day.year,
        day.month,
        day.day,
        entry.startsAt.hour,
        entry.startsAt.minute,
      );
    }

    return entry.startsAt;
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String _formatDateForStorage(DateTime value) {
    final normalized = _dateOnly(value);
    final month = normalized.month.toString().padLeft(2, '0');
    final day = normalized.day.toString().padLeft(2, '0');
    return '${normalized.year}-$month-$day';
  }

  String _formatDateLabel(BuildContext context, DateTime date) {
    return AppStrings.of(context).formatCalendarDate(_dateOnly(date));
  }
}

// ─── Month View ─────────────────────────────────────────────────────────

bool _sameCalendarDate(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;

class _CalendarHeaderMetrics {
  const _CalendarHeaderMetrics({
    required this.dayCellHeight,
    required this.toolbarHeight,
    required this.maxExtent,
    required this.minExtent,
  });

  static const double horizontalPadding = 16;
  static const double topPadding = 6;
  static const double cardPadding = 12;
  static const double surfaceBorder = 0.8;
  static const double titleToWeekdayGap = 8;
  static const double weekdayHeight = 22;
  static const double weekdayToGridGap = 6;
  static const double rowGap = 6;

  final double dayCellHeight;
  final double toolbarHeight;
  final double maxExtent;
  final double minExtent;

  static _CalendarHeaderMetrics forTextScale(
    double textScale, {
    required int weekCount,
  }) {
    final dayCellHeight = 56.0 + ((textScale - 1) * 50).clamp(0, 36).toDouble();
    final toolbarHeight = 56.0 + ((textScale - 1) * 24).clamp(0, 24).toDouble();
    final fixedHeight =
        topPadding +
        cardPadding * 2 +
        surfaceBorder * 2 +
        toolbarHeight +
        titleToWeekdayGap +
        weekdayHeight +
        weekdayToGridGap +
        0.5;
    final rowExtent = dayCellHeight + rowGap;
    return _CalendarHeaderMetrics(
      dayCellHeight: dayCellHeight,
      toolbarHeight: toolbarHeight,
      maxExtent: fixedHeight + rowExtent * weekCount,
      minExtent: fixedHeight + rowExtent,
    );
  }
}

class _CalendarMasthead extends StatelessWidget {
  const _CalendarMasthead({
    super.key,
    required this.strings,
    required this.isDark,
    required this.onCreateReminder,
    required this.onCreateEvent,
  });

  final AppStrings strings;
  final bool isDark;
  final VoidCallback onCreateReminder;
  final VoidCallback onCreateEvent;

  @override
  Widget build(BuildContext context) => JournalPageHeading(
    title: strings.calendarPageTitle,
    subtitle: strings.calendarPageSubtitle,
    // The moonlit-lake plate is a night scene in both themes.
    onDarkBackground: true,
    padding: const EdgeInsets.fromLTRB(20, 8, 14, 12),
    actions: [
      PageMastheadAction(
        icon: Icons.notifications_none_rounded,
        onPressed: onCreateReminder,
        tooltip: strings.calendarCreateReminderTooltip,
      ),
      const SizedBox(width: 6),
      PageMastheadAction(
        icon: Icons.add,
        onPressed: onCreateEvent,
        tooltip: strings.createCalendarEntrySection,
        filled: true,
      ),
    ],
  );
}

class _CalendarHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _CalendarHeaderDelegate({
    required this.metrics,
    required this.displayMonth,
    required this.visibleDays,
    required this.selectedDate,
    required this.entriesByDay,
    required this.cycleRecordsByDay,
    required this.onToggleExpanded,
    required this.onSelectDate,
    required this.isDark,
    this.onPreviousMonth,
    this.onNextMonth,
  });

  final _CalendarHeaderMetrics metrics;
  final DateTime displayMonth;
  final List<DateTime> visibleDays;
  final DateTime selectedDate;
  final Map<String, List<CalendarEntryData>> entriesByDay;
  final Map<String, List<CycleRecord>> cycleRecordsByDay;
  final VoidCallback onToggleExpanded;
  final ValueChanged<DateTime> onSelectDate;
  final bool isDark;
  final VoidCallback? onPreviousMonth;
  final VoidCallback? onNextMonth;

  @override
  double get maxExtent => metrics.maxExtent;

  @override
  double get minExtent => metrics.minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final tokens = ShuoTokens.of(context);
    final collapseRange = maxExtent - minExtent;
    final collapseProgress = collapseRange <= 0
        ? 1.0
        : (shrinkOffset / collapseRange).clamp(0.0, 1.0);

    return DecoratedBox(
      decoration: BoxDecoration(
        // The month card floats on its own margins. A full-width opaque strip
        // used to cut the moon and lake into two disconnected halves; now the
        // complete night scene remains visible around the card.
        color: Colors.transparent,
        boxShadow: overlapsContent || collapseProgress > 0.98
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : const [],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          _CalendarHeaderMetrics.horizontalPadding,
          _CalendarHeaderMetrics.topPadding,
          _CalendarHeaderMetrics.horizontalPadding,
          0,
        ),
        child: Container(
          decoration: BoxDecoration(
            // Opaque on purpose: the old 0.96 alpha panel let the moon
            // bleed through the dates and read as a glass artefact.
            color: isDark ? tokens.nightElevated : tokens.surface,
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            border: Border.all(
              color: isDark ? tokens.nightHairline : tokens.hairline,
              width: _CalendarHeaderMetrics.surfaceBorder,
            ),
            boxShadow: isDark ? tokens.elevation1 : tokens.elevation2,
          ),
          child: Padding(
            padding: const EdgeInsets.all(_CalendarHeaderMetrics.cardPadding),
            child: _CollapsingMonthView(
              displayMonth: displayMonth,
              visibleDays: visibleDays,
              selectedDate: selectedDate,
              entriesByDay: entriesByDay,
              cycleRecordsByDay: cycleRecordsByDay,
              collapseProgress: collapseProgress,
              toolbarHeight: metrics.toolbarHeight,
              onToggleExpanded: onToggleExpanded,
              onSelectDate: onSelectDate,
              onPreviousMonth: onPreviousMonth,
              onNextMonth: onNextMonth,
              isDark: isDark,
              dayCellHeight: metrics.dayCellHeight,
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _CalendarHeaderDelegate oldDelegate) {
    return metrics.dayCellHeight != oldDelegate.metrics.dayCellHeight ||
        metrics.maxExtent != oldDelegate.metrics.maxExtent ||
        metrics.minExtent != oldDelegate.metrics.minExtent ||
        displayMonth != oldDelegate.displayMonth ||
        visibleDays != oldDelegate.visibleDays ||
        selectedDate != oldDelegate.selectedDate ||
        entriesByDay != oldDelegate.entriesByDay ||
        cycleRecordsByDay != oldDelegate.cycleRecordsByDay ||
        isDark != oldDelegate.isDark;
  }
}

class _CollapsingMonthView extends StatelessWidget {
  const _CollapsingMonthView({
    required this.displayMonth,
    required this.visibleDays,
    required this.selectedDate,
    required this.entriesByDay,
    required this.cycleRecordsByDay,
    required this.collapseProgress,
    required this.onToggleExpanded,
    required this.onSelectDate,
    required this.isDark,
    required this.dayCellHeight,
    required this.toolbarHeight,
    this.onPreviousMonth,
    this.onNextMonth,
  });

  final DateTime displayMonth;
  final List<DateTime> visibleDays;
  final DateTime selectedDate;
  final Map<String, List<CalendarEntryData>> entriesByDay;
  final Map<String, List<CycleRecord>> cycleRecordsByDay;
  final double collapseProgress;
  final VoidCallback onToggleExpanded;
  final ValueChanged<DateTime> onSelectDate;
  final bool isDark;
  final double dayCellHeight;
  final double toolbarHeight;
  final VoidCallback? onPreviousMonth;
  final VoidCallback? onNextMonth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final isCollapsed = collapseProgress >= 0.99;

    return Column(
      children: [
        SizedBox(
          height: toolbarHeight,
          child: Row(
            children: [
              if (onPreviousMonth != null)
                _CalendarToolButton(
                  icon: Icons.chevron_left_rounded,
                  onPressed: onPreviousMonth!,
                  isDark: isDark,
                )
              else
                const SizedBox(width: 48),
              Expanded(
                child: Center(
                  child: Text(
                    strings.formatCalendarMonthYear(displayMonth),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displaySerif.copyWith(
                      fontSize: 20,
                      height: 1.1,
                      letterSpacing: 0.2,
                      color: isDark
                          ? AppTheme.warmWhite90
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
              if (onNextMonth != null)
                _CalendarToolButton(
                  icon: Icons.chevron_right_rounded,
                  onPressed: onNextMonth!,
                  isDark: isDark,
                )
              else
                const SizedBox(width: 48),
              const SizedBox(width: 4),
              _CalendarToolButton(
                key: const ValueKey('calendar-toggle-month-view'),
                icon: isCollapsed
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_up_rounded,
                onPressed: onToggleExpanded,
                tooltip: isCollapsed
                    ? strings.calendarExpandMonthLabel
                    : strings.calendarCollapseMonthLabel,
                isDark: isDark,
                quiet: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: _CalendarHeaderMetrics.titleToWeekdayGap),
        SizedBox(
          height: _CalendarHeaderMetrics.weekdayHeight,
          child: Row(
            children: [
              for (var index = 0; index < strings.weekLabels.length; index++)
                Expanded(
                  child: Center(
                    child: Text(
                      strings.weekLabels[index],
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        letterSpacing: 0.8,
                        height: 1,
                        fontWeight: index == 0
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: index == 6
                            ? (isDark
                                  ? AppTheme.darkBlushAccent.withValues(
                                      alpha: 0.9,
                                    )
                                  : AppTheme.roseDeep.withValues(alpha: 0.9))
                            : (isDark
                                  ? AppTheme.warmWhite60
                                  : (index == 0
                                        ? AppTheme.textPrimary
                                        : AppTheme.brown)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: _CalendarHeaderMetrics.weekdayToGridGap),
        Semantics(
          container: true,
          child: KeyedSubtree(
            key: ValueKey(
              isCollapsed ? 'calendar-week-view' : 'calendar-month-view',
            ),
            child: Column(
              children: [
                for (var index = 0; index < visibleDays.length; index += 7)
                  _CalendarWeekRow(
                    key: ValueKey('calendar-week-row-${index ~/ 7}'),
                    weekDays: visibleDays.sublist(index, index + 7),
                    displayMonth: displayMonth,
                    selectedDate: selectedDate,
                    entriesByDay: entriesByDay,
                    cycleRecordsByDay: cycleRecordsByDay,
                    collapseProgress: collapseProgress,
                    isDark: isDark,
                    cellHeight: dayCellHeight,
                    onSelectDate: onSelectDate,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Day Cell ───────────────────────────────────────────────────────────

class _CalendarToolButton extends StatelessWidget {
  const _CalendarToolButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.isDark,
    this.tooltip,
    this.quiet = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool isDark;
  final String? tooltip;

  /// Quiet buttons keep the 48dp hit area but drop the circled chrome, so the
  /// month title row reads as one title with two arrows instead of four discs.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final background = quiet
        ? Colors.transparent
        : (isDark
              ? Colors.white.withValues(alpha: 0.05)
              : AppTheme.warmGray50.withValues(alpha: 0.9));
    final foreground = quiet
        ? (isDark ? AppTheme.warmWhite60 : AppTheme.brown)
        : (isDark ? AppTheme.warmWhite90 : AppTheme.brown);

    final button = ShuoPressable(
      onTap: onPressed,
      semanticLabel: tooltip ?? '',
      minWidth: 48,
      minHeight: 48,
      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: background,
              shape: BoxShape.circle,
              border: Border.all(
                color: quiet
                    ? Colors.transparent
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : AppTheme.hairline),
                width: 0.8,
              ),
            ),
            child: Icon(icon, size: 20, color: foreground),
          ),
        ),
      ),
    );

    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class _CalendarWeekRow extends StatelessWidget {
  const _CalendarWeekRow({
    super.key,
    required this.weekDays,
    required this.displayMonth,
    required this.selectedDate,
    required this.entriesByDay,
    required this.cycleRecordsByDay,
    required this.collapseProgress,
    required this.isDark,
    required this.cellHeight,
    required this.onSelectDate,
  });

  final List<DateTime> weekDays;
  final DateTime displayMonth;
  final DateTime selectedDate;
  final Map<String, List<CalendarEntryData>> entriesByDay;
  final Map<String, List<CycleRecord>> cycleRecordsByDay;
  final double collapseProgress;
  final bool isDark;
  final double cellHeight;
  final ValueChanged<DateTime> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final isSelectedWeek = weekDays.any(
      (day) => _sameCalendarDate(day, selectedDate),
    );
    final easedProgress = Curves.easeOutCubic.transform(collapseProgress);
    final rowFactor = isSelectedWeek ? 1.0 : 1.0 - easedProgress;
    final row = Padding(
      padding: const EdgeInsets.only(bottom: _CalendarHeaderMetrics.rowGap),
      child: Stack(
        children: [
          _CycleBandRow(
            weekDays: weekDays,
            cycleRecordsByDay: cycleRecordsByDay,
            displayMonth: displayMonth,
            selectedDate: selectedDate,
            isDark: isDark,
            cellHeight: cellHeight,
          ),
          Row(
            children: [
              for (final day in weekDays)
                Expanded(
                  child: _DayCell(
                    date: day,
                    inMonth: day.month == displayMonth.month,
                    selected: _sameCalendarDate(day, selectedDate),
                    hasEntries: entriesByDay.containsKey(_dateKey(day)),
                    hasCycle: cycleRecordsByDay.containsKey(_dateKey(day)),
                    onTap: () => onSelectDate(day),
                    isDark: isDark,
                    height: cellHeight,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return IgnorePointer(
      ignoring: !isSelectedWeek && collapseProgress > 0.01,
      child: ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: rowFactor.clamp(0.0, 1.0),
          child: row,
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.inMonth,
    required this.selected,
    required this.hasEntries,
    required this.hasCycle,
    required this.onTap,
    required this.isDark,
    required this.height,
  });

  final DateTime date;
  final bool inMonth;
  final bool selected;
  final bool hasEntries;
  final bool hasCycle;
  final VoidCallback onTap;
  final bool isDark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    final isToday = _sameCalendarDate(date, DateTime.now());
    final china = ChinaCalendar.describe(date);
    final gridLabel = china.gridLabel;
    final semanticsLabel = gridLabel == null
        ? strings.formatCalendarDate(date, includeWeekday: true)
        : '${strings.formatCalendarDate(date, includeWeekday: true)}，$gridLabel';
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final textColor = selected
        ? colorScheme.onPrimary
        : (isDark
              ? (inMonth ? AppTheme.warmWhite90 : AppTheme.warmWhite60)
              : (inMonth ? AppTheme.textPrimary : AppTheme.warmGray400));
    final ringColor = isDark
        ? AppTheme.rose.withValues(alpha: 0.5)
        : AppTheme.rose.withValues(alpha: 0.42);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Semantics(
        button: true,
        selected: selected,
        label: semanticsLabel,
        onTap: onTap,
        excludeSemantics: true,
        child: ShuoPressable(
          key: ValueKey(
            'calendar-day-${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}',
          ),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          onTap: onTap,
          semanticLabel: semanticsLabel,
          minHeight: height,
          child: SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    color: selected ? colorScheme.primary : Colors.transparent,
                    border: !selected && isToday
                        ? Border.all(color: ringColor, width: 1)
                        : null,
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: colorScheme.primary.withValues(
                                alpha: 0.28,
                              ),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                              spreadRadius: -4,
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    '${date.day}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: textColor,
                      fontSize: 14.5,
                      fontWeight: selected || isToday
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                ChinaDayLabel(
                  day: china,
                  isDark: isDark,
                  selected: selected,
                  faded: !inMonth,
                ),
                const SizedBox(height: 1),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasEntries)
                        Icon(
                          Icons.favorite_rounded,
                          size: 8,
                          color: selected
                              ? colorScheme.onPrimary
                              : (isDark
                                    ? AppTheme.darkBlushAccent
                                    : colorScheme.primary),
                        ),
                      if (hasEntries && hasCycle) const SizedBox(width: 3),
                      if (hasCycle)
                        Container(
                          width: 10,
                          height: 3,
                          decoration: BoxDecoration(
                            color: selected
                                ? colorScheme.onPrimary.withValues(alpha: 0.8)
                                : _cycleMarkerColor(
                                    isDark,
                                  ).withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusFull,
                            ),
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
    );
  }
}

// ─── Cycle Band Row ──────────────────────────────────────────────────────

class _CycleBandRow extends StatelessWidget {
  const _CycleBandRow({
    required this.weekDays,
    required this.cycleRecordsByDay,
    required this.displayMonth,
    required this.selectedDate,
    required this.isDark,
    required this.cellHeight,
  });

  final List<DateTime> weekDays;
  final Map<String, List<CycleRecord>> cycleRecordsByDay;
  final DateTime displayMonth;
  final DateTime selectedDate;
  final bool isDark;
  final double cellHeight;

  @override
  Widget build(BuildContext context) {
    // Determine which days in this week row are cycle days (in current month).
    final cycleDays = <int>{};
    for (var i = 0; i < weekDays.length; i++) {
      final day = weekDays[i];
      if (day.month != displayMonth.month) continue;
      if (cycleRecordsByDay.containsKey(_dateKey(day))) {
        cycleDays.add(i);
      }
    }

    if (cycleDays.isEmpty) return const SizedBox.shrink();

    // Build segments: groups of consecutive cycle days.
    final segments = _buildSegments(cycleDays);

    final bandColor = _cycleMarkerColor(
      isDark,
    ).withValues(alpha: isDark ? 0.18 : 0.09);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: List.generate(7, (i) {
          final segment = _segmentForIndex(segments, i);
          if (segment == null) {
            return const Expanded(child: SizedBox.shrink());
          }

          final isStart = i == segment.start;
          final isEnd = i == segment.end;
          final isSingle = segment.isSingle;
          final isSelected = _sameDate(weekDays[i], selectedDate);

          // Don't show band when the day is selected.
          if (isSelected) {
            return const Expanded(child: SizedBox.shrink());
          }

          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Container(
                height: cellHeight - 20,
                decoration: BoxDecoration(
                  color: bandColor,
                  borderRadius: BorderRadius.horizontal(
                    left: isStart || isSingle
                        ? const Radius.circular(999)
                        : const Radius.circular(2),
                    right: isEnd || isSingle
                        ? const Radius.circular(999)
                        : const Radius.circular(2),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  /// Build consecutive segments from a set of day indices.
  static List<_CycleSegment> _buildSegments(Set<int> days) {
    if (days.isEmpty) return const [];
    final sorted = days.toList()..sort();
    final segments = <_CycleSegment>[];
    var start = sorted[0];
    var end = sorted[0];

    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i] == end + 1) {
        end = sorted[i];
      } else {
        segments.add(_CycleSegment(start, end));
        start = sorted[i];
        end = sorted[i];
      }
    }
    segments.add(_CycleSegment(start, end));
    return segments;
  }

  /// Find which segment (if any) contains the given index.
  static _CycleSegment? _segmentForIndex(List<_CycleSegment> segments, int i) {
    for (final seg in segments) {
      if (i >= seg.start && i <= seg.end) return seg;
    }
    return null;
  }

  static bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

class _CycleSegment {
  const _CycleSegment(this.start, this.end);

  final int start;
  final int end;

  bool get isSingle => start == end;
}

// ─── Filter Bar ──────────────────────────────────────────────────────────

class CalendarFilterBar extends StatelessWidget {
  const CalendarFilterBar({super.key,
    required this.activeFilter,
    required this.onSelected,
  });

  final CalendarFilter activeFilter;
  final ValueChanged<CalendarFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final tokens = ShuoTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final chips = <Widget>[
      for (final filter in const [
        CalendarFilter.all,
        CalendarFilter.anniversary,
        CalendarFilter.datePlan,
        CalendarFilter.reminder,
        CalendarFilter.cycle,
      ])
        _CalendarFilterPill(
          label: strings.calendarFilterLabel(filter),
          active: filter == activeFilter,
          dotColor: _dotColor(tokens, isDark, filter),
          onTap: () => onSelected(filter),
        ),
    ];

    // At large text sizes a single scrolling row would cut the last pill in
    // half at rest; wrap instead so every filter stays fully legible.
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    if (largeText) {
      return Wrap(spacing: 6, runSpacing: 6, children: chips);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Trailing room so the last pill can come fully into view instead of
      // ending flush against the screen edge.
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        children: [
          for (final (index, chip) in chips.indexed) ...[
            if (index > 0) const SizedBox(width: 6),
            chip,
          ],
        ],
      ),
    );
  }

  /// Dot keeps the filter's own colour identity even while the pill is filled,
  /// matching the legend below the row.
  static Color _dotColor(
    ShuoTokens tokens,
    bool isDark,
    CalendarFilter filter,
  ) => switch (filter) {
    CalendarFilter.all => tokens.goldSoft,
    CalendarFilter.anniversary => tokens.rose,
    CalendarFilter.datePlan => tokens.gold,
    CalendarFilter.reminder => tokens.success,
    CalendarFilter.cycle => isDark ? tokens.lavenderSoft : tokens.wine,
  };
}

/// Stadium pill: the cream chip is part of the page's visual language (it pairs
/// with the legend dots), so it stays — but it is rebuilt on tokens with a real
/// tap target instead of the stock [FilterChip].
class _CalendarFilterPill extends StatelessWidget {
  const _CalendarFilterPill({
    required this.label,
    required this.active,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = active ? Colors.white : t.ink;
    final fill = active
        ? t.rose
        : (isDark
              ? t.nightElevated.withValues(alpha: 0.45)
              : t.surface.withValues(alpha: 0.66));
    final border = active
        ? t.rose
        : (isDark ? t.nightHairline : t.hairline);

    return Semantics(
      selected: active,
      button: true,
      child: ShuoPressable(
        onTap: onTap,
        minHeight: t.tapTarget,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(t.radiusPill),
        child: AnimatedContainer(
          duration: t.durationBase,
          curve: t.curveStandard,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(t.radiusPill),
            border: Border.all(color: border, width: t.borderDefault),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? Colors.white.withValues(alpha: 0.85)
                      : dotColor,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  letterSpacing: 0.2,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
// ─── Selected Entry Card ────────────────────────────────────────────────

class _SelectedEntryCard extends StatelessWidget {
  const _SelectedEntryCard({
    required this.entry,
    required this.occurrence,
    required this.isDark,
    this.onDelete,
    this.createdBy,
  });

  final CalendarEntryData entry;
  final DateTime occurrence;
  final bool isDark;
  final VoidCallback? onDelete;
  final String? createdBy;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final colorScheme = theme.colorScheme;
    final showsTime = occurrence.hour != 0 || occurrence.minute != 0;

    return Container(
      key: ValueKey('calendar-detail-${entry.id}'),
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DetailIconDisc(
            icon: _iconForType(entry.type),
            color: _colorForType(entry.type),
            isDark: isDark,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        entry.title,
                        key: ValueKey('calendar-detail-title-${entry.id}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.displaySerif.copyWith(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: isDark
                              ? AppTheme.warmWhite90
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (onDelete != null)
                      Tooltip(
                        message: strings.calendarDeleteButton,
                        child: ShuoPressable(
                          onTap: onDelete,
                          semanticLabel: strings.calendarDeleteButton,
                          minWidth: 40,
                          minHeight: 40,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusFull,
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.delete_outline,
                              size: 19,
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.brown.withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (entry.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    entry.description,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isDark
                          ? AppTheme.warmWhite60
                          : colorScheme.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _MetaChip(label: strings.calendarTypeLabel(entry.type)),
                    _MetaChip(
                      label: strings.calendarRepeatLabel(entry.repeatRule),
                    ),
                    Text(
                      strings.formatCalendarDate(
                        occurrence,
                        includeTime: showsTime,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppTheme.warmWhite60
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (createdBy != null &&
                    AppScope.of(context).hasActiveCoupleSpace) ...[
                  const SizedBox(height: 6),
                  _buildAuthorLabel(context, createdBy!),
                ],
              ],
            ),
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

    return Text(
      strings.createdByLabel(name),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: isDark ? AppTheme.warmWhite60 : colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _SelectedCycleRecordCard extends StatelessWidget {
  const _SelectedCycleRecordCard({
    required this.record,
    required this.isDark,
    required this.isOwner,
    this.onEdit,
    this.onDelete,
  });

  final CycleRecord record;
  final bool isDark;
  final bool isOwner;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final colorScheme = theme.colorScheme;
    final start = strings.formatCalendarDate(record.periodStartDate);
    final end = record.periodEndDate == null
        ? null
        : strings.formatCalendarDate(record.periodEndDate!);
    final range = end == null
        ? start
        : '$start ${strings.cycleDateRangeSeparator} $end';

    return Container(
      key: ValueKey('cycle-detail-${record.id}'),
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DetailIconDisc(
            icon: Icons.water_drop_outlined,
            color: _cycleMarkerColor(isDark),
            isDark: isDark,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        strings.calendarTypeLabel(CalendarEntryType.cycle),
                        key: ValueKey('cycle-detail-title-${record.id}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.displaySerif.copyWith(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: isDark
                              ? AppTheme.warmWhite90
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (!isOwner) ...[
                      const SizedBox(width: 8),
                      _MetaChip(label: strings.cyclePartnerRecordLabel),
                    ],
                    if (onEdit != null)
                      Tooltip(
                        message: strings.profileEditLabel,
                        child: ShuoPressable(
                          onTap: onEdit,
                          semanticLabel: strings.profileEditLabel,
                          minWidth: 40,
                          minHeight: 40,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusFull,
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.edit_outlined,
                              size: 19,
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.brown.withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                    if (onDelete != null)
                      Tooltip(
                        message: strings.calendarDeleteButton,
                        child: ShuoPressable(
                          onTap: onDelete,
                          semanticLabel: strings.calendarDeleteButton,
                          minWidth: 40,
                          minHeight: 40,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusFull,
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.delete_outline,
                              size: 19,
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.brown.withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  range,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark
                        ? AppTheme.warmWhite60
                        : colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                if (record.note != null && record.note!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    record.note!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppTheme.warmWhite60
                          : colorScheme.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Selected Day Empty State ────────────────────────────────────────────

class _SelectedDayEmptyState extends StatelessWidget {
  const _SelectedDayEmptyState({
    required this.strings,
    required this.isDark,
    this.nextAnniversary,
    this.onViewNextAnniversary,
  });

  final AppStrings strings;
  final bool isDark;
  final CalendarEntryOccurrence? nextAnniversary;
  final VoidCallback? onViewNextAnniversary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = nextAnniversary;
    final hasNext = next != null;

    return Container(
      key: ValueKey(
        hasNext ? 'calendar-next-anniversary' : 'calendar-detail-empty',
      ),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? AppTheme.rose.withValues(alpha: 0.14)
                      : AppTheme.blushMist.withValues(alpha: 0.6),
                  border: Border.all(
                    color: AppTheme.blush.withValues(
                      alpha: isDark ? 0.24 : 0.6,
                    ),
                    width: 0.8,
                  ),
                ),
                child: Icon(
                  hasNext
                      ? Icons.favorite_outline_rounded
                      : Icons.mail_outline_rounded,
                  size: 24,
                  color: isDark ? AppTheme.darkBlushAccent : AppTheme.roseDeep,
                ),
              ),
              Positioned(
                right: -16,
                bottom: -8,
                child: BotanicalSprig(
                  size: 40,
                  opacity: isDark ? 0.4 : 0.36,
                  flip: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            hasNext
                ? strings.calendarNoAnniversaryOnDay
                : strings.calendarSelectedDayEmpty,
            textAlign: TextAlign.center,
            style: AppTheme.displaySerif.copyWith(
              fontSize: 17,
              height: 1.35,
              color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            strings.calendarArrangeTogether,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark
                  ? AppTheme.warmWhite60
                  : AppTheme.brown.withValues(alpha: 0.8),
              height: 1.5,
            ),
          ),
          if (hasNext) ...[
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.035)
                    : AppTheme.blushMist.withValues(alpha: 0.34),
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppTheme.blush.withValues(alpha: 0.32),
                  width: 0.7,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.calendarNextAnniversaryLabel,
                    style: AppTheme.labelOverline.copyWith(
                      fontSize: 9,
                      letterSpacing: 1.8,
                      color: isDark
                          ? AppTheme.champagne.withValues(alpha: 0.85)
                          : AppTheme.roseDeep.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    next.entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displaySerif.copyWith(
                      fontSize: 17,
                      height: 1.3,
                      color: isDark
                          ? AppTheme.warmWhite90
                          : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${strings.formatCalendarDate(next.occurrence, includeWeekday: true)}'
                    ' · ${strings.formatCountdownLabel(next.occurrence, DateTime.now())}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppTheme.warmWhite60
                          : AppTheme.brown.withValues(alpha: 0.85),
                      height: 1.5,
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ShuoButton(
                      key: const ValueKey('calendar-next-anniversary-view'),
                      label: strings.calendarViewNextAnniversary,
                      onPressed: onViewNextAnniversary,
                      variant: ShuoButtonVariant.ghost,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Upcoming Event Card ────────────────────────────────────────────────

class _UpcomingEventCard extends StatelessWidget {
  const _UpcomingEventCard({
    required this.entry,
    required this.occurrence,
    required this.isDark,
    this.onDelete,
    this.createdBy,
  });

  final CalendarEntryData entry;
  final DateTime occurrence;
  final bool isDark;
  final VoidCallback? onDelete;
  final String? createdBy;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final tokens = ShuoTokens.of(context);
    final showsTime = occurrence.hour != 0 || occurrence.minute != 0;

    final monthDay =
        '${occurrence.month.toString().padLeft(2, '0')}.'
        '${occurrence.day.toString().padLeft(2, '0')}';

    return Container(
      key: ValueKey('calendar-upcoming-${entry.id}'),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              color: isDark
                  ? AppTheme.rose.withValues(alpha: 0.12)
                  : AppTheme.blushMist.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color: AppTheme.blush.withValues(alpha: isDark ? 0.2 : 0.48),
                width: 0.7,
              ),
            ),
            child: Column(
              children: [
                Text(
                  monthDay,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.clip,
                  style: AppTheme.displaySerif.copyWith(
                    fontSize: 16,
                    height: 1.1,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.roseInk,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  strings.formatCountdownLabel(occurrence, DateTime.now()),
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    height: 1.3,
                    color: isDark
                        ? AppTheme.warmWhite60
                        : AppTheme.brown.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          _MetaChip(
                            label: strings.calendarTypeLabel(entry.type),
                            color: _colorForType(entry.type),
                          ),
                          if (entry.repeatRule == CalendarRepeatRule.yearly)
                            _MetaChip(
                              label: strings.calendarRepeatLabel(
                                entry.repeatRule,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onDelete != null)
                      Tooltip(
                        message: strings.calendarDeleteButton,
                        child: ShuoPressable(
                          onTap: onDelete,
                          semanticLabel: strings.calendarDeleteButton,
                          minWidth: 40,
                          minHeight: 40,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusFull,
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.delete_outline,
                              size: 19,
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.brown.withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
                  ),
                ),
                if (entry.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    entry.description,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isDark
                          ? AppTheme.warmWhite60
                          : AppTheme.brown.withValues(alpha: 0.82),
                      height: 1.55,
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                Text(
                  strings.formatCalendarDate(
                    occurrence,
                    includeWeekday: true,
                    includeTime: showsTime,
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? AppTheme.warmWhite60
                        : AppTheme.brown.withValues(alpha: 0.82),
                  ),
                ),
                if (createdBy != null &&
                    AppScope.of(context).hasActiveCoupleSpace) ...[
                  const SizedBox(height: 5),
                  _buildAuthorLabel(context, createdBy!),
                ],
              ],
            ),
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

    return Text(
      strings.createdByLabel(name),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: isDark ? AppTheme.warmWhite60 : colorScheme.onSurfaceVariant,
      ),
    );
  }
}

// ─── Calendar Pending Empty State ──────────────────────────────────────

class _CalendarPendingEmptyState extends StatelessWidget {
  const _CalendarPendingEmptyState({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? AppTheme.rose.withValues(alpha: 0.14)
                        : AppTheme.blushMist.withValues(alpha: 0.6),
                    border: Border.all(
                      color: AppTheme.blush.withValues(
                        alpha: isDark ? 0.24 : 0.55,
                      ),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(
                    Icons.calendar_month_outlined,
                    color: isDark
                        ? AppTheme.darkBlushAccent
                        : AppTheme.roseDeep,
                    size: 26,
                  ),
                ),
                Positioned(
                  right: -18,
                  bottom: -8,
                  child: BotanicalSprig(size: 42, opacity: isDark ? 0.4 : 0.36),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              strings.calendarNoEventsYet,
              textAlign: TextAlign.center,
              style: AppTheme.displaySerif.copyWith(
                fontSize: 18,
                height: 1.35,
                color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.invitePartnerToStartUsing,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppTheme.warmWhite60
                    : AppTheme.brown.withValues(alpha: 0.85),
                height: 1.55,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Upcoming Empty State ────────────────────────────────────────────────

class _UpcomingEmptyState extends StatelessWidget {
  const _UpcomingEmptyState({required this.strings, required this.isDark});

  final AppStrings strings;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : AppTheme.warmGray50,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : AppTheme.hairline,
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.mail_outline_rounded,
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                size: 20,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              strings.calendarNoEventsYet,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppTheme.warmWhite60
                    : AppTheme.brown.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Detail Icon Disc ───────────────────────────────────────────────────

class _DetailIconDisc extends StatelessWidget {
  const _DetailIconDisc({
    required this.icon,
    required this.color,
    required this.isDark,
  });

  final IconData icon;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final foreground = isDark
        ? Color.lerp(color, Colors.white, 0.32)!
        : Color.lerp(color, AppTheme.roseInk, 0.28)!;

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark
            ? color.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.72),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.26 : 0.35),
          width: 0.8,
        ),
      ),
      child: Icon(icon, size: 17, color: foreground),
    );
  }
}

// ─── Meta Chip ──────────────────────────────────────────────────────────

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final resolved = color ?? theme.colorScheme.primary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 4,
          height: 4,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: resolved.withValues(alpha: isDark ? 0.95 : 0.85),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: isDark
                ? AppTheme.warmWhite60
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontSize: 11.5,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}

// ─── Helpers ────────────────────────────────────────────────────────────

IconData _iconForType(CalendarEntryType type) {
  return switch (type) {
    CalendarEntryType.anniversary => Icons.favorite_rounded,
    CalendarEntryType.datePlan => Icons.event_available_outlined,
    CalendarEntryType.reminder => Icons.notifications_outlined,
    CalendarEntryType.cycle => Icons.water_drop_outlined,
  };
}

Color _colorForType(CalendarEntryType type) {
  return switch (type) {
    CalendarEntryType.anniversary => AppTheme.blush,
    CalendarEntryType.datePlan => AppTheme.gold,
    CalendarEntryType.reminder => AppTheme.sage,
    CalendarEntryType.cycle => AppTheme.berry,
  };
}

Color _cycleMarkerColor(bool isDark) =>
    isDark ? AppTheme.darkFog : AppTheme.berry;

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend({required this.strings, required this.isDark});

  final AppStrings strings;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    // The legend explains the day-cell markers themselves. Repeating the
    // filter names here only duplicated the chip row above the grid.
    final items = <(Color, String)>[
      (AppTheme.rose, strings.calendarLegendTodayMarker),
      (AppTheme.roseDeep, strings.calendarLegendEntryMarker),
      (AppTheme.wine, strings.calendarLegendCycleMarker),
    ];
    final labelStyle = TextStyle(
      fontSize: 10.5,
      height: 1.2,
      letterSpacing: 0.2,
      color: isDark ? AppTheme.warmWhite60 : AppTheme.warmGray600,
    );
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: item.$1,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.35)
                        : Colors.white.withValues(alpha: 0.75),
                    width: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(item.$2, style: labelStyle),
            ],
          ),
      ],
    );
  }
}
