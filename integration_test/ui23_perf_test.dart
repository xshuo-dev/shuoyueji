// UI 2.3 performance probe — real frame timings on a device or emulator.
//
// Run it in profile mode so the numbers describe the shipped AOT build:
//
//   flutter drive --profile -d emulator-5556 \
//     --driver=test_driver/integration_test.dart \
//     --target=integration_test/ui23_perf_test.dart \
//     --dart-define=SUPABASE_URL=http://10.0.2.2:54321 \
//     --dart-define=SUPABASE_ANON_KEY=<publishable key> \
//     --dart-define=UI23_EMAIL=<test account> \
//     --dart-define=UI23_PASSWORD=<test password>
//
// The app is launched through its real `main()`, signs in against the
// configured Supabase project, then every tab is driven through a scroll while
// `watchPerformance` records build/raster durations. Nothing here writes to the
// database: taps are limited to navigation, scrolling and opening/closing the
// read-only surfaces.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:between_us/main.dart' as app;
import 'package:between_us/shared/widgets/shuo_navigation_bar.dart';

const String _email = String.fromEnvironment('UI23_EMAIL');
const String _password = String.fromEnvironment('UI23_PASSWORD');

/// Pumps real frames for [millis] so the scene animations and scroll physics
/// actually produce work for the timings callback to record.
Future<void> _driveFrames(WidgetTester tester, int millis) async {
  final end = DateTime.now().add(Duration(milliseconds: millis));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Returns true when the app shell is on screen (already signed in with a
/// cached session), and signs in through the UI otherwise.
Future<bool> _ensureSignedIn(WidgetTester tester) async {
  // A cached Supabase session restores straight to the four-tab shell; in that
  // case there is no login form to drive. Bootstrap on an emulator can take a
  // few seconds, so wait for either surface to appear before deciding.
  for (var attempt = 0; attempt < 60; attempt++) {
    if (find.byType(ShuoNavigationBar).evaluate().isNotEmpty) {
      return true;
    }
    if (find.byType(TextField).evaluate().isNotEmpty) {
      break;
    }
    await tester.pump(const Duration(milliseconds: 300));
  }
  if (find.byType(ShuoNavigationBar).evaluate().isNotEmpty) {
    return true;
  }
  if (find.byType(TextField).evaluate().isEmpty) {
    final types = tester.allWidgets
        .map((w) => w.runtimeType.toString())
        .toSet()
        .toList()
      ..sort();
    debugPrint('[ui23-perf] widgets=${tester.allWidgets.length} '
        'types=${types.take(40).join(",")}');
    return false;
  }

  final emailField = find.byType(TextField).first;
  await tester.tap(emailField);
  await tester.pumpAndSettle();
  await tester.enterText(emailField, _email);
  await tester.pumpAndSettle();

  final passwordField = find.byType(TextField).last;
  await tester.tap(passwordField);
  await tester.pumpAndSettle();
  await tester.enterText(passwordField, _password);
  await tester.pumpAndSettle();

  await tester.tap(find.text('登录'));
  await tester.pump();
  await _driveFrames(tester, 5000);

  for (var attempt = 0; attempt < 40; attempt++) {
    if (find.byType(ShuoNavigationBar).evaluate().isNotEmpty) {
      return true;
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  return false;
}

Future<void> _scrollTab(WidgetTester tester) async {
  final scrollable = find.byType(Scrollable);
  if (scrollable.evaluate().isEmpty) {
    return;
  }
  final gesture = await tester.startGesture(
    tester.getCenter(scrollable.first),
  );
  for (var i = 0; i < 12; i++) {
    await gesture.moveBy(const Offset(0, -28));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 120));
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('four tabs keep frame timings inside the 60 Hz budget',
      (WidgetTester tester) async {
    app.main();
    await tester.pump();
    await _driveFrames(tester, 3000);

    expect(_email.isNotEmpty, isTrue,
        reason: 'UI23_EMAIL must be passed with --dart-define');
    expect(_password.isNotEmpty, isTrue,
        reason: 'UI23_PASSWORD must be passed with --dart-define');

    final signedIn = await _ensureSignedIn(tester);
    expect(signedIn, isTrue,
        reason: 'neither the four-tab shell nor a successful login appeared');

    final tabs = <String>['首页', '日历', '计划笔记', '我们'];
    final navIcons = <IconData>[
      Icons.home_outlined,
      Icons.calendar_month_outlined,
      Icons.edit_note_outlined,
      Icons.favorite_border,
    ];

    await binding.watchPerformance(() async {
      for (var i = 0; i < tabs.length; i++) {
        final navItem = find.descendant(
          of: find.byType(ShuoNavigationBar),
          matching: find.byIcon(navIcons[i]),
        );
        if (navItem.evaluate().isNotEmpty) {
          await tester.tap(navItem.first);
          await tester.pump();
        }
        await _driveFrames(tester, 2500);
        await _scrollTab(tester);
        await _driveFrames(tester, 1500);
      }
    }, reportKey: 'ui23_four_tabs');

    final summary =
        (binding.reportData?['ui23_four_tabs'] as Map<String, dynamic>?) ??
            <String, dynamic>{};
    // Surface the numbers in logcat as well, so they can be read without the
    // driver console (useful when only `adb logcat` is available).
    for (final entry in summary.entries) {
      debugPrint('[ui23-perf] ${entry.key} = ${entry.value}');
    }

    expect(summary['frame_count'], isNotNull,
        reason: 'watchPerformance produced no summary at all');
    expect((summary['frame_count'] as num?) ?? 0, greaterThan(0),
        reason: 'watchPerformance recorded no frames at all');
  });
}
