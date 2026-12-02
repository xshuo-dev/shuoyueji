import 'dart:async';

import 'package:flutter/material.dart';

import 'app/app_controller.dart';
import 'app/between_us_app.dart';
import 'app/frame_probe.dart';
import 'app/perf_probe.dart';
import 'app/supabase_config.dart';
import 'features/notifications/local_notification_service.dart';

void main() {
  perfMark('main_start');
  WidgetsFlutterBinding.ensureInitialized();
  SupabaseConfig.assertReleaseReady();
  // No-op unless built with --dart-define=UI23_FRAME_PROBE=true.
  installFrameProbe();

  final controller = AppController();
  runApp(BetweenUsApp(controller: controller));
  unawaited(_startServices(controller));
}

Future<void> _startServices(AppController controller) async {
  try {
    await Future.wait([
      LocalNotificationService.instance.initialize(),
      controller.bootstrap(),
    ]);
    perfMark('bootstrap_done');
  } catch (error) {
    debugPrint('[Startup] Background initialization failed: $error');
  }
}
