import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/features/home/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('single mode exposes an explicit invite-partner action', (
    tester,
  ) async {
    var invites = 0;
    final controller = _controller(memberCount: 1);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _harness(controller: controller, onOpenUs: () => invites += 1),
    );
    await tester.pumpAndSettle();

    final invite = find.byKey(const ValueKey('home-hero-invite'));
    expect(invite, findsOneWidget);

    await tester.ensureVisible(invite);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
    await tester.pumpAndSettle();
    await tester.tap(invite);
    await tester.pump();

    expect(invites, 1);
  });

  testWidgets('paired mode does not show the invite action', (tester) async {
    final controller = _controller(memberCount: 2);

    await tester.pumpWidget(_harness(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-hero-invite')), findsNothing);
  });

  testWidgets('home stays overflow-free at 360dp with 1.3x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_harness(controller: _controller(memberCount: 1)));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

AppController _controller({required int memberCount}) {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: false,
    displayName: 'Xiaoman',
    gender: AppController.genderFemale,
    selfProfileId: 'self-profile-id',
    currentSpaceId: 'test-space-id',
    memberCount: memberCount,
    partnerDisplayName: memberCount >= 2 ? 'Ache' : null,
  );
  return controller;
}

Widget _harness({required AppController controller, VoidCallback? onOpenUs}) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SafeArea(
          child: HomeScreen(
            onOpenCalendar: () {},
            onOpenPlansNotes: () {},
            onOpenUs: onOpenUs ?? () {},
            onCreatePlan: () {},
            onWriteNote: () {},
          ),
        ),
      ),
    ),
  );
}
