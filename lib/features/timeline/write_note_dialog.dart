import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/app_theme.dart';
import '../../data/composer_draft_store.dart';
import 'note_media.dart';
import 'plans_notes_repository.dart';

class WriteNoteDialog extends StatefulWidget {
  const WriteNoteDialog({
    super.key,
    required this.isChinese,
    required this.onSubmit,
    this.initialBody = '',
    this.heading,
    this.submitLabel,
    this.isEditing = false,
    this.allowImages = true,
    this.draftScope,
  });

  final bool isChinese;
  final Future<PlansNotesWriteOutcome> Function(String body, List<XFile> images)
  onSubmit;
  final String initialBody;
  final String? heading;
  final String? submitLabel;
  final bool isEditing;
  final bool allowImages;

  /// `<userId>|<spaceId>|note`. When set, the composer remembers a half-written
  /// note across app restarts; it is scoped per account so a shared phone never
  /// restores someone else's text.
  final String? draftScope;

  @override
  State<WriteNoteDialog> createState() => _WriteNoteDialogState();
}

class _WriteNoteDialogState extends State<WriteNoteDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialBody,
  );
  final ImagePicker _picker = ImagePicker();
  final List<XFile> _images = [];
  bool _submitting = false;
  ComposerDraftAutosaver? _autosaver;

  @override
  void initState() {
    super.initState();
    final scope = widget.draftScope;
    // Editing an existing note restores the stored body, not a draft.
    if (scope == null || widget.isEditing) return;
    final autosaver = ComposerDraftAutosaver(scope: scope);
    _autosaver = autosaver;
    _controller.addListener(() => autosaver.onChanged(_controller.text));
    unawaited(_restoreDraft(scope));
  }

  Future<void> _restoreDraft(String scope) async {
    final draft = await ComposerDraftStore.shared.read(scope);
    if (!mounted || draft == null) return;
    if (_controller.text.trim().isNotEmpty) return;
    setState(() => _controller.text = draft.body);
    _showMessage(
      widget.isChinese ? '已恢复上次未写完的内容' : 'Restored your unsent draft.',
    );
  }

  @override
  void dispose() {
    final autosaver = _autosaver;
    if (autosaver != null) {
      // Persist whatever is on screen when the dialog is dismissed.
      unawaited(autosaver.flush());
      autosaver.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickImages() async {
    if (_submitting || _images.length >= maxNoteImages) return;
    final remaining = maxNoteImages - _images.length;
    try {
      final picked = await _picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        limit: remaining,
        requestFullMetadata: false,
      );
      if (picked.isEmpty) return;
      final supported = picked
          .where((file) => isSupportedNoteImagePath(file.path))
          .take(remaining)
          .toList();
      final skipped = picked.length - supported.length;
      if (!mounted) return;
      setState(() => _images.addAll(supported));
      if (skipped > 0) {
        _showMessage(
          widget.isChinese
              ? '已忽略 $skipped 张不支持的图片'
              : 'Skipped $skipped unsupported image(s).',
        );
      }
    } catch (e) {
      debugPrint('[PlansNotes] pick images failed: $e');
      if (!mounted) return;
      _showMessage(
        widget.isChinese
            ? '打开相册失败，请重试'
            : 'Could not open the gallery. Please try again.',
      );
    }
  }

  Future<void> _submit() async {
    if (!canPublishNote(body: _controller.text, imageCount: _images.length)) {
      _showMessage(
        widget.isChinese ? '写点文字或选一张图片' : 'Add some text or a photo first.',
      );
      return;
    }
    setState(() => _submitting = true);
    final outcome = await widget.onSubmit(
      _controller.text,
      List<XFile>.of(_images),
    );
    if (!mounted) return;
    if (outcome == PlansNotesWriteOutcome.success) {
      await _autosaver?.clear();
      if (!mounted) return;
      Navigator.of(context).pop();
      return;
    }
    if (outcome == PlansNotesWriteOutcome.queuedLocally) {
      // The note is durable in the local outbox. Clearing the draft here is
      // safe because the text now lives in the queue, and the user is told
      // exactly where it went.
      await _autosaver?.clear();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final copy = plansNotesWriteCopy(
        outcome,
        isChinese: widget.isChinese,
        zhFallback: '',
        enFallback: '',
      );
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(copy)));
      return;
    }
    setState(() => _submitting = false);
    _showMessage(
      plansNotesWriteCopy(
        outcome,
        isChinese: widget.isChinese,
        zhFallback: widget.isEditing ? '保存失败，请重试' : '发送失败，请重试',
        enFallback: widget.isEditing
            ? 'Failed to save. Please try again.'
            : 'Failed to send. Please try again.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AlertDialog(
      title: Text(
        widget.heading ?? (widget.isChinese ? '写随记' : 'Write a note'),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _controller,
                decoration: InputDecoration(
                  hintText: widget.isChinese
                      ? '想到什么就留一点...'
                      : 'Leave a little something...',
                  hintStyle: AppTheme.displaySerif.copyWith(
                    fontSize: 15,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.34),
                  ),
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : AppTheme.hairline,
                      width: 1,
                    ),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: AppTheme.blush.withValues(alpha: 0.9),
                      width: 1.2,
                    ),
                  ),
                ),
                style: AppTheme.displaySerif.copyWith(
                  fontSize: 15.5,
                  height: 1.6,
                  color: isDark ? AppTheme.warmWhite90 : AppTheme.textPrimary,
                ),
                autofocus: true,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
              ),
              if (widget.allowImages) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.isChinese ? '图片（可选）' : 'Photos (optional)',
                        style: AppTheme.labelOverline.copyWith(
                          fontSize: 11,
                          letterSpacing: 1.1,
                          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                        ),
                      ),
                    ),
                    Text(
                      '${_images.length}/$maxNoteImages',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: isDark
                            ? AppTheme.warmWhite60
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var index = 0; index < _images.length; index++)
                      _NoteDraftImageTile(
                        file: _images[index],
                        onRemove: _submitting
                            ? null
                            : () => setState(() => _images.removeAt(index)),
                      ),
                    if (_images.length < maxNoteImages)
                      _AddNoteImageTile(
                        onTap: _submitting ? null : _pickImages,
                        label: widget.isChinese ? '添加图片' : 'Add photo',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.isChinese ? '取消' : 'Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.submitLabel ?? (widget.isChinese ? '发送' : 'Send')),
        ),
      ],
    );
  }
}

class _NoteDraftImageTile extends StatelessWidget {
  const _NoteDraftImageTile({required this.file, this.onRemove});

  final XFile file;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              child: Image.file(
                File(file.path),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => ColoredBox(
                  color: colorScheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : AppTheme.blush.withValues(alpha: 0.55),
                    width: 0.9,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 3,
            right: 3,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.7),
                    width: 0.8,
                  ),
                ),
                child: const Icon(Icons.close, size: 13, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddNoteImageTile extends StatelessWidget {
  const _AddNoteImageTile({required this.onTap, required this.label});

  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.045)
              : AppTheme.blushMist.withValues(alpha: 0.38),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : AppTheme.blush.withValues(alpha: 0.62),
            width: 0.9,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: 21,
              color: isDark ? AppTheme.darkBlushAccent : AppTheme.roseDeep,
            ),
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 0.2,
                  color: isDark ? AppTheme.warmWhite60 : AppTheme.roseInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
