import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_controller.dart';
import '../../app/app_strings.dart';
import '../../app/app_theme.dart';
import '../memories/memories_repository.dart';
import 'longterm_repository.dart';

/// 回忆导出: a user-initiated JSON bundle signed by the server. The file is
/// written into the app documents directory; no third-party service is called.
class MemoryExportScreen extends StatefulWidget {
  const MemoryExportScreen({super.key, this.repository, this.writer});

  final LongTermRepository? repository;
  final MemoryExportWriter? writer;

  @override
  State<MemoryExportScreen> createState() => _MemoryExportScreenState();
}

class _MemoryExportScreenState extends State<MemoryExportScreen> {
  late final LongTermRepository _repository;
  late final MemoryExportWriter _writer;
  bool _exporting = false;
  String? _filePath;
  String? _checksum;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseLongTermRepository();
    _writer = widget.writer ?? MemoryExportWriter();
  }

  Future<void> _export() async {
    final strings = AppStrings.of(context);
    final spaceId = AppScope.read(context).currentSpaceId;
    if (spaceId == null) return;
    setState(() => _exporting = true);
    try {
      final bundle = await _repository.exportMemoryBundle(spaceId);
      final path = await _writer.write(bundle);
      if (!mounted) return;
      setState(() {
        _filePath = path;
        _checksum = bundle.checksumSha256;
      });
      _showSnack(strings.exportSuccess);
    } on MemoryException {
      if (!mounted) return;
      _showSnack(strings.exportFailed);
    } catch (_) {
      if (!mounted) return;
      _showSnack(strings.exportFailed);
    } finally {
      if (mounted) setState(() => _exporting = false);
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
            Text(strings.exportTitle),
            Text(
              strings.exportSubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
        children: [
          _InfoCard(text: strings.exportHint, isDark: isDark),
          const SizedBox(height: 10),
          _InfoCard(text: strings.exportSealedNote, isDark: isDark),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('export-generate-button'),
            onPressed: _exporting ? null : _export,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.roseDeep,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.ios_share_outlined),
            label: Text(strings.exportAction),
          ),
          if (_filePath != null) ...[
            const SizedBox(height: 20),
            _ResultCard(
              title: strings.exportPathLabel,
              value: _filePath!,
              isDark: isDark,
              trailing: IconButton(
                key: const ValueKey('export-copy-path'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _filePath!));
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 10),
            _ResultCard(
              title: strings.exportChecksumLabel,
              value: _checksum ?? '',
              isDark: isDark,
              mono: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.text, required this.isDark});

  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          height: 1.7,
          color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.title,
    required this.value,
    required this.isDark,
    this.trailing,
    this.mono = false,
  });

  final String title;
  final String value;
  final bool isDark;
  final Widget? trailing;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.nightSurface : AppTheme.paper,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: isDark ? AppTheme.warmWhite60 : AppTheme.brown,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  value,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: mono ? 'monospace' : null,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
