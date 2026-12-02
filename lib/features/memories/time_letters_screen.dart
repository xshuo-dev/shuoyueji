import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/models/memory_models.dart';
import 'memories_repository.dart';
import 'memory_change_stream.dart';

/// 时光信箱: write a letter for a future date, seal it, and only open it after
/// the server clock passes `deliver_at`. Sealed letters show metadata only.
class TimeLettersScreen extends StatefulWidget {
  const TimeLettersScreen({super.key, this.repository, this.changes});

  final MemoriesRepository? repository;
  final Stream<void>? changes;

  @override
  State<TimeLettersScreen> createState() => _TimeLettersScreenState();
}

class _TimeLettersScreenState extends State<TimeLettersScreen> {
  late final MemoriesRepository _repository;
  String? _spaceId;
  StreamSubscription<void>? _changeSubscription;
  MemoryChangeDebouncer? _debouncer;
  List<TimeLetter> _letters = const [];
  TimeLetterSummary? _summary;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseMemoriesRepository();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _startWatching(String spaceId) {
    if (_debouncer != null) return;
    _debouncer = MemoryChangeDebouncer(() async {
      if (mounted) await _load();
    });
    final stream =
        widget.changes ??
        watchMemoryTables(spaceId, const ['couple_time_letters']);
    _changeSubscription = stream.listen((_) => _debouncer?.trigger());
  }

  Future<void> _load() async {
    final controller = AppScope.read(context);
    _spaceId = controller.currentSpaceId;
    if (_spaceId == null) {
      setState(() => _loading = false);
      return;
    }
    _startWatching(_spaceId!);
    setState(() => _loading = true);
    try {
      final results = await Future.wait<Object>([
        _repository.fetchLetters(_spaceId!),
        _repository.fetchLetterSummary(_spaceId!),
      ]);
      if (!mounted) return;
      setState(() {
        _letters = results[0] as List<TimeLetter>;
        _summary = results[1] as TimeLetterSummary;
        _loading = false;
      });
    } on MemoryException {
      if (!mounted) return;
      setState(() => _loading = false);
      _showSnack(AppStrings.of(context).memoryLoadFailed);
    }
  }

