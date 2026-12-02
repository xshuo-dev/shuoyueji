import 'dart:convert';

/// One unseen piece of content written by the partner.
class PartnerActivityItem {
  const PartnerActivityItem({
    required this.type,
    required this.preview,
    required this.createdAt,
  });

  /// `plan`, `note` or `comment`.
  final String type;
  final String preview;
  final DateTime createdAt;
}

/// Trims long content for the home reminder.
String _preview(String? raw, {int max = 46}) {
  final text = (raw ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return '';
  return text.length <= max ? text : '${text.substring(0, max)}…';
}

/// Combines partner plans, notes and comments into a newest-first reminder.
List<PartnerActivityItem> parsePartnerActivity({
  required List<Map<String, dynamic>> plans,
  required List<Map<String, dynamic>> notes,
  required List<Map<String, dynamic>> comments,
  required bool isChinese,
}) {
  final items = <PartnerActivityItem>[];

  for (final plan in plans) {
    final preview = _preview(plan['title'] as String?);
    final created = DateTime.tryParse((plan['created_at'] as String?) ?? '');
    if (preview.isEmpty || created == null) continue;
    items.add(
      PartnerActivityItem(
        type: 'plan',
        preview: isChinese ? '计划 · $preview' : 'Plan · $preview',
        createdAt: created,
      ),
    );
  }
  for (final note in notes) {
    final preview = _preview(note['body'] as String?);
    final created = DateTime.tryParse((note['authored_at'] as String?) ?? '');
    if (preview.isEmpty || created == null) continue;
    items.add(
      PartnerActivityItem(
        type: 'note',
        preview: isChinese ? '随记 · $preview' : 'Note · $preview',
        createdAt: created,
      ),
    );
  }
  for (final comment in comments) {
    final preview = _preview(comment['body'] as String?);
    final created = DateTime.tryParse((comment['created_at'] as String?) ?? '');
    if (preview.isEmpty || created == null) continue;
    final entryType = comment['entry_type'] == 'note' ? 'note' : 'plan';
    final target = entryType == 'note'
        ? (isChinese ? '随记' : 'note')
        : (isChinese ? '计划' : 'plan');
    items.add(
      PartnerActivityItem(
        type: 'comment',
        preview: isChinese
            ? '评论了你的$target · $preview'
            : 'Commented on your $target · $preview',
        createdAt: created,
      ),
    );
  }

  items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return items;
}

String encodePartnerActivityTimestamp(DateTime time) =>
    jsonEncode({'seen_at': time.toUtc().toIso8601String()});

DateTime? decodePartnerActivityTimestamp(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic> && decoded['seen_at'] is String) {
      return DateTime.tryParse(decoded['seen_at'] as String);
    }
  } catch (_) {
    // A corrupt local reminder timestamp should simply restart from "now".
  }
  return null;
}
