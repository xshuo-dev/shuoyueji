import 'package:between_us/features/home/partner_activity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('combines partner plans, notes and comments newest first', () {
    final items = parsePartnerActivity(
      plans: [
        {'title': '一起去看海', 'created_at': '2026-10-25T10:00:00.000Z'},
      ],
      notes: [
        {'body': '第一次一起做饭，记下来。', 'authored_at': '2026-10-25T11:00:00.000Z'},
      ],
      comments: [
        {
          'body': '好呀',
          'entry_type': 'plan',
          'created_at': '2026-10-25T12:00:00.000Z',
        },
      ],
      isChinese: true,
    );

    expect(items.map((item) => item.type), ['comment', 'note', 'plan']);
    expect(items.first.preview, contains('评论了你的计划'));
    expect(items[1].preview, contains('随记'));
    expect(items[2].preview, contains('一起去看海'));
  });

  test('drops blank content and keeps previews short', () {
    final items = parsePartnerActivity(
      plans: [
        {'title': '   ', 'created_at': '2026-10-25T10:00:00.000Z'},
      ],
      notes: [
        {'body': 'x' * 120, 'authored_at': '2026-10-25T11:00:00.000Z'},
      ],
      comments: const [],
      isChinese: true,
    );

    expect(items.length, 1);
    expect(items.single.preview.length, lessThan(60));
    expect(items.single.preview, endsWith('…'));
  });

  test('local seen timestamp round-trips', () {
    final now = DateTime.utc(2026, 10, 25, 12, 30);
    final decoded = decodePartnerActivityTimestamp(
      encodePartnerActivityTimestamp(now),
    );
    expect(decoded?.toUtc(), now);
    expect(decodePartnerActivityTimestamp('not-json'), isNull);
  });
}
