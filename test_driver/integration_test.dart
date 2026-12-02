// ignore_for_file: avoid_print
// Driver for `flutter drive --profile` integration runs.
//
// `integrationDriver()` forwards whatever the in-app test reports through
// `IntegrationTestWidgetsFlutterBinding.reportData`, so a profile-mode run
// yields real FrameTiming summaries (build / raster percentiles, missed
// budgets) instead of the HWUI-only numbers `dumpsys gfxinfo` gives.
import 'dart:async';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
      responseDataCallback: (Map<String, dynamic>? data) async {
        if (data == null) {
          return;
        }
        for (final entry in data.entries) {
          print('[ui23-perf] ${entry.key} -> ${entry.value}');
        }
      },
    );
