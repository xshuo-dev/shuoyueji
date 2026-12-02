import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../../data/secure_backup.dart';
import '../../shared/widgets/page_states.dart';
import '../../shared/widgets/page_visual_language.dart';
import 'secure_export_flow.dart';

/// Creates an encrypted `.syjbackup` file from the couple space.
///
/// The password only lives in memory for the duration of the export: it is
/// never written to disk, never logged, and cleared from the field controllers
/// as soon as the run finishes.
class SecureExportScreen extends StatefulWidget {
  const SecureExportScreen({super.key, this.flow, this.now});

  final EncryptedExportFlow? flow;
  final DateTime Function()? now;

  static const ValueKey<String> passwordKey = ValueKey(
    'secure-export-password',
  );
  static const ValueKey<String> confirmKey = ValueKey('secure-export-confirm');
  static const ValueKey<String> startKey = ValueKey('secure-export-start');
  static const ValueKey<String> resultKey = ValueKey('secure-export-result');
  static const ValueKey<String> errorKey = ValueKey('secure-export-error');

  @override
  State<SecureExportScreen> createState() => _SecureExportScreenState();
}

class _SecureExportScreenState extends State<SecureExportScreen> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  late final EncryptedExportFlow _flow =
      widget.flow ?? EncryptedExportFlow(clock: widget.now);

  bool _running = false;
  SecureExportOutcome? _outcome;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_running) return;
    final password = _password.text;
    final problem = _passwordProblem(password, _confirm.text);
    if (problem != null) {
      setState(() => _outcome = SecureExportOutcome.failed(problem));
      return;
    }
    final scope = AppScope.of(context);
    final spaceId = scope.currentSpaceId;
    final selfProfileId = scope.selfProfileId;
    setState(() {
      _running = true;
      _outcome = null;
    });
    SecureExportOutcome result;
    try {
      result = await _flow.run(
        spaceId: spaceId ?? '',
        password: password,
        selfProfileId: selfProfileId,
      );
    } catch (error) {
      // The flow is total, but an unexpected failure must still surface.
      result = SecureExportOutcome.failed('io_error');
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _outcome = result;
    });
    // The password is useless once the file exists; do not keep it around.
    _password.clear();
    _confirm.clear();
  }

  /// Returns a machine-readable problem key, or null when the input is fine.
  String? _passwordProblem(String password, String confirm) {
    final policy = validateBackupPassword(password);
    if (policy != null) return policy.name;
    if (password != confirm) return SecureBackupError.passwordMismatch.name;
    return null;
  }

  String _describe(String key, AppStrings strings) {
    final chinese = strings.isChinese;
    switch (key) {
      case 'emptyPassword':
        return chinese ? '请先设置一个备份密码' : 'Enter a backup password first';
      case 'weakPassword':
        return chinese
            ? '备份密码至少 $kMinBackupPasswordLength 个字符'
            : 'Use at least $kMinBackupPasswordLength characters';
      case 'passwordMismatch':
        return chinese ? '两次输入的密码不一致' : 'The passwords do not match';
      case 'incomplete':
        return chinese
            ? '导出未完成，没有生成备份文件'
            : 'The export was incomplete, so no file was written';
      case 'cancelled':
        return chinese ? '已取消导出' : 'Export cancelled';
      case 'storage_full':
        return chinese ? '设备存储空间不足' : 'Not enough free space';
      case 'missing_couple_space':
        return chinese ? '请先进入情侣空间' : 'Open a couple space first';
      case 'io_error':
        return chinese ? '写入备份文件失败' : 'Could not write the backup file';
      default:
        return chinese ? '导出失败：$key' : 'Export failed: $key';
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final outcome = _outcome;
    final result = outcome?.result;

    return Scaffold(
      appBar: AppBar(title: Text(strings.isChinese ? '加密导出' : 'Encrypted export')),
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
                      ? '备份包含随记、计划、评论、纪念日、每日问答历史与图片，全部加密后只保存在本机。'
                      : 'The backup covers notes, plans, comments, anniversaries, daily '
                            'answers and images, encrypted and kept on this device.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  strings.isChinese
                      ? '密码不会上传，也不会被保存。忘记密码将无法恢复这份备份。'
                      : 'The password is never uploaded or stored. Without it the '
                            'backup cannot be recovered.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          DialogFieldLabel(
            key: SecureExportScreen.passwordKey,
            text: strings.isChinese ? '备份密码' : 'Backup password',
          ),
          TextField(
              key: const ValueKey('secure-export-password-field'),
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
              hintText: strings.isChinese
                  ? '至少 $kMinBackupPasswordLength 个字符'
                  : 'At least $kMinBackupPasswordLength characters',
            ),
          ),
          const SizedBox(height: 14),
          DialogFieldLabel(
            key: SecureExportScreen.confirmKey,
            text: strings.isChinese ? '确认密码' : 'Confirm password',
          ),
          TextField(
              key: const ValueKey('secure-export-confirm-field'),
              controller: _confirm,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
              hintText: strings.isChinese ? '再输入一次' : 'Repeat the password',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: SecureExportScreen.startKey,
            onPressed: _running ? null : _start,
            child: _running
                ? SavingState(label: strings.isChinese ? '正在加密…' : 'Encrypting…')
                : Text(strings.isChinese ? '开始加密导出' : 'Start encrypted export'),
          ),
          if (outcome != null && !outcome.isSuccess) ...[
            const SizedBox(height: 18),
            ErrorState(
              key: SecureExportScreen.errorKey,
              title: strings.isChinese ? '导出失败' : 'Export failed',
              message: _describe(outcome.error ?? 'unknown', strings),
              retryLabel: strings.isChinese ? '重试' : 'Retry',
              onRetry: _running ? null : _start,
            ),
          ],
          if (result != null) ...[
            const SizedBox(height: 18),
            PageSurfaceCard(
              key: SecureExportScreen.resultKey,
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.isChinese ? '加密备份已保存' : 'Encrypted backup saved',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  _kv(strings, strings.isChinese ? '文件' : 'File', result.filePath),
                  _kv(
                    strings,
                    strings.isChinese ? '大小' : 'Size',
                    '${result.bytes} B',
                  ),
                  _kv(strings, 'SHA-256', result.sha256),
                  _kv(
                    strings,
                    strings.isChinese ? '记录' : 'Records',
                    result.counts.entries
                        .where((entry) => entry.value > 0)
                        .map((entry) => '${entry.key} ${entry.value}')
                        .join(' · '),
                  ),
                  _kv(
                    strings,
                    strings.isChinese ? '图片' : 'Images',
                    '${result.attachmentCount}',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.isChinese
                        ? '已用刚生成的密钥回读校验：文件可解密且内容完整。'
                        : 'Read back with the key that was just created: the file '
                              'decrypts and the contents check out.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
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

  Widget _kv(AppStrings strings, String key, String value) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              key,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
