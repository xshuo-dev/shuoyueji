import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/write_outbox.dart';
import '../../shared/widgets/page_states.dart';
import '../timeline/plans_notes_repository.dart';
import 'sync_health.dart';

/// "Sync health" panel: shows what is queued locally and lets the user retry.
///
/// Everything rendered here comes from local counters. The panel never shows
/// record bodies, signed URLs, tokens or keys.
class SyncHealthScreen extends StatefulWidget {
  const SyncHealthScreen({
    super.key,
    this.inputBuilder,
    this.retryHook,
    this.now,
  });

  /// Injected in tests; production uses [_defaultInput].
  final Future<SyncHealthInput> Function(BuildContext context)? inputBuilder;

  /// Injected in tests; production fetches the timeline, which flushes the
  /// write outbox for the active space.
  final Future<void> Function(String spaceId)? retryHook;
  final DateTime Function()? now;

  @override
  State<SyncHealthScreen> createState() => _SyncHealthScreenState();
}

class _SyncHealthScreenState extends State<SyncHealthScreen> {
  SyncHealthSummary? _summary;
  bool _loading = true;
  bool _retrying = false;

  AppStrings get _strings => AppStrings.of(context);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final builder = widget.inputBuilder ?? _defaultInput;
    try {
      final input = await builder(context);
      if (!mounted) return;
      setState(() {
        _summary = buildSyncHealthSummary(
          input,
          isChinese: _strings.isChinese,
        );
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _summary = const SyncHealthSummary(
          headline: 'sync_health_unavailable',
          rows: [],
        );
        _loading = false;
      });
    }
  }

  Future<SyncHealthInput> _defaultInput(BuildContext context) async {
    final scope = AppScope.of(context);
    final outbox = WriteOutbox.shared;
    // `tryEntries` returns null when the queue could not be read. In that case
    // show the counters as unavailable rather than telling the user "0".
    final entries = await outbox.tryEntries();
    if (entries == null) {
      return _unavailableInput();
    }
    final mine = entries
        .where(
          (entry) =>
              (scope.selfProfileId == null ||
                  entry.userId == scope.selfProfileId) &&
              (scope.currentSpaceId == null ||
                  entry.spaceId == scope.currentSpaceId),
        )
        .toList();
    // `failed` counts automatic retries that have not exhausted yet; the
    // permanent bucket is separate so the panel can say "needs your action"
    // instead of implying the text is gone.
    final failed = mine
        .where((entry) => !entry.isPermanentFailure && entry.attempts >= 3)
        .length;
    final permanent = mine.where((entry) => entry.isPermanentFailure).length;
    final syncing = mine.where((entry) => outbox.isSyncing(entry.id)).length;
    return SyncHealthInput(
      pendingWrites: mine.length,
      failedWrites: failed,
      permanentFailures: permanent,
      syncingWrites: syncing,
      now: (widget.now ?? DateTime.now)(),
    );
  }

  /// The stored queue could not be read. Report that plainly: every counter is
  /// unknown, and nothing was lost because no write was attempted.
  SyncHealthInput _unavailableInput() {
    return SyncHealthInput(
      queueUnreadable: true,
      now: (widget.now ?? DateTime.now)(),
    );
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final scope = AppScope.of(context);
    final spaceId = scope.currentSpaceId;
    try {
      if (spaceId != null && spaceId.isNotEmpty) {
        // A manual retry is the user's explicit instruction, so it also
        // re-arms entries whose automatic retries were exhausted. Without this
        // a permanently failed write could never be recovered from the UI.
        await WriteOutbox.shared.resetAllPermanentFailures(
          userId: scope.selfProfileId,
          spaceId: spaceId,
        );
        // Replaying is a repository concern: fetching the timeline flushes the
        // outbox for this space, which re-authorizes every queued row through
        // RLS before it lands. No queued write is replayed against a space the
        // user has since left.
        await _retryHook(spaceId);
      }
    } catch (error) {
      debugPrint('[sync-health] retry failed: $error');
    }
    if (!mounted) return;
    setState(() => _retrying = false);
    await _load();
  }

  Future<void> _retryHook(String spaceId) {
    final hook = widget.retryHook;
    if (hook != null) return hook(spaceId);
    return SupabasePlansNotesRepository().fetchPlans(
      spaceId,
      limit: 1,
      offset: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isChinese = _strings.isChinese;
    return Scaffold(
      appBar: AppBar(title: Text(isChinese ? '同步健康' : 'Sync health')),
      body: SafeArea(
        child: _loading
            ? const LoadingState(label: '正在检查本地队列…')
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  Text(
                    key: const ValueKey('sync-health-headline'),
                    _summary?.headline ?? '',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  ...?_summary?.rows.map(_buildRow),
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    key: const ValueKey('sync-health-retry'),
                    onPressed: _retrying ? null : () => unawaited(_retry()),
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(
                      _retrying
                          ? (isChinese ? '正在重试…' : 'Retrying…')
                          : (isChinese ? '立即重试' : 'Retry now'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isChinese
                        ? '排队中的写入会在网络恢复、重新打开应用时自动重试；'
                              '离开情侣空间后，队列会立即清空。'
                        : 'Queued writes retry automatically when the network '
                              'returns or the app reopens. Leaving the couple '
                              'space clears the queue immediately.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildRow(SyncHealthRow row) {
    final color = switch (row.tone) {
      SyncHealthTone.warning => AppTheme.berry,
      SyncHealthTone.good => AppTheme.roseDeep,
      SyncHealthTone.neutral => AppTheme.warmWhite60,
    };
    return Padding(
      key: ValueKey('sync-health-${row.key}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(row.label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Text(
            row.value,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
