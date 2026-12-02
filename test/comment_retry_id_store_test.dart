import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:between_us/data/comment_retry_id_store.dart';

/// R5: the daily-question comment retry id must survive a process restart.
///
/// In-memory only, a kill between the insert and its response left the retry
/// with a fresh uuid and produced a duplicate comment.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('PrefsCommentRetryIdStore', () {
    test('a remembered id survives a new store instance', () async {
      final first = PrefsCommentRetryIdStore();
      await first.remember('space|2026-11-01|q1|user-a', 'id-1');

      // Simulates the app being killed and restarted.
      final revived = PrefsCommentRetryIdStore();

      expect(await revived.lookup('space|2026-11-01|q1|user-a'), 'id-1');
    });

    test('forget removes only that key', () async {
      final store = PrefsCommentRetryIdStore();
      await store.remember('k1', 'id-1');
      await store.remember('k2', 'id-2');

      await store.forget('k1');

      expect(await store.lookup('k1'), isNull);
      expect(await store.lookup('k2'), 'id-2');
    });

    test('an unknown key reads as null, not as an error', () async {
      final store = PrefsCommentRetryIdStore();
      expect(await store.lookup('never-seen'), isNull);
    });

    test('a corrupt blob degrades to no ids instead of crashing', () async {
      SharedPreferences.setMockInitialValues({
        PrefsCommentRetryIdStore.defaultKey: '{not json',
      });
      final store = PrefsCommentRetryIdStore();

      expect(await store.lookup('k1'), isNull);
    });

    test('the map is bounded so it cannot grow forever', () async {
      final store = PrefsCommentRetryIdStore(maxEntries: 3);
      for (var i = 0; i < 6; i++) {
        await store.remember('k$i', 'id-$i');
      }

      expect(await store.lookup('k0'), isNull, reason: 'oldest evicted');
      expect(await store.lookup('k5'), 'id-5');
    });

    test('re-remembering the same key replaces its id', () async {
      final store = PrefsCommentRetryIdStore();
      await store.remember('k1', 'old');
      await store.remember('k1', 'new');

      expect(await store.lookup('k1'), 'new');
    });

    test('the stored blob is plain key to id json', () async {
      final store = PrefsCommentRetryIdStore();
      await store.remember('k1', 'id-1');

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(PrefsCommentRetryIdStore.defaultKey);
      expect(raw, isNotNull);
      expect(jsonDecode(raw!), {'k1': 'id-1'});
    });
  });

  group('MemoryCommentRetryIdStore', () {
    test('behaves like the persistent one for a single run', () async {
      final store = MemoryCommentRetryIdStore();
      await store.remember('k1', 'id-1');
      expect(await store.lookup('k1'), 'id-1');
      await store.forget('k1');
      expect(await store.lookup('k1'), isNull);
    });
  });
}
