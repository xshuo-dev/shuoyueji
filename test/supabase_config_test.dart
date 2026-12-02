import 'package:between_us/app/supabase_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('debug builds fall back to the local development stack', () {
    expect(kReleaseMode, isFalse);
    expect(SupabaseConfig.url, isNotEmpty);
    expect(SupabaseConfig.anonKey, isNotEmpty);
    expect(SupabaseConfig.hasCloudConfig, isTrue);
  });

  test('release guard is inert for debug builds', () {
    // Must not throw in debug/test mode; release builds without explicit
    // --dart-define values are rejected by assertReleaseReady at startup.
    expect(SupabaseConfig.assertReleaseReady, returnsNormally);
  });
}
