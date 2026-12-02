import 'dart:io';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_shell.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ambient Background 3.0 evidence rig.
///
/// Produces real frames of the actual AppShell with the product fonts:
///   flutter test --update-goldens tool/ambient3_shots/shots_test.dart
///
/// Static light/dark/motion-off frames go to screenshots/. Four motion sequences
/// go to `frames/<page>/` and are encoded to MP4 by `tools/ambient3_encode.py`.
void main() {
  const root = '../../docs/ambient-background-3/screenshots';

  setUpAll(() async {
    final serif = File('assets/fonts/NotoSerifSC.ttf').readAsBytesSync();
    await (FontLoader('NotoSerifSC')
          ..addFont(Future.value(ByteData.sublistView(serif))))
        .load();
    final sansPath = r'C:\Windows\Fonts\Deng.ttf';
    if (File(sansPath).existsSync()) {
      final sans = File(sansPath).readAsBytesSync();
      await (FontLoader('ShuoSans')
            ..addFont(Future.value(ByteData.sublistView(sans))))
          .load();
    }
  });

  ThemeData themed(ThemeData base) => base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'ShuoSans'),
  );

  AppController controller({required bool dark, required bool motion}) {
    final value = AppController();
    // ignore: invalid_use_of_visible_for_testing_member
    value.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: false,
      displayName: '小雨',
      gender: AppController.genderFemale,
      selfProfileId: 'self-profile',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );
    value.setThemePreference(
      dark ? AppThemePreference.dark : AppThemePreference.light,
    );
    value.setPetalAnimationEnabled(motion);
    return value;
  }

  Widget app(AppController controller) => AppScope(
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
      themeMode: controller.themeMode,
      home: const AppShell(),
    ),
  );

  Future<void> selectTab(WidgetTester tester, int tab) async {
    if (tab == 0) return;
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
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> capture(
    WidgetTester tester,
    String name, {
    required int tab,
    required bool dark,
    required bool motion,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(controller(dark: dark, motion: motion)));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await selectTab(tester, tab);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$root/$name.png'),
    );
    if (!motion) {
      // A second, later frame proves that the switched-off scene is genuinely
      // static rather than merely captured between two particle positions.
      await tester.pump(const Duration(milliseconds: 1500));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$root/$name-later.png'),
      );
    }
  }

  final pages = <(String, int)>[
    ('home', 0),
    ('calendar', 1),
    ('plans', 2),
    ('us', 3),
  ];
  for (final (name, tab) in pages) {
    testWidgets('$name light', (tester) async {
      await capture(tester, '$name-light', tab: tab, dark: false, motion: true);
    });
    testWidgets('$name dark', (tester) async {
      await capture(tester, '$name-dark', tab: tab, dark: true, motion: true);
    });
    testWidgets('$name motion off', (tester) async {
      await capture(
        tester,
        '$name-motion-off',
        tab: tab,
        dark: false,
        motion: false,
      );
    });
  }

  Future<void> sequence(WidgetTester tester, String name, int tab) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(controller(dark: false, motion: true)));
    await selectTab(tester, tab);
    // 24 real rendered frames at 250 ms intervals = a 6-second clip.
    for (var frame = 0; frame < 24; frame++) {
      await tester.pump(const Duration(milliseconds: 250));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          '$root/frames/$name/${frame.toString().padLeft(3, '0')}.png',
        ),
      );
    }
  }

  for (final (name, tab) in pages) {
    testWidgets('$name motion sequence', (tester) async {
      await sequence(tester, name, tab);
    });
  }
}
