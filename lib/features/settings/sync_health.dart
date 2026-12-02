import 'package:flutter/foundation.dart';

/// One row in the sync-health panel.
@immutable
class SyncHealthRow {
  const SyncHealthRow({
    required this.key,
    required this.label,
    required this.value,
    this.tone = SyncHealthTone.neutral,
  });

  final String key;
  final String label;
  final String value;
  final SyncHealthTone tone;
}

enum SyncHealthTone { neutral, good, warning }

/// The snapshot the panel renders. Built from local state only: no network
/// call, no token, no record body — the screen must never leak private text.
@immutable
class SyncHealthSummary {
  const SyncHealthSummary({required this.headline, required this.rows});

  final String headline;
  final List<SyncHealthRow> rows;

  bool get needsAttention =>
      rows.any((row) => row.tone == SyncHealthTone.warning);

  String? valueOf(String key) {
    for (final row in rows) {
      if (row.key == key) return row.value;
    }
    return null;
  }
}

/// Counters collected from the local stores before building the summary.
@immutable
class SyncHealthInput {
  const SyncHealthInput({
    this.pendingWrites = 0,
    this.failedWrites = 0,
    this.permanentFailures = 0,
    this.syncingWrites = 0,
    this.unsentDrafts = 0,
    this.pendingImageUploads = 0,
    this.failedImageUploads = 0,
    this.lastSyncedAt,
    this.now,
    this.queueUnreadable = false,
  });

  /// The local queue could not be read, so every counter below is unknown
  /// rather than zero. Nothing was written, so no queued text was lost.
  final bool queueUnreadable;

  final int pendingWrites;
  final int failedWrites;

  /// Entries that exhausted automatic retries. They are still stored on this
  /// device and need a manual retry or an explicit delete.
  final int permanentFailures;

  /// Entries a flush pass is replaying right now.
  final int syncingWrites;

  final int unsentDrafts;
  final int pendingImageUploads;
  final int failedImageUploads;
  final DateTime? lastSyncedAt;
  final DateTime? now;
}

/// Turns raw counters into a human summary.
///
/// Rules that matter for trust:
/// * a queue that is empty reads as healthy even when the network is down,
/// * retries that already failed at least three times read as "needs attention",
/// * the last-sync line never claims a time we do not actually have.
SyncHealthSummary buildSyncHealthSummary(
  SyncHealthInput input, {
  required bool isChinese,
}) {
  final now = input.now ?? DateTime.now();
  final pending = input.pendingWrites;
  final failed = input.failedWrites;
  final permanent = input.permanentFailures;
  final syncing = input.syncingWrites;
  final drafts = input.unsentDrafts;
  final imagePending = input.pendingImageUploads;
  final imageFailed = input.failedImageUploads;
  final unknown = input.queueUnreadable;

  final rows = <SyncHealthRow>[
    SyncHealthRow(
      key: 'pending-writes',
      label: isChinese ? '待同步记录' : 'Waiting to sync',
      value: unknown ? '—' : '$pending',
      tone: unknown
          ? SyncHealthTone.warning
          : (pending > 0 ? SyncHealthTone.warning : SyncHealthTone.good),
    ),
    SyncHealthRow(
      key: 'syncing-writes',
      label: isChinese ? '正在同步' : 'Syncing now',
      value: unknown ? '—' : '$syncing',
      tone: unknown
          ? SyncHealthTone.warning
          : (syncing > 0 ? SyncHealthTone.neutral : SyncHealthTone.good),
    ),
    SyncHealthRow(
      key: 'failed-writes',
      label: isChinese ? '多次失败（会自动重试）' : 'Failed retries (auto)',
      value: unknown ? '—' : '$failed',
      tone: unknown
          ? SyncHealthTone.warning
          : (failed > 0 ? SyncHealthTone.warning : SyncHealthTone.good),
    ),
    SyncHealthRow(
      key: 'permanent-failures',
      label: isChinese ? '需要你处理' : 'Needs your action',
      value: unknown ? '—' : '$permanent',
      tone: unknown
          ? SyncHealthTone.warning
          : (permanent > 0 ? SyncHealthTone.warning : SyncHealthTone.good),
    ),
    SyncHealthRow(
      key: 'drafts',
      label: isChinese ? '本地草稿' : 'Local drafts',
      value: '$drafts',
    ),
    SyncHealthRow(
      key: 'image-uploads',
      label: isChinese ? '图片上传' : 'Image uploads',
      value: imageFailed > 0
          ? (isChinese ? '$imagePending 待传 / $imageFailed 失败' : '$imagePending pending / $imageFailed failed')
          : '$imagePending',
      tone: imageFailed > 0
          ? SyncHealthTone.warning
          : (imagePending > 0 ? SyncHealthTone.neutral : SyncHealthTone.good),
    ),
    SyncHealthRow(
      key: 'last-sync',
      label: isChinese ? '最近同步' : 'Last synced',
      value: input.lastSyncedAt == null
          ? (isChinese ? '本次启动后尚未同步' : 'Not synced this session')
          : _relative(input.lastSyncedAt!, now, isChinese),
    ),
  ];

  final String headline;
  if (input.queueUnreadable) {
    // Never render "0" for a queue we could not read: that would claim the
    // device holds nothing when in fact the contents are unknown.
    headline = isChinese
        ? '暂时读不到本地的待同步队列；已排队的内容没有被删除'
        : 'The local sync queue cannot be read right now. Nothing was deleted.';
  } else if (permanent > 0) {
    headline = isChinese
        ? '有记录自动重试已停止，内容仍保存在本机，请手动重试或导出'
        : 'Automatic retries stopped. The text is still on this device — retry '
              'or copy it out.';
  } else if (failed > 0 || imageFailed > 0) {
    headline = isChinese
        ? '有记录多次同步失败，可以手动重试'
        : 'Some records failed repeatedly. You can retry manually.';
  } else if (pending > 0 || imagePending > 0 || syncing > 0) {
    headline = isChinese
        ? '有记录正在等待网络恢复后同步'
        : 'Some records are waiting for the network to come back.';
  } else {
    headline = isChinese ? '本地与云端已一致' : 'Local and cloud are in sync.';
  }

  return SyncHealthSummary(headline: headline, rows: List.unmodifiable(rows));
}

String _relative(DateTime at, DateTime now, bool isChinese) {
  final diff = now.difference(at);
  if (diff.isNegative || diff.inSeconds < 60) {
    return isChinese ? '刚刚' : 'just now';
  }
  if (diff.inMinutes < 60) {
    return isChinese ? '${diff.inMinutes} 分钟前' : '${diff.inMinutes} min ago';
  }
  if (diff.inHours < 24) {
    return isChinese ? '${diff.inHours} 小时前' : '${diff.inHours} h ago';
  }
  return isChinese ? '${diff.inDays} 天前' : '${diff.inDays} d ago';
}
