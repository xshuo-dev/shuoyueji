import 'package:between_us/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// V016-E4 performance probe: measures real engine frame timings on the device
/// while each of the four scene pages is visible.
///
/// Run with:
/// `flutter drive --profile -d emulator-5554 --driver=test_driver/integration_test.dart --target=integration_test/e4_scene_perf_test.dart`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('four scene pages within frame budget', (tester) async {
    app.main();
    await _ensureSignedIn(tester);
    await _pumpUntilFound(tester, find.byType(NavigationBar), timeout: 90);

    final samples = <String, List<FrameTiming>>{};
    String? currentPage;
    final timings = <FrameTiming>[];
    void onTimings(List<FrameTiming> batch) {
      final page = currentPage;
      if (page == null) return;
      samples.putIfAbsent(page, () => []).addAll(batch);
      timings.addAll(batch);
    }

    SchedulerBinding.instance.addTimingsCallback(onTimings);
    addTearDown(
      () => SchedulerBinding.instance.removeTimingsCallback(onTimings),
    );

    final tabs = <String, String>{
      'home': '首页',
      'calendar': '日历',
      'notes': '计划笔记',
      'us': '我们',
    };

    for (final entry in tabs.entries) {
      currentPage = entry.key;
      await tester.tap(find.text(entry.value).last);
      // Let the page settle and collect roughly three seconds of frames.
      for (var i = 0; i < 180; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      currentPage = null;
      await tester.pump(const Duration(milliseconds: 200));
      _report(entry.key, samples[entry.key] ?? const <FrameTiming>[]);
    }

    // Mechanics assertion only: every page must actually produce frames. The
    // frame budget itself is reported (E4_PERF) instead of asserted because
    // this emulator is not a hardware target; real-device numbers stay OPEN.
    for (final page in tabs.keys) {
      expect(
        (samples[page] ?? const <FrameTiming>[]).length,
        greaterThanOrEqualTo(30),
        reason: '$page collected too few frames',
      );
    }
    expect(timings.length, greaterThanOrEqualTo(120));
    debugPrint('E4_PERF total_samples=${timings.length}');
  });
}

Future<void> _ensureSignedIn(WidgetTester tester) async {
  // Fresh integration-test installs have no session; sign in with the local
  // dev account so the four tab pages can be measured.
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (find.byType(NavigationBar).evaluate().isNotEmpty) return;
    if (find.byKey(const ValueKey('auth-login-title')).evaluate().isEmpty) {
      continue;
    }
    // Default login mode is OTP; switch to password.
    final passwordSegment = find.text('密码登录');
    if (passwordSegment.evaluate().isNotEmpty) {
      await tester.tap(passwordSegment.first);
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.enterText(
      find.byKey(const ValueKey('auth-email-field')),
      'smoke.a@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password-field')),
      'SmokePass!2026',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('auth-login-submit-button')));
    for (var wait = 0; wait < 120; wait++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.byType(NavigationBar).evaluate().isNotEmpty) return;
    }
    return;
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  required int timeout,
}) async {
  for (var i = 0; i < timeout * 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
  }
  final texts = find
      .byType(Text)
      .evaluate()
      .map((element) => (element.widget as Text).data)
      .whereType<String>()
      .join('|');
  debugPrint('E4_PERF boot_timeout texts=$texts');
  fail('timed out waiting for $finder');
}

void _report(String page, List<FrameTiming> timings) {
  if (timings.isEmpty) {
    debugPrint('E4_PERF $page samples=0');
    return;
  }
  double p(List<double> values, double fraction) {
    final sorted = [...values]..sort();
    final index = ((sorted.length - 1) * fraction).round();
    return sorted[index];
  }

  final total = timings
      .map((timing) => timing.totalSpan.inMicroseconds / 1000)
      .toList();
  final build = timings
      .map((timing) => timing.buildDuration.inMicroseconds / 1000)
      .toList();
  final raster = timings
      .map((timing) => timing.rasterDuration.inMicroseconds / 1000)
      .toList();
  final dropped = timings
      .where((timing) => timing.totalSpan.inMicroseconds > 33333)
      .length;
  debugPrint(
    'E4_PERF $page samples=${timings.length} '
    'total_p50=${p(total, 0.5).toStringAsFixed(1)} '
    'total_p95=${p(total, 0.95).toStringAsFixed(1)} '
    'build_p95=${p(build, 0.95).toStringAsFixed(1)} '
    'raster_p95=${p(raster, 0.95).toStringAsFixed(1)} '
    'over_33ms=${(dropped / timings.length * 100).toStringAsFixed(1)}%',
  );
}
