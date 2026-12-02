import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../shared/widgets/page_states.dart';
import 'export_flow.dart';

/// Settings entry that produces a private, user-triggered export.
///
/// The screen never uploads anything: it reads the couple's own records (paged
/// to the end), downloads their note images and writes one folder inside the
/// app documents directory, then shows where it is and whether it is complete.
class DataExportScreen extends StatefulWidget {
  const DataExportScreen({super.key, this.flow, this.now});

  final MemoryExportFlow? flow;
  final DateTime Function()? now;

  /// Visible for tests: lets a test replace the whole flow.
  static const ValueKey<String> startKey = ValueKey('data-export-start');
  static const ValueKey<String> confirmKey = ValueKey('data-export-confirm');
  static const ValueKey<String> resultKey = ValueKey('data-export-result');
  static const ValueKey<String> partialKey = ValueKey('data-export-partial');

  @override
  State<DataExportScreen> createState() => _DataExportScreenState();
}

class _DataExportScreenState extends State<DataExportScreen> {
  ExportOutcome? _outcome;
  bool _busy = false;

  AppStrings get _strings => AppStrings.of(context);

  Future<void> _confirmAndRun() async {
    if (_busy) return;
    final isChinese = _strings.isChinese;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(isChinese ? '导出你们的回忆' : 'Export your memories'),
        content: Text(
          isChinese
              ? '导出内容包含你们的随记、计划、评论、纪念日、每日问答历史与图片文件，'
                    '属于私密数据。\n'
                    '文件是**未加密**的普通文件，只保存在本机应用目录，不会上传到任何第三方。\n'
                    '请把它保存到你自己可控的位置；导出完成后你可以随时删除该文件夹。'
              : 'The export contains your notes, plans, comments, anniversaries, '
                    'daily-question history and image files — private data.\n'
                    'The files are plain (unencrypted) and stay in this device '
                    'only. They are never uploaded anywhere.\n'
                    'Keep them somewhere you control; you can delete the folder '
                    'at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isChinese ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: DataExportScreen.confirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isChinese ? '确认导出' : 'Export'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final spaceId = AppScope.of(context).currentSpaceId;
    if (spaceId == null || spaceId.isEmpty) {
      setState(() {
        _outcome = const ExportOutcome.failed('missing_couple_space');
      });
      return;
    }

    setState(() {
      _busy = true;
      _outcome = null;
    });
    final flow = widget.flow ?? MemoryExportFlow(clock: widget.now ?? DateTime.now);
    final outcome = await flow.run(
      spaceId: spaceId,
      selfProfileId: AppScope.of(context).selfProfileId,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isChinese = _strings.isChinese;
    return Scaffold(
      appBar: AppBar(title: Text(isChinese ? '导出数据' : 'Export data')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(
              isChinese
                  ? '把属于你们的回忆导出成可保存的文件。'
                  : 'Export your shared memories into files you can keep.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              isChinese
                  ? '这是一个未加密的高级导出：拿到文件的人可以直接读取正文、日期与图片路径。日常备份请优先使用「加密导出」。'
                  : 'This is an unencrypted advanced export: anyone who gets the '
                        'file can read the text, dates and image paths. Prefer '
                        '"Encrypted export" for everyday backups.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.roseInk,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isChinese
                  ? '包含：随记、计划、评论与回复、纪念日、每日问答历史，以及随记图片的原文件。\n'
                        '不包含：未解锁的每日问答伴侣答案、登录凭证与密钥、其他情侣的数据。'
                  : 'Includes: notes, plans, comments and replies, anniversaries, '
                        'daily-question history and the original note images.\n'
                        'Excludes: locked partner answers, credentials and keys, '
                        'other couples.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(
              isChinese
                  ? '导出文件是未加密的普通文件，只写在本机应用目录。建议导出后自行保存到安全位置，并删除本机副本。'
                  : 'The files are plain, unencrypted files written to this app '
                        'only. Move them somewhere safe, then delete the local copy.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.berry,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: DataExportScreen.startKey,
              onPressed: _busy ? null : _confirmAndRun,
              icon: const Icon(Icons.inventory_2_outlined),
              label: Text(
                _busy
                    ? (isChinese ? '正在导出…' : 'Exporting…')
                    : (isChinese ? '导出到本机' : 'Export on this device'),
              ),
            ),
            const SizedBox(height: 20),
            if (_busy) const SavingState(label: '正在整理回忆…'),
            if (_outcome != null) _buildOutcome(isChinese, _outcome!),
          ],
        ),
      ),
    );
  }

  Widget _buildOutcome(bool isChinese, ExportOutcome outcome) {
    if (!outcome.isSuccess) {
      return ErrorState(
        title: isChinese ? '导出失败' : 'Export failed',
        message: outcome.error == 'missing_couple_space'
            ? (isChinese ? '还没有绑定情侣空间' : 'No couple space yet')
            : (isChinese ? '请检查网络后重试' : 'Check your network and retry'),
        retryLabel: isChinese ? '重试' : 'Retry',
        onRetry: () => unawaited(_confirmAndRun()),
      );
    }
    final result = outcome.result!;
    final bundle = outcome.bundle!;
    final complete = outcome.isComplete;
    return Container(
      key: DataExportScreen.resultKey,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.blush.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.nightBorder.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            complete
                ? (isChinese ? '导出完成' : 'Export complete')
                : (isChinese ? '导出不完整' : 'Export incomplete'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: complete ? null : AppTheme.berry,
            ),
          ),
          if (!complete) ...[
            const SizedBox(height: 6),
            Text(
              key: DataExportScreen.partialKey,
              isChinese
                  ? '有些数据没有读完（见下方原因），这份导出不是全部回忆。'
                  : 'Some data could not be read (see below); this export is not '
                        'everything.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.berry,
              ),
            ),
          ],
          const SizedBox(height: 8),
          _line(isChinese ? '随记' : 'Notes', '${bundle.noteCount}'),
          _line(isChinese ? '计划' : 'Plans', '${bundle.planCount}'),
          _line(isChinese ? '评论' : 'Comments', '${bundle.commentCount}'),
          _line(isChinese ? '纪念日' : 'Anniversaries', '${bundle.anniversaryCount}'),
          _line(isChinese ? '每日问答' : 'Daily questions', '${bundle.dailyQaCount}'),
          _line(
            isChinese ? '图片' : 'Images',
            '${result.attachments.length}/${bundle.imageReferenceCount}',
          ),
          _line(
            isChinese ? '文件' : 'Files',
            'manifest.json + entries.json + ${result.attachments.length} (${result.totalBytes} B)',
          ),
          _line('sha256(entries.json)', result.entriesSha256),
          if (outcome.problems.isNotEmpty)
            _line(
              isChinese ? '问题' : 'Problems',
              outcome.problems.join(', '),
            ),
          const SizedBox(height: 8),
          SelectableText(
            result.directory,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