  Future<void> _compose() async {
    final strings = AppStrings.of(context);
    final result = await showModalBottomSheet<_LetterDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppTheme.nightSurface
          : AppTheme.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _ComposeLetterSheet(strings: strings),
    );
    if (result == null || _spaceId == null) return;
    setState(() => _busy = true);
    try {
      await _repository.createLetter(
        coupleSpaceId: _spaceId!,
        body: result.body,
        title: result.title,
        deliverAt: result.deliverAt,
      );
      if (!mounted) return;
      _showSnack(strings.letterSavedLabel);
      await _load();
    } on MemoryException catch (error) {
      if (!mounted) return;
      _showSnack(
        error.kind == MemoryFailureKind.invalidInput
            ? strings.memorySaveAction
            : strings.memoryLoadFailed,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLetter(TimeLetter letter) async {
    final strings = AppStrings.of(context);
    if (letter.sealed) {
      _showSnack(strings.letterStillSealedLabel);
      return;
    }
    setState(() => _busy = true);
    try {
      final opened = letter.isOpened
          ? letter
          : await _repository.openLetter(letter.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _LetterDialog(letter: opened, strings: strings),
      );
      await _load();
    } on MemoryException catch (error) {
      if (!mounted) return;
      _showSnack(
        error.kind == MemoryFailureKind.letterStillSealed
            ? strings.letterStillSealedLabel
            : strings.memoryLoadFailed,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteLetter(TimeLetter letter) async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.bucketDeleteAction),
        content: Text(letter.title ?? strings.letterComposeAction),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.memoryCancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.bucketDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.deleteLetter(letter.id);
      if (!mounted) return;
      _showSnack(strings.memoryDeletedLabel);
      await _load();
    } on MemoryException {
      if (!mounted) return;
      _showSnack(strings.memoryLoadFailed);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  void dispose() {
    _changeSubscription?.cancel();
    _debouncer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.deepNight : AppTheme.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.timeLettersTitle),
            Text(
              strings.timeLettersSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('letter-compose-fab'),
        onPressed: _busy ? null : _compose,
        backgroundColor: AppTheme.roseDeep,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit_outlined),
        label: Text(strings.letterComposeAction),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.roseDeep,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 96),
                children: [
                  if (_summary != null) _SummaryRow(summary: _summary!),
                  const SizedBox(height: 14),
                  if (_letters.isEmpty)
                    _EmptyHint(
                      text: strings.letterEmpty,
                      isDark: isDark,
                      icon: Icons.mark_email_unread_outlined,
                    )
                  else
                    for (final letter in _letters)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _LetterTile(
                          key: ValueKey('letter-${letter.id}'),
                          letter: letter,
                          strings: strings,
                          isDark: isDark,
                          onOpen: () => _openLetter(letter),
                          onDelete: letter.isMine && !letter.isOpened
                              ? () => _deleteLetter(letter)
                              : null,
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.summary});

  final TimeLetterSummary summary;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (summary.sealedIncoming > 0)
          _SummaryChip(
            icon: Icons.lock_outline,
            label:
                '${strings.letterSealedIncoming(0).split(' · ').first} ×${summary.sealedIncoming}',
            isDark: isDark,
          ),
        if (summary.readyIncoming > 0)
          _SummaryChip(
            icon: Icons.mail_outline,
            label: '${strings.letterReadyLabel} ×${summary.readyIncoming}',
            isDark: isDark,
            highlighted: true,
          ),
        if (summary.opened > 0)
          _SummaryChip(
            icon: Icons.mark_email_read_outlined,
            label: '${strings.letterOpenedLabel} ×${summary.opened}',
            isDark: isDark,
          ),
      ],
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.isDark,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool isDark;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = highlighted
        ? (isDark ? AppTheme.champagne : AppTheme.roseDeep)
        : (isDark ? AppTheme.warmWhite60 : AppTheme.brown);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightMuted : AppTheme.paper,
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(label, style: theme.textTheme.bodySmall?.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _LetterTile extends StatelessWidget {
  const _LetterTile({
    super.key,
    required this.letter,
    required this.strings,
    required this.isDark,
    required this.onOpen,
    this.onDelete,
  });

  final TimeLetter letter;
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  int get _daysLeft {
    final diff = letter.deliverAt.difference(DateTime.now());
    return diff.isNegative ? 0 : diff.inDays + 1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sealed = letter.sealed;
    final ready = !sealed && !letter.isOpened;
    final icon = sealed
        ? Icons.lock_outline
        : (letter.isOpened
              ? Icons.mark_email_read_outlined
              : Icons.mail_outline);
    final subtitle = sealed
        ? (letter.isMine
              ? strings.letterSealedMine(_daysLeft)
              : strings.letterSealedIncoming(_daysLeft))
        : (letter.isOpened
              ? strings.letterOpenedLabel
              : strings.letterReadyLabel);
    return Material(
      color: isDark ? AppTheme.nightSurface : AppTheme.paper,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: ready || letter.isOpened ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Icon(
                icon,
                size: 22,
                color: ready
                    ? (isDark ? AppTheme.champagne : AppTheme.roseDeep)
                    : (isDark ? AppTheme.warmWhite60 : AppTheme.brown),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      letter.title ??
                          (letter.isMine
                              ? strings.letterComposeAction
                              : strings.timeLettersTitle),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: ready
                            ? (isDark ? AppTheme.champagne : AppTheme.roseDeep)
                            : (isDark ? AppTheme.warmWhite60 : AppTheme.brown),
                      ),
                    ),
                    if (letter.isOpened && (letter.body ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        letter.body!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                      ),
                    ],
                  ],
                ),
              ),
              if (ready)
                Icon(
                  Icons.chevron_right,
                  color: isDark ? AppTheme.champagne : AppTheme.roseDeep,
                ),
              if (onDelete != null)
                IconButton(
                  key: ValueKey('letter-delete-${letter.id}'),
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({
    required this.text,
    required this.isDark,
    required this.icon,
  });

  final String text;
  final bool isDark;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: [
          Icon(
            icon,
            size: 40,
            color: isDark ? AppTheme.warmWhite25 : AppTheme.blush,
          ),
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _LetterDraft {
  const _LetterDraft({required this.body, required this.deliverAt, this.title});

  final String body;
  final String? title;
  final DateTime deliverAt;
}

class _ComposeLetterSheet extends StatefulWidget {
  const _ComposeLetterSheet({required this.strings});

  final AppStrings strings;

  @override
  State<_ComposeLetterSheet> createState() => _ComposeLetterSheetState();
}

class _ComposeLetterSheetState extends State<_ComposeLetterSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  late DateTime _deliverAt = DateTime.now().add(const Duration(days: 30));

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deliverAt,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (picked == null) return;
    setState(() {
      _deliverAt = DateTime(picked.year, picked.month, picked.day, 9);
    });
  }

  void _submit() {
    final body = _bodyController.text.trim();
    if (body.isEmpty) return;
    final title = _titleController.text.trim();
    Navigator.of(context).pop(
      _LetterDraft(
        body: body,
        title: title.isEmpty ? null : title,
        deliverAt: _deliverAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateLabel =
        '${_deliverAt.year}.${_deliverAt.month.toString().padLeft(2, '0')}.${_deliverAt.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.blush,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              widget.strings.letterComposeAction,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('letter-title-field'),
              controller: _titleController,
              maxLength: 80,
              decoration: InputDecoration(
                hintText: widget.strings.letterTitleHint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('letter-body-field'),
              controller: _bodyController,
              maxLines: 6,
              maxLength: 4000,
              decoration: InputDecoration(
                hintText: widget.strings.letterBodyHint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('letter-deliver-picker'),
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text('${widget.strings.letterDeliverLabel} · $dateLabel'),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('letter-save-button'),
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.roseDeep,
                ),
                child: Text(widget.strings.letterSaveAction),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LetterDialog extends StatelessWidget {
  const _LetterDialog({required this.letter, required this.strings});

  final TimeLetter letter;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      backgroundColor: AppTheme.paper,
      title: Text(letter.title ?? strings.timeLettersTitle),
      content: SingleChildScrollView(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 420),
          builder: (context, value, child) =>
              Opacity(opacity: value, child: child),
          child: Text(
            letter.body ?? '',
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.8),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.memoryCancelAction),
        ),
      ],
    );
  }
}
