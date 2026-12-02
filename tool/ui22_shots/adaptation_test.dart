import 'dart:io';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_shell.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// UI 2.2.1 adaptation evidence rig.
///
/// Produces real frames of the actual AppShell with the product fonts:
///   flutter test --update-goldens tool/ui22_shots/adaptation_test.dart
///
/// Frames go to docs/ui-2.2.1/screenshots. Motion sequences remain covered by
/// the Ambient Background 3.0 rig.
void main() {
  const root = '../../docs/ui-2.2.1/screenshots';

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
    double scale = 1.0,
    Size physical = const Size(1080, 2400),
  }) async {
    tester.view.physicalSize = physical;
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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

  for (final (name, tab) in pages) {
    for (final scale in [1.0, 1.3, 1.5, 1.6]) {
      testWidgets('$name ${scale}x', (tester) async {
        await capture(tester, '$name-${scale}x', tab: tab, dark: false, motion: true, scale: scale);
      });
    }
    testWidgets('$name 360dp', (tester) async {
      await capture(tester, '$name-360dp', tab: tab, dark: false, motion: true, physical: const Size(945, 2400));
    });
  }
}
