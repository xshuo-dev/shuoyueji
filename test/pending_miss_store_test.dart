import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:between_us/features/home/light_interactions_controller.dart';

/// The miss queue has the same data-safety contract as the outbox: an
/// unreadable blob must never be mistaken for "nothing queued", because the
/// next flush would then overwrite the user's queued misses with an empty list.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const space = 'space-a';
  const keyPrefix = 'light_miss_queue_v1_';

  PendingMiss miss(String id) => PendingMiss(
    clientRequestId: id,
    note: '鎯充綘 $id',
    createdAt: DateTime.utc(2026, 12, 2),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<SharedPreferences> prefs() => SharedPreferences.getInstance();

  test('an empty store reads as an empty queue, not a failure', () async {
    final store = PrefsPendingMissStore();
    expect(await store.read(space), isEmpty);
  });

  test('a corrupt blob reads as null and keeps the raw bytes', () async {
    SharedPreferences.setMockInitialValues({'$keyPrefix$space': '{not json'});
    final store = PrefsPendingMissStore();

    expect(await store.read(space), isNull);
    // The stored text was not replaced with "[]".
    expect((await prefs()).getString('$keyPrefix$space'), '{not json');
  });

  test('a non-list payload reads as null instead of empty', () async {
    SharedPreferences.setMockInitialValues({'$keyPrefix$space': '{"a":1}'});
    final store = PrefsPendingMissStore();

    expect(await store.read(space), isNull);
    expect((await prefs()).getString('$keyPrefix$space'), '{"a":1}');
  });

  test('a round trip preserves the queued misses', () async {
    final store = PrefsPendingMissStore();
    await store.write(space, [miss('m1'), miss('m2')]);

    final readBack = await store.read(space);
    expect(readBack, hasLength(2));
    expect(readBack!.first.clientRequestId, 'm1');
    expect(readBack.last.note, contains('m2'));
  });

  test('writing an empty list clears the key rather than storing "[]"',
      () async {
    final store = PrefsPendingMissStore();
    await store.write(space, [miss('m1')]);
    await store.write(space, const []);

    expect((await prefs()).getString('$keyPrefix$space'), isNull);
    expect(await store.read(space), isEmpty);
  });
}
