import 'dart:async';

import 'package:between_us/app/app_theme.dart';
import 'package:between_us/shared/widgets/journal_empty_illustration.dart';
import 'package:between_us/shared/widgets/journal_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('loading state shows a restrained progress indicator', (
    tester,
  ) async {
    await _pumpState(
      tester,
      const JournalStateView.loading(
        title: 'Loading memories',
        message: 'One quiet moment.',
      ),
    );

    expect(find.text('Loading memories'), findsOneWidget);
    expect(find.text('One quiet moment.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('empty state shows illustration, copy, and primary action', (
    tester,
  ) async {
    await _pumpState(
      tester,
      JournalStateView.empty(
        title: 'No notes yet',
        message: 'The first page is waiting for you.',
        actionLabel: 'Write a note',
        onAction: () {},
      ),
    );

    expect(find.byType(JournalEmptyIllustration), findsOneWidget);
    expect(find.text('No notes yet'), findsOneWidget);
    expect(find.text('The first page is waiting for you.'), findsOneWidget);
    final action = find.byKey(const ValueKey('journal-state-primary-action'));
    expect(action, findsOneWidget);
    expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
  });

  testWidgets('error state shows a clear failure without raw details', (
    tester,
  ) async {
    await _pumpState(
      tester,
      const JournalStateView.error(
        title: 'Could not load this page',
        message: 'Check your connection and try again.',
      ),
    );

    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('Could not load this page'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('retry callback fires from the error action', (tester) async {
    var retries = 0;
    await _pumpState(
      tester,
      JournalStateView.error(
        title: 'Could not load this page',
        retryLabel: 'Try again',
        onRetry: () => retries++,
      ),
    );

    await tester.tap(
      find.byKey(const ValueKey('journal-state-primary-action')),
    );
    await tester.pump();

    expect(retries, 1);
  });

  testWidgets('a missing retry callback renders no invalid button', (
    tester,
  ) async {
    await _pumpState(
      tester,
      const JournalStateView.error(title: 'Could not load this page'),
    );

    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('light and dark themes use their own semantic text colors', (
    tester,
  ) async {
    await _pumpState(
      tester,
      const JournalStateView.empty(title: 'No notes yet'),
      theme: AppTheme.light,
    );
    var title = tester.widget<Text>(find.text('No notes yet'));
    expect(title.style?.color, AppTheme.light.colorScheme.onSurface);

    await _pumpState(
      tester,
      const JournalStateView.empty(title: 'No notes yet'),
      theme: AppTheme.dark,
    );
    title = tester.widget<Text>(find.text('No notes yet'));
    expect(title.style?.color, AppTheme.dark.colorScheme.onSurface);
  });

  testWidgets('layout survives 1.3x text scaling on a narrow surface', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpState(
      tester,
      JournalStateView.empty(
        title: 'The first page is waiting for you',
        message:
            'Write down a small memory, a plan, or a thought you want to keep.',
        actionLabel: 'Write the first note',
        onAction: () {},
      ),
      textScale: 1.3,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('The first page is waiting for you'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('journal-state-primary-action')),
      findsOneWidget,
    );
  });

  testWidgets('state copy and action expose useful semantics', (tester) async {
    final semantics = tester.ensureSemantics();

    await _pumpState(
      tester,
      JournalStateView.empty(
        title: 'No notes yet',
        message: 'The first page is waiting for you.',
        actionLabel: 'Write a note',
        onAction: () {},
      ),
    );

    expect(find.bySemanticsLabel(RegExp('No notes yet')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Write a note')), findsWidgets);

    semantics.dispose();
  });

  testWidgets('reduced motion replaces the indeterminate spinner', (
    tester,
  ) async {
    await _pumpState(
      tester,
      const JournalStateView.loading(title: 'Loading memories'),
      disableAnimations: true,
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.hourglass_bottom_rounded), findsOneWidget);
    expect(find.text('Loading memories'), findsOneWidget);
  });

  testWidgets('compact error keeps copy and a 48dp retry without artwork', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpState(
      tester,
      JournalStateView.error(
        title: 'Could not load this page',
        message: 'Check your connection and try again.',
        retryLabel: 'Try again',
        onRetry: () {},
        compact: true,
      ),
      textScale: 1.3,
    );

    expect(find.byType(JournalEmptyIllustration), findsNothing);
    expect(find.text('Could not load this page'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    final action = find.byKey(const ValueKey('journal-state-primary-action'));
    expect(action, findsOneWidget);
    expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact loading is inline and survives reduced motion', (
    tester,
  ) async {
    await _pumpState(
      tester,
      const JournalStateView.loading(title: 'Loading memories', compact: true),
      disableAnimations: true,
    );

    expect(find.byIcon(Icons.hourglass_bottom_rounded), findsOneWidget);
    expect(find.text('Loading memories'), findsOneWidget);
    expect(find.byType(JournalEmptyIllustration), findsNothing);
  });

  testWidgets('pending action cannot be triggered twice', (tester) async {
    final completer = Completer<void>();
    var actions = 0;

    await _pumpState(
      tester,
      JournalStateView.error(
        title: 'Could not load this page',
        retryLabel: 'Try again',
        onRetry: () {
          actions++;
          return completer.future;
        },
      ),
    );

    final action = find.byKey(const ValueKey('journal-state-primary-action'));
    await tester.tap(action);
    await tester.pump();
    await tester.tap(action);
    await tester.pump();

    expect(actions, 1);

    completer.complete();
    await tester.pump();
  });
}

Future<void> _pumpState(
  WidgetTester tester,
  JournalStateView state, {
  ThemeData? theme,
  double textScale = 1,
  bool disableAnimations = false,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        );
      },
      home: Scaffold(body: Center(child: state)),
    ),
  );
}
