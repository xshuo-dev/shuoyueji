import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/data/composer_draft_store.dart';

void main() {
  group('ComposerDraftStore', () {
    test('a saved draft is restored with its scope', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());

      await store.save('user-a|space-1|note', '周末想去看海');
      final draft = await store.read('user-a|space-1|note');

      expect(draft, isNotNull);
      expect(draft!.body, '周末想去看海');
      expect(draft.isEmpty, isFalse);
    });

    test('drafts are isolated per account and per space', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());

      await store.save('user-a|space-1|note', 'A 的草稿');
      await store.save('user-a|space-2|note', '另一个空间的草稿');
      await store.save('user-b|space-1|note', 'B 的草稿');

      expect((await store.read('user-a|space-1|note'))!.body, 'A 的草稿');
      expect((await store.read('user-a|space-2|note'))!.body, '另一个空间的草稿');
      expect((await store.read('user-b|space-1|note'))!.body, 'B 的草稿');
      expect(await store.read('user-b|space-2|note'), isNull);
    });

    test('a blank body clears the draft instead of storing noise', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());
      await store.save('scope', '有内容');
      await store.save('scope', '   ');

      expect(await store.read('scope'), isNull);
    });

    test('clear removes only the requested scope', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());
      await store.save('user-a|space-1|note', 'x');
      await store.save('user-a|space-1|plan', 'y');

      await store.clear('user-a|space-1|note');

      expect(await store.read('user-a|space-1|note'), isNull);
      expect((await store.read('user-a|space-1|plan'))!.body, 'y');
    });

    test('sign-out drops every draft of that account only', () async {
      final adapter = MemoryComposerDraftStore();
      final store = ComposerDraftStore(store: adapter);
      await store.save('user-a|space-1|note', 'A 的草稿');
      await store.save('user-a|account|plan', 'A 的计划草稿');
      await store.save('user-b|space-1|note', 'B 的草稿');

      await store.clearForUser('user-a');

      expect(await store.read('user-a|space-1|note'), isNull);
      expect(await store.read('user-a|account|plan'), isNull);
      expect((await store.read('user-b|space-1|note'))!.body, 'B 的草稿');
    });

    test('a corrupted value reads as no draft and never throws', () async {
      final adapter = MemoryComposerDraftStore(<String, String>{
        '${ComposerDraftStore.keyPrefix}scope': '{broken',
      });
      final store = ComposerDraftStore(store: adapter);

      expect(await store.read('scope'), isNull);
    });

    test('an empty body in storage is treated as no draft', () async {
      final adapter = MemoryComposerDraftStore(<String, String>{
        '${ComposerDraftStore.keyPrefix}scope': jsonEncode(<String, String>{
          'body': '   ',
          'saved_at': DateTime.utc(2026, 11, 2).toIso8601String(),
        }),
      });
      final store = ComposerDraftStore(store: adapter);

      expect(await store.read('scope'), isNull);
    });
  });

  group('ComposerDraftAutosaver', () {
    test('debounced typing lands on flush', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());
      final autosaver = ComposerDraftAutosaver(
        scope: 'user-a|space-1|note',
        store: store,
        delay: const Duration(milliseconds: 5),
      );
      addTearDown(autosaver.dispose);

      autosaver.onChanged('第一版');
      autosaver.onChanged('第二版');
      await autosaver.flush();

      expect((await store.read('user-a|space-1|note'))!.body, '第二版');
    });

    test('clear removes the draft after a successful send', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());
      final autosaver = ComposerDraftAutosaver(
        scope: 'scope',
        store: store,
        delay: const Duration(milliseconds: 5),
      );
      addTearDown(autosaver.dispose);
      autosaver.onChanged('写了一半');
      await autosaver.flush();
      expect(await store.read('scope'), isNotNull);

      await autosaver.clear();

      expect(await store.read('scope'), isNull);
    });

    test('a disposed autosaver stops writing', () async {
      final store = ComposerDraftStore(store: MemoryComposerDraftStore());
      final autosaver = ComposerDraftAutosaver(
        scope: 'scope',
        store: store,
        delay: const Duration(milliseconds: 5),
      );
      autosaver.onChanged('before dispose');
      autosaver.dispose();

      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(await store.read('scope'), isNull);
    });
  });
}
