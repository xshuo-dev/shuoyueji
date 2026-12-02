import 'package:flutter/foundation.dart';

/// Public Supabase client configuration.
///
/// Dev builds fall back to the local Docker stack so `flutter run` works with
/// no arguments. Release builds get an empty fallback: the local address and
/// local publishable key are compile-time constants that must not be embedded
/// in a production binary. Production builds must pass both values through
/// `--dart-define` (verified by `assertReleaseReady`).
class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: kReleaseMode ? '' : 'http://10.0.2.2:54321',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: kReleaseMode
        ? ''
        : 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH',
  );

  /// True when both client values were provided.
  static bool get hasCloudConfig => url.isNotEmpty && anonKey.isNotEmpty;

  /// Refuse to start a release build without explicit cloud configuration.
  static void assertReleaseReady() {
    if (kReleaseMode && !hasCloudConfig) {
      throw StateError(
        'Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY via '
        '--dart-define.',
      );
    }
  }
}
