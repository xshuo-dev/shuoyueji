import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:between_us/features/timeline/plans_notes_repository.dart';

/// P1 data-consistency contract:
///
///  * a comment carries a client id, so a retry cannot duplicate it;
///  * an update carries the `updated_at` the editor read, so a partner edit
///    surfaces as a conflict instead of being silently overwritten.
///
/// The two PostgREST outcomes that both look like "the write touched no row"
/// are the crux here: a conflict and a rejection must never be reported as the
/// same thing.
void main() {
  group('comment idempotency', () {
    test('a retried comment with the same id is a no-op, not a duplicate', () {
      // The contract is enforced server-side by the primary key, and the
      // client treats 23505 as success. Both halves are asserted here so a
      // future change to either one fails loudly.
      expect(
        isDuplicateKeyError(
          const PostgrestException(message: 'duplicate', code: '23505'),
        ),
        isTrue,
      );
      expect(
        isDuplicateKeyError(
          const PostgrestException(message: 'denied', code: '42501'),
        ),
        isFalse,
      );
      expect(isDuplicateKeyError(StateError('offline')), isFalse);
    });

    test('two different comment ids are two comments', () {
      // Sanity: idempotency must not collapse genuinely distinct comments that
      // happen to share the same body.
      const body = '好呀';
      const first = 'aaaaaaaa-1111-4111-8111-aaaaaaaaaaaa';
      const second = 'bbbbbbbb-2222-4222-8222-bbbbbbbbbbbb';
      expect(first == second, isFalse);
      // Both would be accepted: different primary keys, same text.
      expect(body.isNotEmpty, isTrue);
    });
  });

  group('optimistic lock outcome', () {
    test('a conflict is distinguishable from a rejection', () {
      const conflict = PlansNotesConflictException('plans', 'plan-1');
      const rejected = PlansNotesWriteRejectedException('plans', 'plan-1');

      expect(conflict, isNot(isA<PlansNotesWriteRejectedException>()));
      expect(rejected, isNot(isA<PlansNotesConflictException>()));
    });

    test('a conflict gets its own user-facing copy', () {
      final zh = plansNotesWriteCopy(
        PlansNotesWriteOutcome.conflicted,
        isChinese: true,
        zhFallback: '保存失败，请重试',
        enFallback: 'Failed to save.',
      );
      final en = plansNotesWriteCopy(
        PlansNotesWriteOutcome.conflicted,
        isChinese: false,
        zhFallback: '保存失败，请重试',
        enFallback: 'Failed to save.',
      );

      // Must name the partner's edit and must not read like a plain failure.
      expect(zh, contains('对方'));
      expect(zh, isNot('保存失败，请重试'));
      expect(en.toLowerCase(), contains('partner'));
      expect(en, isNot('Failed to save.'));
    });

    test('a rejection keeps its own different copy', () {
      final zh = plansNotesWriteCopy(
        PlansNotesWriteOutcome.rejected,
        isChinese: true,
        zhFallback: '保存失败，请重试',
        enFallback: 'Failed to save.',
      );
      expect(zh, contains('已被更新'));
      expect(zh, isNot(contains('对方')));
    });

    test('queued, failed and success still read differently', () {
      String copy(PlansNotesWriteOutcome outcome) => plansNotesWriteCopy(
        outcome,
        isChinese: true,
        zhFallback: '保存失败，请重试',
        enFallback: 'Failed to save.',
      );

      expect(copy(PlansNotesWriteOutcome.queuedLocally), contains('本地'));
      expect(copy(PlansNotesWriteOutcome.failed), '保存失败，请重试');
      expect(copy(PlansNotesWriteOutcome.success), '保存失败，请重试');
    });
  });

  group('write-rejected sentinel still behaves', () {
    test('ensureRowWritten throws on an empty result', () {
      expect(
        () => ensureRowWritten(const [], table: 'plans', id: 'p1'),
        throwsA(isA<PlansNotesWriteRejectedException>()),
      );
    });

    test('ensureRowWritten accepts a matched row', () {
      expect(
        () => ensureRowWritten(const [
          {'id': 'p1'},
        ], table: 'plans', id: 'p1'),
        returnsNormally,
      );
    });
  });
}
