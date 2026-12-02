import 'package:shared_preferences/shared_preferences.dart';

/// Device-local settings.
///
/// Kept out of `profiles` on purpose: the petal effect is a per-device visual
/// preference — a slower phone may want it off while the other phone keeps it.
abstract class LocalSettingsStore {
  Future<bool?> readBool(String key);

  Future<void> writeBool(String key, bool value);
}

class SharedPreferencesLocalSettings implements LocalSettingsStore {
  const SharedPreferencesLocalSettings();

  @override
  Future<bool?> readBool(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // A failed write only loses the preference, never the app.
    }
  }
}

class MemoryLocalSettings implements LocalSettingsStore {
  MemoryLocalSettings([Map<String, bool>? seed])
    : values = <String, bool>{...?seed};

  final Map<String, bool> values;

  @override
  Future<bool?> readBool(String key) async => values[key];

  @override
  Future<void> writeBool(String key, bool value) async {
    values[key] = value;
  }
}

const String petalAnimationSettingKey = 'petal_animation_enabled';
