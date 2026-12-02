import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_strings.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/features/anniversaries/anniversaries_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('calendar controls expose at least a 48dp tap target', (
    tester,
  ) async {
    await _pumpCalendar(tester);

    final toggle = find.byKey(const ValueKey('calendar-toggle-month-view'));
    expect(toggle, findsOneWidget);
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
  });

  testWidgets('calendar day cells expose a localized date semantic label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpCalendar(tester);

    final today = DateTime.now();
    final strings = AppStrings.of(tester.element(find.byType(CalendarScreen)));
    final label = strings.formatCalendarDate(today, includeWeekday: true);

    expect(find.bySemanticsLabel(label), findsWidgets);
    semantics.dispose();
  });
}

Future<void> _pumpCalendar(WidgetTester tester) async {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: false,
  );
  controller.debugSeedLoadedProfile(
    userId: 'test-user',
    displayName: 'Xiaoman',
    gender: AppController.genderFemale,
    memberCount: 2,
    currentSpaceId: 'test-space-id',
    partnerDisplayName: 'Ache',
  );

  await tester.pumpWidget(
    AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light,
        locale: controller.locale,
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Scaffold(body: SafeArea(child: CalendarScreen())),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
