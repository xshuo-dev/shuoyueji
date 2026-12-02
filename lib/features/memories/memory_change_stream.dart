import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Opens a broadcast stream that fires whenever one of the given tables changes
/// inside the couple space. Screens debounce the event and reload; the channel
/// is removed when the subscription is cancelled (screen disposed).
///
/// Returns an empty stream in tests / before Supabase is initialised, so screen
/// widgets can always call it safely and override it with an injected stream.
Stream<void> watchMemoryTables(String coupleSpaceId, List<String> tables) {
  final controller = StreamController<void>.broadcast();
  RealtimeChannel? channel;
  try {
    var next = Supabase.instance.client.channel(
      'memory-watch-$coupleSpaceId-${tables.join('_')}',
    );
    for (final table in tables) {
      next = next.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'couple_space_id',
          value: coupleSpaceId,
        ),
        callback: (_) {
          if (!controller.isClosed) controller.add(null);
        },
      );
    }
    channel = next.subscribe();
  } catch (_) {
    channel = null;
  }
  controller.onCancel = () {
    final subscribed = channel;
    if (subscribed == null) return;
    try {
      Supabase.instance.client.removeChannel(subscribed);
    } catch (_) {}
  };
  return controller.stream;
}

/// Debounces bursts of realtime events into a single reload.
class MemoryChangeDebouncer {
  MemoryChangeDebouncer(
    this._onChange, {
    this.delay = const Duration(milliseconds: 400),
  });

  final Future<void> Function() _onChange;
  final Duration delay;
  Timer? _timer;
  bool _running = false;

  void trigger() {
    _timer?.cancel();
    _timer = Timer(delay, () async {
      if (_running) return;
      _running = true;
      try {
        await _onChange();
      } finally {
        _running = false;
      }
    });
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
