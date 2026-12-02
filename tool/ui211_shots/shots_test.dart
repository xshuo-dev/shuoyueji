import 'dart:io';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_shell.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Off-screen screenshot rig for UI 2.1.1.
///
/// The emulator lost its persisted Supabase session (local docker stack is
/// down), so the auth gate now blocks every tab except the login page. This rig
/// renders the *real* widget tree with the product's own fonts at phone metrics
/// instead, so dark mode, large text and narrow widths can still be inspected.
///
/// Run with:
///   flutter test --update-goldens tool/ui211_shots/shots_test.dart
///
/// Output: docs/ui-redesign-2.1.1/screenshots/rendered/*.png
void main() {
  setUpAll(() async {
    final serif = File('assets/fonts/NotoSerifSC.ttf').readAsBytesSync();
    final serifLoader = FontLoader('NotoSerifSC')
      ..addFont(Future.value(ByteData.sublistView(serif)));
    await serifLoader.load();

    final sansPath = r'C:\Windows\Fonts\Deng.ttf';
    if (File(sansPath).existsSync()) {
      final sans = File(sansPath).readAsBytesSync();
      final sansLoader = FontLoader('ShuoSans')
        ..addFont(Future.value(ByteData.sublistView(sans)));
      await sansLoader.load();
    }
  });

  ThemeData themed(ThemeData base) => base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'ShuoSans'),
  );

  Future<void> capture(
    WidgetTester tester,
    String name, {
    int tab = 0,
    double scale = 1.0,
    Brightness brightness = Brightness.light,
    Size physical = const Size(1080, 2400),
    double dpr = 2.625,
  }) async {
    tester.view.physicalSize = physical;
    tester.view.devicePixelRatio = dpr;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final controller = AppController();
    // ignore: invalid_use_of_visible_for_testing_member
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: false,
      displayName: '小雨',
      gender: AppController.genderFemale,
      selfProfileId: 'self-profile',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLanguage.supportedLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: themed(AppTheme.light),
          darkTheme: themed(AppTheme.dark),
          themeMode: ThemeMode.system,
          home: const AppShell(),
        ),
      ),
    );
    // Ambient scenes run an infinite ticker, so pumpAndSettle never settles.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    if (tab > 0) {
      const icons = [
        Icons.home_outlined,
        Icons.calendar_month_outlined,
        Icons.edit_note_outlined,
        Icons.favorite_border,
      ];
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(icons[tab]),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../docs/ui-redesign-2.1.1/screenshots/rendered/$name.png'),
    );
  }

  testWidgets('render home light', (t) => capture(t, 'home-light'));

  testWidgets(
    'render home dark',
    (t) => capture(t, 'home-dark', brightness: Brightness.dark),
  );

  testWidgets(
    'render calendar dark',
    (t) =>
        capture(t, 'calendar-dark', tab: 1, brightness: Brightness.dark),
  );

  testWidgets(
    'render plans dark',
    (t) => capture(t, 'plans-dark', tab: 2, brightness: Brightness.dark),
  );

  testWidgets(
    'render us dark',
    (t) => capture(t, 'us-dark', tab: 3, brightness: Brightness.dark),
  );

  testWidgets('render home 1.3x', (t) => capture(t, 'home-1.3x', scale: 1.3));

  testWidgets(
    'render calendar 1.3x',
    (t) => capture(t, 'calendar-1.3x', tab: 1, scale: 1.3),
  );

  testWidgets('render home 1.5x', (t) => capture(t, 'home-1.5x', scale: 1.5));

  testWidgets(
    'render calendar 1.5x',
    (t) => capture(t, 'calendar-1.5x', tab: 1, scale: 1.5),
  );

  testWidgets(
    'render home 360dp',
    (t) => capture(
      t,
      'home-360dp',
      physical: const Size(945, 2400),
    ),
  );

  testWidgets(
    'render calendar 360dp',
    (t) => capture(
      t,
      'calendar-360dp',
      tab: 1,
      physical: const Size(945, 2400),
    ),
  );
}