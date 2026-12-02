import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// Widget tests run with the platform's reduced-motion flag on.
///
/// The home ambience animates forever by design, so `pumpAndSettle` would never
/// settle. Tests that need real motion opt back in explicitly.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestWidgetsFlutterBinding.instance.platformDispatcher
          .accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  await testMain();
}
