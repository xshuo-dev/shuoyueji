import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/backup_restore.dart';
import '../../data/backup_restore_plan.dart';
import '../../data/backup_restore_supabase.dart';
import '../../data/secure_backup.dart';
import '../../shared/widgets/page_states.dart';
import '../../shared/widgets/page_visual_language.dart';

/// Restores a `.syjbackup` file into the current couple space.
///
/// Flow: pick a file from the app's backups folder → enter password → decrypt
/// and verify → preview → confirm → write. Nothing is written before the user
/// has seen the preview and pressed the confirm button, and a failed run rolls
/// back what it created.
///
/// The file list comes from the app-owned `backups` directory (the same place
/// the encrypted export writes), so no new dependency or broad storage
/// permission is needed.
class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({
    super.key,
    this.reader,
    this.listFiles,
    this.readFile,
    this.restorerBuilder,
  });

  /// Injected in tests.
  final BackupReader? reader;

  /// Returns the candidate backup files, newest first. Injected in tests.
  final Future<List<RestoreFileCandidate>> Function()? listFiles;

  /// Reads the bytes of one listed file. Injected in tests so no real disk I/O
  /// runs inside the widget test clock.
  final Future<Uint8List> Function(RestoreFileCandidate file)? readFile;

  /// Injected in tests: builds the restorer for the active space.
  final BackupRestorer Function()? restorerBuilder;

  static const ValueKey<String> fileListKey = ValueKey('restore-file-list');
  static const ValueKey<String> passwordKey = ValueKey('restore-password-field');
  static const ValueKey<String> previewKey = ValueKey('restore-preview');
  static const ValueKey<String> confirmKey = ValueKey('restore-confirm');
  static const ValueKey<String> errorKey = ValueKey('restore-error');
  static const ValueKey<String> resultKey = ValueKey('restore-result');
  static const ValueKey<String> startKey = ValueKey('restore-start');

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

/// One selectable backup file.
class RestoreFileCandidate {
  const RestoreFileCandidate({
    required this.name,
    required this.path,
    required this.bytes,
    required this.modifiedAt,
  });

  final String name;
  final String path;
  final int bytes;
  final DateTime modifiedAt;
}

