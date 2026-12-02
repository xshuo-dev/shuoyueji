import 'package:between_us/data/models/entry_comment.dart';
import 'package:between_us/features/timeline/plans_notes_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('entry comment parses the shared row shape', () {
    final comment = EntryComment.fromJson({
      'id': 'c1',
      'couple_space_id': 'space-a',
      'entry_type': 'plan',
      'entry_id': 'plan-1',
      'author_profile_id': 'partner',
      'body': '一起去看海吧',
      'created_at': '2026-10-25T10:00:00.000Z',
      'deleted_at': null,
    });

    expect(comment.id, 'c1');
    expect(comment.entryType, 'plan');
    expect(comment.entryId, 'plan-1');
    expect(comment.body, '一起去看海吧');
    expect(comment.deletedAt, isNull);
    expect(comment.createdAt.isUtc, isTrue);
  });

  test('parseEntryComments keeps tombstones and keeps old comments first', () {
    final rows = [
      {
        'id': 'b',
        'couple_space_id': 'space-a',
        'entry_type': 'note',
        'entry_id': 'note-1',
        'author_profile_id': 'me',
        'body': 'second',
        'created_at': '2026-10-25T10:05:00.000Z',
      },
      {
        'id': 'x',
        'couple_space_id': 'space-a',
        'entry_type': 'note',
        'entry_id': 'note-1',
        'author_profile_id': 'partner',
        'body': '[deleted]',
        'created_at': '2026-10-25T10:02:00.000Z',
        'deleted_at': '2026-10-25T10:03:00.000Z',
      },
      {
        'id': 'a',
        'couple_space_id': 'space-a',
        'entry_type': 'note',
        'entry_id': 'note-1',
        'author_profile_id': 'partner',
        'body': 'first',
        'created_at': '2026-10-25T10:00:00.000Z',
      },
    ];

    final comments = parseEntryComments(rows);

    expect(comments.map((comment) => comment.id), ['a', 'x', 'b']);
    expect(comments.first.body, 'first');
    expect(comments[1].isDeleted, isTrue);
    expect(comments[1].body, '[deleted]');
  });

  test('reply fields round-trip and root comments are not replies', () {
    final root = EntryComment.fromJson({
      'id': 'root',
      'couple_space_id': 'space-a',
      'entry_type': 'note',
      'entry_id': 'note-1',
      'author_profile_id': 'b',
      'body': 'root',
      'created_at': '2026-10-26T09:00:00.000Z',
    });
    final reply = EntryComment.fromJson({
      'id': 'reply',
      'couple_space_id': 'space-a',
      'entry_type': 'note',
      'entry_id': 'note-1',
      'author_profile_id': 'a',
      'body': 'reply',
      'created_at': '2026-10-26T09:01:00.000Z',
      'parent_comment_id': 'root',
      'reply_to_profile_id': 'b',
    });

    expect(root.isReply, isFalse);
    expect(root.parentCommentId, isNull);
    expect(reply.isReply, isTrue);
    expect(reply.parentCommentId, 'root');
    expect(reply.replyToProfileId, 'b');
  });
}
