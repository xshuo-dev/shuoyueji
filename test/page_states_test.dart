import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:between_us/shared/widgets/page_states.dart';

const Key _retryKey = PageStateKeys.retry;

Widget _host(Widget child, {double textScale = 1.0}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('loading state shows a spinner and optional label', (tester) async {
    await tester.pumpWidget(_host(const LoadingState(label: '正在加载')));

    expect(find.byKey(PageStateKeys.loading), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('正在加载'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 120));
  });

  testWidgets('empty state renders title, message and an action', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _host(
        EmptyState(
          title: '还没有回忆',
          message: '写下第一条随记吧',
          action: FilledButton(
            onPressed: () => tapped++,
            child: const Text('去写'),
          ),
        ),
      ),
    );

    expect(find.byKey(PageStateKeys.empty), findsOneWidget);
    expect(find.text('还没有回忆'), findsOneWidget);
    expect(find.text('写下第一条随记吧'), findsOneWidget);
    await tester.tap(find.text('去写'));
    expect(tapped, 1);
  });

  testWidgets('error state exposes a retry action that fires', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      _host(
        ErrorState(
          title: '加载失败',
          message: '请检查网络连接',
          retryLabel: '重试',
          onRetry: () => retries++,
        ),
      ),
    );

    expect(find.byKey(PageStateKeys.error), findsOneWidget);
    expect(find.text('加载失败'), findsOneWidget);
    expect(find.byKey(_retryKey), findsOneWidget);

    await tester.tap(find.byKey(_retryKey));
    expect(retries, 1);
  });

  testWidgets('offline state is distinct from a generic error', (tester) async {
    await tester.pumpWidget(
      _host(
        OfflineState(
          title: '当前离线',
          message: '恢复网络后会自动重试',
          retryLabel: '重试',
          onRetry: () {},
        ),
      ),
    );

    expect(find.byKey(PageStateKeys.offline), findsOneWidget);
    expect(find.byKey(PageStateKeys.error), findsNothing);
    expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
  });

  testWidgets('saving state is a compact inline strip', (tester) async {
    await tester.pumpWidget(_host(const SavingState(label: '正在保存')));

    expect(find.byKey(PageStateKeys.saving), findsOneWidget);
    expect(find.text('正在保存'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 120));
  });

  group('PageStateView routing', () {
    testWidgets('offline wins over error and content', (tester) async {
      await tester.pumpWidget(
        _host(
          PageStateView(
            isLoading: false,
            isEmpty: false,
            errorMessage: 'generic',
            offlineErrorMessage: 'offline',
            emptyTitle: 'empty',
            errorTitle: 'error',
            retryLabel: '重试',
            onRetry: () {},
            child: const Text('content'),
          ),
        ),
      );

      expect(find.byKey(PageStateKeys.offline), findsOneWidget);
      expect(find.text('content'), findsNothing);
    });

    testWidgets('error wins over loading', (tester) async {
      await tester.pumpWidget(
        _host(
          PageStateView(
            isLoading: true,
            isEmpty: false,
            errorMessage: 'boom',
            emptyTitle: 'empty',
            errorTitle: '加载失败',
            retryLabel: '重试',
            onRetry: () {},
          ),
        ),
      );

      expect(find.byKey(PageStateKeys.error), findsOneWidget);
      expect(find.byKey(PageStateKeys.loading), findsNothing);
    });

    testWidgets('loading wins over empty', (tester) async {
      await tester.pumpWidget(
        _host(
          PageStateView(
            isLoading: true,
            isEmpty: true,
            errorMessage: null,
            emptyTitle: 'empty',
            errorTitle: 'error',
            retryLabel: '重试',
            onRetry: () {},
          ),
        ),
      );

      expect(find.byKey(PageStateKeys.loading), findsOneWidget);
      expect(find.byKey(PageStateKeys.empty), findsNothing);
    });

    testWidgets('content renders when nothing else applies', (tester) async {
      await tester.pumpWidget(
        _host(
          PageStateView(
            isLoading: false,
            isEmpty: false,
            errorMessage: null,
            emptyTitle: 'empty',
            errorTitle: 'error',
            retryLabel: '重试',
            onRetry: () {},
            child: const Text('content'),
          ),
        ),
      );

      expect(find.text('content'), findsOneWidget);
      expect(find.byKey(PageStateKeys.loading), findsNothing);
    });
  });

  testWidgets('states survive a 1.3x text scale without overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        EmptyState(
          title: '还没有回忆，写下第一条随记吧',
          message: '两个人都能看到的私密空间，写点什么都可以。',
          action: FilledButton(onPressed: () {}, child: const Text('去写')),
        ),
        textScale: 1.3,
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(PageStateKeys.empty), findsOneWidget);
  });

  testWidgets('states render with animations disabled', (tester) async {
    await tester.pumpWidget(
      _host(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: LoadingState(label: '正在加载'),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(PageStateKeys.loading), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 120));
  });
}