enum _Stage { idle, decrypting, preview, restoring, done, failed }

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final TextEditingController _password = TextEditingController();

  late final BackupReader _reader = widget.reader ?? BackupReader();

  _Stage _stage = _Stage.idle;
  List<RestoreFileCandidate>? _files;
  RestoreFileCandidate? _selected;
  Uint8List? _bytes;
  BackupRestorePlan? _plan;
  BackupRestoreReport? _report;
  String? _errorCode;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadFiles() async {
    try {
      final lister = widget.listFiles ?? _listFromBackupsDir;
      final files = await lister();
      if (!mounted) return;
      setState(() => _files = files);
    } catch (_) {
      if (!mounted) return;
      setState(() => _files = const <RestoreFileCandidate>[]);
    }
  }

  /// Lists the app's own `backups` folder. Read-only: nothing is deleted or
  /// moved, and only `.syjbackup` files are offered.
  Future<List<RestoreFileCandidate>> _listFromBackupsDir() async {
    final Directory root;
    try {
      root = await getApplicationDocumentsDirectory();
    } catch (_) {
      return const <RestoreFileCandidate>[];
    }
    final dir = Directory('${root.path}${Platform.pathSeparator}backups');
    if (!await dir.exists()) return const <RestoreFileCandidate>[];
    final out = <RestoreFileCandidate>[];
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      if (!entity.path.endsWith(kSecureBackupExtension)) continue;
      final stat = await entity.stat();
      out.add(
        RestoreFileCandidate(
          name: entity.uri.pathSegments.last,
          path: entity.path,
          bytes: stat.size,
          modifiedAt: stat.modified,
        ),
      );
    }
    out.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return out;
  }

  Future<void> _selectFile(RestoreFileCandidate file) async {
    try {
      final reader = widget.readFile ?? _readFromDisk;
      final bytes = await reader(file);
      if (!mounted) return;
      setState(() {
        _selected = file;
        _bytes = bytes;
        _stage = _Stage.idle;
        _errorCode = null;
        _plan = null;
        _report = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.failed;
        _errorCode = 'file_read_failed';
      });
    }
  }

  static Future<Uint8List> _readFromDisk(RestoreFileCandidate file) =>
      File(file.path).readAsBytes();

  Future<void> _decrypt() async {
    final bytes = _bytes;
    if (bytes == null) {
      setState(() => _errorCode = 'no_file');
      return;
    }
    setState(() {
      _stage = _Stage.decrypting;
      _errorCode = null;
      _plan = null;
      _report = null;
    });

    final result = _reader.load(password: _password.text, bytes: bytes);
    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _stage = _Stage.failed;
        _errorCode = result.errorCode ?? 'unknown';
      });
      return;
    }

    final scope = AppScope.of(context);
    final spaceId = scope.currentSpaceId;
    if (spaceId == null || spaceId.isEmpty) {
      setState(() {
        _stage = _Stage.failed;
        _errorCode = 'missing_couple_space';
      });
      return;
    }

    final restorer = widget.restorerBuilder?.call() ?? _defaultRestorer();
    final plan = await restorer.buildPlan(
      spaceId: spaceId,
      candidate: result.candidate!,
      invalidEntries: result.invalidEntries,
    );
    if (!mounted) return;
    setState(() {
      _stage = _Stage.preview;
      _plan = plan;
    });
  }

  BackupRestorer _defaultRestorer() => BackupRestorer(
    inventory: SupabaseRestoreInventory(),
    sink: SupabaseRestoreSink(),
  );

  Future<void> _confirmRestore() async {
    final plan = _plan;
    if (plan == null) return;
    final scope = AppScope.of(context);
    final spaceId = scope.currentSpaceId;
    final selfProfileId = scope.selfProfileId;
    if (spaceId == null || selfProfileId == null) {
      setState(() {
        _stage = _Stage.failed;
        _errorCode = 'missing_couple_space';
      });
      return;
    }

    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.isChinese ? '确认恢复备份？' : 'Restore this backup?'),
        content: Text(
          strings.isChinese
              ? '将写入 ${plan.totalToInsert} 条记录到当前情侣空间。'
                    '已存在的记录会被跳过，不会覆盖现有内容。'
              : '${plan.totalToInsert} record(s) will be added to this couple '
                    'space. Existing records are skipped, never overwritten.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.isChinese ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: BackupRestoreScreen.confirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.isChinese ? '开始恢复' : 'Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _stage = _Stage.restoring;
      _report = null;
      _errorCode = null;
    });

    final restorer = widget.restorerBuilder?.call() ?? _defaultRestorer();
    final report = await restorer.execute(
      plan: plan,
      selfProfileId: selfProfileId,
    );
    if (!mounted) return;
    setState(() {
      _report = report;
      _stage = report.isSuccess ? _Stage.done : _Stage.failed;
      if (!report.isSuccess) _errorCode = report.errorCode ?? 'restore_failed';
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
      height: 1.5,
    );
    final busy = _stage == _Stage.restoring || _stage == _Stage.decrypting;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.isChinese ? '恢复备份' : 'Restore backup'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          PageSurfaceCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.isChinese
                      ? '选择一份 .syjbackup 文件并输入当时设置的密码。'
                            '恢复前会先显示将要写入的内容，确认后才开始。'
                      : 'Choose a .syjbackup file and enter the password you set '
                            'when it was created. You will see exactly what will '
                            'be written before anything happens.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  strings.isChinese
                      ? '现有记录不会被覆盖：同一条记录已经存在时会跳过。'
                      : 'Existing records are never overwritten: a record that is '
                            'already present is skipped.',
                  style: muted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            strings.isChinese ? '本机备份文件' : 'Backups on this device',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          _fileSection(strings, theme, muted, isDark, busy),
          const SizedBox(height: 16),
          DialogFieldLabel(
            key: BackupRestoreScreen.passwordKey,
            text: strings.isChinese ? '备份密码' : 'Backup password',
          ),
          TextField(
            key: const ValueKey('restore-password-input'),
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: strings.isChinese
                  ? '输入备份时设置的密码'
                  : 'Password used for the backup',
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            key: const ValueKey('restore-decrypt'),
            onPressed: _bytes == null || busy ? null : _decrypt,
            child: _stage == _Stage.decrypting
                ? SavingState(label: strings.isChinese ? '正在校验…' : 'Verifying…')
                : Text(strings.isChinese ? '解密并预览' : 'Decrypt and preview'),
          ),
          if (_errorCode != null) ...[
            const SizedBox(height: 18),
            ErrorState(
              key: BackupRestoreScreen.errorKey,
              title: strings.isChinese ? '恢复失败' : 'Restore failed',
              message: _describeError(_errorCode!, strings),
              retryLabel: strings.isChinese ? '重试' : 'Retry',
              onRetry: busy ? null : _decrypt,
            ),
          ],
          if (_plan != null) ...[
            const SizedBox(height: 18),
            _PreviewCard(
              key: BackupRestoreScreen.previewKey,
              plan: _plan!,
              strings: strings,
              theme: theme,
              isDark: isDark,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: BackupRestoreScreen.startKey,
              onPressed: _stage == _Stage.preview && _plan!.hasAnythingToWrite
                  ? _confirmRestore
                  : null,
              child: _stage == _Stage.restoring
                  ? SavingState(
                      label: strings.isChinese ? '正在恢复…' : 'Restoring…',
                    )
                  : Text(
                      _plan!.hasAnythingToWrite
                          ? (strings.isChinese
                                ? '确认恢复 ${_plan!.totalToInsert} 条记录'
                                : 'Restore ${_plan!.totalToInsert} record(s)')
                          : (strings.isChinese
                                ? '没有需要写入的记录'
                                : 'Nothing to write'),
                    ),
            ),
          ],
          if (_report != null && _report!.isSuccess) ...[
            const SizedBox(height: 18),
            PageSurfaceCard(
              key: BackupRestoreScreen.resultKey,
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.isChinese ? '备份已恢复' : 'Backup restored',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _report!.inserted.entries
                        .where((entry) => entry.value > 0)
                        .map(
                          (entry) =>
                              '${_kindLabel(entry.key, strings)} ${entry.value}',
                        )
                        .join(' · '),
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.isChinese
                        ? '所有记录均已写入，并通过回来的校验。'
                        : 'Every record was written and re-checked after the run.',
                    style: muted,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fileSection(
    AppStrings strings,
    ThemeData theme,
    TextStyle? muted,
    bool isDark,
    bool busy,
  ) {
    final files = _files;
    if (files == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(strings.isChinese ? '正在查找备份…' : 'Looking for backups…', style: muted),
      );
    }
    if (files.isEmpty) {
      return PageSurfaceCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Text(
          strings.isChinese
              ? '这台设备上还没有加密备份。请先在上一个页面完成「加密导出」。'
              : 'No encrypted backup on this device yet. Create one with '
                    '"Encrypted export" first.',
          style: muted,
        ),
      );
    }
    return Column(
      key: BackupRestoreScreen.fileListKey,
      children: [
        for (final file in files)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PageSurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: InkWell(
                onTap: busy ? null : () => _selectFile(file),
                child: Row(
                  children: [
                    Icon(
                      _selected?.path == file.path
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: _selected?.path == file.path
                          ? AppTheme.roseDeep
                          : (isDark
                                ? AppTheme.warmWhite60
                                : AppTheme.brown),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(file.name, style: theme.textTheme.bodyMedium),
                          const SizedBox(height: 2),
                          Text(
                            '${_sizeLabel(file.bytes)} · ${_dateLabel(file.modifiedAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isDark
                                  ? AppTheme.warmWhite60
                                  : AppTheme.brown,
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
    );
  }

  static String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _dateLabel(DateTime at) {
    final local = at.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  String _kindLabel(RestoreKind kind, AppStrings strings) {
    if (!strings.isChinese) {
      return switch (kind) {
        RestoreKind.note => 'notes',
        RestoreKind.plan => 'plans',
        RestoreKind.comment => 'comments',
        RestoreKind.anniversary => 'anniversaries',
        RestoreKind.dailyQa => 'daily answers',
        RestoreKind.unknown => 'unknown',
      };
    }
    return switch (kind) {
      RestoreKind.note => '随记',
      RestoreKind.plan => '计划',
      RestoreKind.comment => '评论',
      RestoreKind.anniversary => '纪念日',
      RestoreKind.dailyQa => '每日问答',
      RestoreKind.unknown => '未知',
    };
  }

  String _describeError(String code, AppStrings strings) {
    final zh = strings.isChinese;
    return switch (code) {
      'emptyPassword' => zh ? '请先输入备份密码' : 'Enter the backup password first',
      'weakPassword' => zh ? '密码太短' : 'The password is too short',
      'passwordMismatch' => zh ? '两次输入的密码不一致' : 'The passwords do not match',
      'notABackup' => zh ? '这不是 Between Us 的备份文件' : 'Not a Between Us backup',
      'unsupportedVersion' => zh
          ? '备份版本过新或过旧，当前版本无法读取'
          : 'Unsupported backup version',
      'truncated' => zh ? '备份文件不完整或已损坏' : 'The backup file is incomplete',
      'authenticationFailed' => zh
          ? '密码错误，或文件已被篡改'
          : 'Wrong password, or the file was modified',
      'corruptPayload' => zh ? '备份内容损坏' : 'The backup contents are corrupt',
      'checksumMismatch' => zh
          ? '校验未通过：内容与记录的指纹不一致'
          : 'Checksum mismatch',
      'missingAttachment' => zh ? '备份中缺少图片附件' : 'Attachments are missing',
      'no_file' => zh ? '请先选择备份文件' : 'Choose a backup file first',
      'file_read_failed' => zh ? '无法读取该文件' : 'Could not read the file',
      'missing_couple_space' => zh
          ? '当前没有可写入的情侣空间'
          : 'No active couple space to restore into',
      'insert_failed' => zh
          ? '写入中途失败，本次写入的记录已回滚'
          : 'The write failed; this run was rolled back',
      'too_many_records' => zh
          ? '备份记录过多，请分批恢复'
          : 'Too many records to restore at once',
      _ => zh ? '恢复失败（$code）' : 'Restore failed ($code)',
    };
  }
}

/// Read-only summary of what a restore would write. Never shows record bodies.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    super.key,
    required this.plan,
    required this.strings,
    required this.theme,
    required this.isDark,
  });

  final BackupRestorePlan plan;
  final AppStrings strings;
  final ThemeData theme;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
      height: 1.5,
    );
    return PageSurfaceCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.isChinese ? '将要写入的内容' : 'What will be written',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            strings.isChinese
                ? '备份时间 ${_dateLabel(plan.exportedAt)}'
                : 'Backed up ${_dateLabel(plan.exportedAt)}',
            style: muted,
          ),
          const SizedBox(height: 12),
          for (final kind in plan.kinds)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _label(kind.kind),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    strings.isChinese
                        ? '新增 ${kind.toInsert} · 已存在 ${kind.alreadyPresent}'
                        : '${kind.toInsert} new · ${kind.alreadyPresent} present',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          if (plan.isForeignSpace) ...[
            const SizedBox(height: 10),
            Text(
              strings.isChinese
                  ? '注意：这份备份来自另一个情侣空间。'
                  : 'Note: this backup came from a different couple space.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.berry),
            ),
          ],
          if (plan.invalidEntries > 0) ...[
            const SizedBox(height: 8),
            Text(
              strings.isChinese
                  ? '${plan.invalidEntries} 条记录格式不完整，将跳过'
                  : '${plan.invalidEntries} malformed record(s) will be skipped',
              style: muted,
            ),
          ],
        ],
      ),
    );
  }

  String _label(RestoreKind kind) {
    if (!strings.isChinese) {
      return switch (kind) {
        RestoreKind.note => 'Notes',
        RestoreKind.plan => 'Plans',
        RestoreKind.comment => 'Comments',
        RestoreKind.anniversary => 'Anniversaries',
        RestoreKind.dailyQa => 'Daily answers',
        RestoreKind.unknown => 'Unknown',
      };
    }
    return switch (kind) {
      RestoreKind.note => '随记',
      RestoreKind.plan => '计划',
      RestoreKind.comment => '评论',
      RestoreKind.anniversary => '纪念日',
      RestoreKind.dailyQa => '每日问答',
      RestoreKind.unknown => '未知',
    };
  }

  static String _dateLabel(DateTime at) {
    final local = at.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
