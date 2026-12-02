import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/app/app_theme.dart';
import 'package:between_us/features/calendar/china_calendar.dart';
import 'package:between_us/features/calendar/china_day_label.dart';

ChinaCalendarDay _day(int year, int month, int day) =>
    ChinaCalendar.describe(DateTime(year, month, day));

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: SizedBox(width: 60, child: child))),
    );

TextStyle _styleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

void main() {
  testWidgets('holiday days show the short holiday name', (tester) async {
    await tester.pumpWidget(
      _wrap(ChinaDayLabel(day: _day(2026, 2, 17), isDark: false)),
    );

    expect(find.text('春节'), findsOneWidget);
    final style = _styleOf(tester, '春节');
    expect(style.color, AppTheme.roseDeep);
    expect(style.fontWeight, FontWeight.w600);
  });

  testWidgets('adjusted workdays show 班 in the muted ink colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(ChinaDayLabel(day: _day(2026, 2, 14), isDark: false)),
    );

    expect(find.text('班'), findsOneWidget);
    expect(_styleOf(tester, '班').color, AppTheme.brown);
  });

  testWidgets('solar term days show the term in the accent colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(ChinaDayLabel(day: _day(2026, 2, 4), isDark: false)),
    );

    expect(find.text('立春'), findsOneWidget);
    expect(_styleOf(tester, '立春').color, AppTheme.roseInk);
  });

  testWidgets('ordinary days fall back to the lunar date', (tester) async {
    final day = _day(2026, 10, 20);

    await tester.pumpWidget(_wrap(ChinaDayLabel(day: day, isDark: false)));

    expect(find.text(day.lunarDay), findsOneWidget);
  });

  testWidgets('a selected cell keeps the label visible on the card surface', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        ChinaDayLabel(day: _day(2026, 2, 17), isDark: false, selected: true),
      ),
    );

    final style = _styleOf(tester, '春节');
    expect(style.color, AppTheme.light.colorScheme.primary);
  });

  testWidgets('dark mode keeps holiday and workday labels readable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 60,
              child: ChinaDayLabel(day: _day(2026, 2, 17), isDark: true),
            ),
          ),
        ),
      ),
    );

    expect(_styleOf(tester, '春节').color, AppTheme.darkBlushAccent);
  });

  testWidgets('the lunar line grows with the system text size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 80,
                child: ChinaDayLabel(day: _day(2026, 2, 4), isDark: false),
              ),
            ),
          ),
        ),
      ),
    );

    final style = _styleOf(tester, '立春');
    expect(style.fontSize, greaterThan(8.5));
    expect(style.fontSize, closeTo(11.05, 0.01));
  });

  testWidgets('the lunar line stops growing before it breaks the cell', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 80,
                child: ChinaDayLabel(day: _day(2026, 2, 4), isDark: false),
              ),
            ),
          ),
        ),
      ),
    );

    expect(_styleOf(tester, '立春').fontSize, 11.5);
  });
}
