import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Reads one line from stdin without echoing it back anywhere.
Future<String> readSecretLine() async {
  final buffer = <int>[];
  final done = Completer<String>();
  late final StreamSubscription<List<int>> subscription;
  subscription = stdin.listen((chunk) {
    for (final byte in chunk) {
      if (byte == 0x0A) {
        if (!done.isCompleted) {
          done.complete(utf8.decode(buffer, allowMalformed: true).trim());
        }
        unawaited(subscription.cancel());
        return;
      }
      if (byte != 0x0D) buffer.add(byte);
    }
  }, onDone: () {
    if (!done.isCompleted) {
      done.complete(utf8.decode(buffer, allowMalformed: true).trim());
    }
  });
  return done.future;
}
