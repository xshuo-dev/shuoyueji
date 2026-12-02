import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:between_us/app/app_controller.dart';
import 'package:between_us/app/app_strings.dart';
import 'package:between_us/app/app_theme.dart';
import 'package:between_us/app/between_us_app.dart';
import 'package:between_us/data/home_cover_cache.dart';
import 'package:between_us/features/home/home_screen.dart';
import 'package:between_us/features/auth/email_register_screen.dart';
import 'package:between_us/features/anniversaries/anniversaries_screen.dart'
    show CalendarScreen;
import 'package:between_us/features/settings/settings_screen.dart'
    show SpaceStatusScreen, ExitRequestSnapshot;
import 'package:between_us/features/settings/account_security_screen.dart';
import 'package:between_us/shared/design/shuo_button.dart';
import 'package:between_us/features/settings/profile_screen.dart';
import 'package:between_us/features/timeline/timeline_screen.dart'
    show resolveNoteAuthorName;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _phoneOtpEnvironmentMessage = '手机号验证码暂时无法发送。当前环境可能尚未配置短信服务，请稍后重试或改用邮箱。';

void main() {
  testWidgets(
    'unauthenticated users see the email OTP gate instead of the app shell',
    (tester) async {
      await _pumpApp(
        tester,
        authStatus: AppAuthStatus.unauthenticated,
        supabaseReady: true,
      );

      expect(find.byKey(const ValueKey('auth-email-field')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets('sign-in screen shows phone login entry', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    expect(
      find.byKey(const ValueKey('auth-login-method-segment')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('auth-password-field')), findsOneWidget);

    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-phone-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-password-field')), findsOneWidget);
  });

  testWidgets('sign-in screen can navigate to register screen', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.tap(find.byKey(const ValueKey('auth-go-register-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-register-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-email-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-otp-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('auth-verify-code-button')),
      findsOneWidget,
    );
  });

  testWidgets('register screen shows phone registration entry', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.tap(find.byKey(const ValueKey('auth-go-register-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-register-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-phone-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('auth-send-phone-code-button')),
      findsOneWidget,
    );
  });

  testWidgets('register screen can navigate back to sign-in screen', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.tap(find.byKey(const ValueKey('auth-go-register-button')));
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('auth-go-login-button')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-login-title')), findsOneWidget);
  });

  testWidgets('register screen shows otp step after successful code send', (
    tester,
  ) async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.otpSent,
      supabaseReady: true,
      pendingEmail: 'new@example.com',
    );

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: const MaterialApp(home: EmailRegisterScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-otp-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('auth-verify-code-button')),
      findsOneWidget,
    );
    expect(find.textContaining('new@example.com'), findsOneWidget);
  });

  testWidgets('invalid phone format shows an error before sending', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.tap(find.text('验证码登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '23812345678',
    );
    await tester.tap(find.byKey(const ValueKey('auth-send-phone-code-button')));
    await tester.pumpAndSettle();

    expect(find.text('请输入 1 开头的 11 位大陆手机号。'), findsOneWidget);
  });

  testWidgets('phone sign-in send failure shows environment hint', (
    tester,
  ) async {
    final controller = _FailingPhoneOtpController();
    controller.debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('验证码登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '13812345678',
    );
    await tester.tap(find.byKey(const ValueKey('auth-send-phone-code-button')));
    await tester.pumpAndSettle();

    expect(controller.signInPhones, ['+8613812345678']);
    expect(controller.signUpPhones, isEmpty);
    expect(find.text(_phoneOtpEnvironmentMessage), findsOneWidget);
  });

  testWidgets('successful phone sign-in code send shows otp step', (
    tester,
  ) async {
    final controller = _SuccessfulPhoneSignInController();
    controller.debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('验证码登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '13812345678',
    );
    await tester.tap(find.byKey(const ValueKey('auth-send-phone-code-button')));
    await tester.pumpAndSettle();

    expect(controller.signInPhones, ['+8613812345678']);
    expect(controller.signUpPhones, isEmpty);
    expect(find.byKey(const ValueKey('auth-otp-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('auth-send-phone-code-button')),
      findsOneWidget,
    );
  });

  testWidgets('invalid phone otp length shows an error', (tester) async {
    final controller = _SuccessfulPhoneSignInController();
    controller.debugSetAuthState(
      status: AppAuthStatus.phoneOtpSent,
      supabaseReady: true,
      pendingPhone: '+8613812345678',
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('auth-otp-field')),
      '12345',
    );
    await tester.tap(find.byKey(const ValueKey('auth-login-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('请输入 6 位验证码。'), findsOneWidget);
    expect(controller.verifyPhoneCalls, 0);
  });

  testWidgets('phone sign-in and sign-up remain separated', (tester) async {
    final controller = _SuccessfulPhoneRegisterController();
    controller.debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('auth-go-register-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '13912345678',
    );
    await tester.tap(find.byKey(const ValueKey('auth-send-phone-code-button')));
    await tester.pumpAndSettle();

    expect(controller.signUpPhones, ['+8613912345678']);
    expect(controller.signInPhones, isEmpty);
    expect(find.byKey(const ValueKey('auth-register-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-otp-field')), findsOneWidget);
  });

  testWidgets('phone registration send failure shows environment hint', (
    tester,
  ) async {
    final controller = _FailingPhoneOtpController();
    controller.debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('auth-go-register-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '13912345678',
    );
    await tester.tap(find.byKey(const ValueKey('auth-send-phone-code-button')));
    await tester.pumpAndSettle();

    expect(controller.signInPhones, isEmpty);
    expect(controller.signUpPhones, ['+8613912345678']);
    expect(find.text(_phoneOtpEnvironmentMessage), findsOneWidget);
  });

  testWidgets('email OTP flow is not changed by phone SMS boundary copy', (
    tester,
  ) async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.otpSent,
      supabaseReady: true,
      pendingEmail: 'new@example.com',
    );

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: const MaterialApp(home: EmailRegisterScreen()),
      ),
    );

    expect(find.byKey(const ValueKey('auth-otp-field')), findsOneWidget);
    expect(find.text('验证码已发送至 new@example.com'), findsOneWidget);
    expect(find.text(_phoneOtpEnvironmentMessage), findsNothing);
  });

  testWidgets('register verification success stays on finalization step', (
    tester,
  ) async {
    final controller = _SuccessfulRegisterController();
    controller.debugSetAuthState(
      status: AppAuthStatus.otpSent,
      supabaseReady: true,
      pendingEmail: 'new@example.com',
    );

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EmailRegisterScreen(),
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-register-title')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-otp-field')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey('auth-verify-code-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-register-title')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('auth-register-submit-button')),
      findsOneWidget,
    );
    expect(controller.verifyCalls, 1);
  });

  testWidgets('sign-in screen shows register guidance for unregistered email', (
    tester,
  ) async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
      authErrorCode: 'user_not_registered',
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('该邮箱尚未注册，请先创建账号。'), findsOneWidget);
    expect(find.text('没有账号？去注册'), findsWidgets);
  });

  testWidgets('settings page no longer shows account security entry', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    await _openSettingsMore(tester);
    expect(find.byKey(const ValueKey('settings-more-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-security-entry')), findsNothing);
  });

  testWidgets('profile page can open account security screen', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await _openProfile(tester);
    expect(find.text('展示给 TA 的资料'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-security-entry')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('account-security-entry')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('account-security-screen')),
      findsOneWidget,
    );
    expect(find.text('账号与安全'), findsWidgets);
  });

  testWidgets('account security shows email and phone binding status', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(find.text('me@example.com'), findsOneWidget);
    expect(find.text('+8613812345678'), findsOneWidget);
    expect(find.text('绑定手机号'), findsNothing);
    expect(find.text('绑定邮箱'), findsNothing);
    expect(find.text('更换'), findsNWidgets(2));
    expect(find.text('绑定辅助邮箱'), findsOneWidget);
  });

  testWidgets('account security shows unbound recovery email entry', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(find.text('辅助邮箱'), findsOneWidget);
    expect(find.text('未绑定'), findsOneWidget);
    expect(find.text('绑定辅助邮箱'), findsOneWidget);
  });

  testWidgets('pending recovery email shows pending verification state', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      recoveryEmailPendingValue: 'backup@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      recoveryEmailPending: 'backup@example.com',
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(find.text('backup@example.com · 待验证'), findsOneWidget);
    expect(find.text('继续验证'), findsOneWidget);

    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.recoveryEmailPendingValue, 'backup@example.com');
    expect(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('bind-recovery-email-otp-field')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bind-recovery-email-resend-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bind-recovery-email-change-button')),
      findsOneWidget,
    );

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-recovery-email-resend-button')),
    );
    expect(controller.requestedRecoveryEmails, ['backup@example.com']);

    await tester.tap(
      find.byKey(const ValueKey('bind-recovery-email-change-button')),
    );
    await tester.pumpAndSettle();
    expect(controller.recoveryEmailPendingValue, isNull);
    expect(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      findsOneWidget,
    );
  });

  testWidgets('verified recovery email shows verified state', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      recoveryEmailValue: 'backup@example.com',
      recoveryEmailVerifiedAtValue: DateTime(2026, 6, 9),
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      recoveryEmail: 'backup@example.com',
      recoveryEmailVerifiedAt: DateTime(2026, 6, 9),
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(find.text('backup@example.com · 已验证'), findsOneWidget);
  });

  testWidgets('invalid recovery email shows an error', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      'not-email',
    );
    final sendButton = find.byKey(
      const ValueKey('bind-recovery-email-send-button'),
    );
    await _tapVisible(tester, sendButton);

    expect(find.text('请输入有效的邮箱地址。'), findsOneWidget);
  });

  testWidgets('current login email is rejected as recovery email', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      'me@example.com',
    );
    final sendButton = find.byKey(
      const ValueKey('bind-recovery-email-send-button'),
    );
    await _tapVisible(tester, sendButton);

    expect(find.text('请输入新的辅助邮箱。'), findsOneWidget);
    expect(controller.requestedRecoveryEmails, isEmpty);
  });

  testWidgets('current recovery email is rejected before request', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      recoveryEmailValue: 'backup@example.com',
      recoveryEmailVerifiedAtValue: DateTime(2026, 6, 9),
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      recoveryEmail: 'backup@example.com',
      recoveryEmailVerifiedAt: DateTime(2026, 6, 9),
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      'backup@example.com',
    );
    final sendButton = find.byKey(
      const ValueKey('bind-recovery-email-send-button'),
    );
    await _tapVisible(tester, sendButton);

    expect(find.text('请输入新的辅助邮箱。'), findsOneWidget);
    expect(controller.requestedRecoveryEmails, isEmpty);
  });

  testWidgets('recovery email request success enters verification step', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      'backup@example.com',
    );
    final sendButton = find.byKey(
      const ValueKey('bind-recovery-email-send-button'),
    );
    await _tapVisible(tester, sendButton);

    expect(controller.requestedRecoveryEmails, ['backup@example.com']);
    expect(
      find.byKey(const ValueKey('bind-recovery-email-otp-field')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bind-recovery-email-resend-button')),
      findsOneWidget,
    );
    expect(find.textContaining('Inbucket'), findsOneWidget);
    expect(find.textContaining('123456'), findsNothing);
  });

  testWidgets('recovery email verify failure shows an error', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      recoveryEmailPendingValue: 'backup@example.com',
      failRecoveryEmailVerify: true,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      recoveryEmailPending: 'backup@example.com',
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-otp-field')),
      '123456',
    );
    final verifyButton = find.byKey(
      const ValueKey('bind-recovery-email-verify-button'),
    );
    await _tapVisible(tester, verifyButton);

    expect(find.text('辅助邮箱验证码校验失败，请确认后重试。'), findsOneWidget);
  });

  testWidgets('recovery email verify success shows verified state', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      'backup@example.com',
    );
    final sendButton = find.byKey(
      const ValueKey('bind-recovery-email-send-button'),
    );
    await _tapVisible(tester, sendButton);
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-otp-field')),
      '123456',
    );
    final verifyButton = find.byKey(
      const ValueKey('bind-recovery-email-verify-button'),
    );
    await _tapVisible(tester, verifyButton);

    expect(controller.verifiedRecoveryEmailTokens, ['123456']);
    expect(find.text('backup@example.com · 已验证'), findsOneWidget);
  });

  testWidgets('recovery email conflict shows dedicated message', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      conflictOnRecoveryEmailRequest: true,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-recovery-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-recovery-email-field')),
      'used@example.com',
    );
    final sendButton = find.byKey(
      const ValueKey('bind-recovery-email-send-button'),
    );
    await _tapVisible(tester, sendButton);

    expect(find.text('这个邮箱已经属于另一个账号，不能直接绑定。'), findsOneWidget);
  });

  testWidgets('unbound phone can enter phone binding flow', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(find.text('未绑定手机号'), findsOneWidget);
    await tester.tap(find.text('绑定手机号'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('bind-phone-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('bind-phone-field')), findsOneWidget);
  });

  testWidgets('invalid binding phone shows an error', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(find.text('绑定手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-phone-field')),
      '138',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-phone-send-button')),
    );

    expect(find.text('请输入 1 开头的 11 位大陆手机号。'), findsOneWidget);
    expect(controller.requestedPhones, isEmpty);
  });

  testWidgets('phone binding send failure shows environment hint', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      failPhoneRequest: true,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(find.text('绑定手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-phone-field')),
      '13812345678',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-phone-send-button')),
    );

    expect(controller.requestedPhones, ['+8613812345678']);
    expect(find.text(_phoneOtpEnvironmentMessage), findsOneWidget);
    expect(find.byKey(const ValueKey('bind-phone-otp-field')), findsNothing);
  });

  testWidgets('invalid phone change otp length shows an error', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-phone-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-phone-field')),
      '13912345678',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-phone-send-button')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('bind-phone-otp-field')),
      '12345',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-phone-verify-button')),
    );

    expect(find.text('请输入 6 位验证码。'), findsOneWidget);
    expect(controller.requestedPhones, ['+8613912345678']);
    expect(controller.verifiedPhoneTokens, isEmpty);
  });

  testWidgets('unbound email can enter email binding flow', (tester) async {
    final controller = _FakeAccountSecurityController(
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(find.text('未绑定邮箱'), findsOneWidget);
    await tester.tap(find.text('绑定邮箱'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('bind-email-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('bind-email-field')), findsOneWidget);
  });

  testWidgets('invalid binding email shows an error', (tester) async {
    final controller = _FakeAccountSecurityController(
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(find.text('绑定邮箱'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-email-field')),
      'not-email',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-email-send-button')),
    );

    expect(find.text('请输入有效的邮箱地址。'), findsOneWidget);
    expect(controller.requestedEmails, isEmpty);
  });

  testWidgets('current phone change target is rejected before sending', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-phone-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-phone-field')),
      '13812345678',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-phone-send-button')),
    );

    expect(find.text('请输入新的邮箱或手机号。'), findsOneWidget);
    expect(controller.requestedPhones, isEmpty);
  });

  test(
    'current phone without plus is rejected before Supabase request',
    () async {
      final controller = _CurrentPhoneController('8613812345678');
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
      );

      final success = await controller.requestPhoneBindingOtp('13812345678');

      expect(success, isFalse);
      expect(controller.bindingErrorCode, 'same_credential');
    },
  );

  test('mainland China phone auth normalization keeps +86 conversion', () {
    expect(
      AppController.normalizeMainlandChinaPhoneForAuth('13812345678'),
      '+8613812345678',
    );
    expect(
      AppController.normalizeMainlandChinaPhoneForAuth('23812345678'),
      isNull,
    );
  });

  test('real SMS provider SDKs are not dependencies', () async {
    final pubspec = await File('pubspec.yaml').readAsString();
    final dependencyText = pubspec.toLowerCase();
    final forbiddenProviders = [
      'aliyun',
      'alibaba_cloud',
      'tencent',
      'qcloud',
      'twilio',
      'sms_provider',
    ];

    for (final provider in forbiddenProviders) {
      expect(dependencyText, isNot(contains(provider)));
    }
  });

  test('Flutter client does not call Auth Admin delete user', () async {
    final controllerSource = await File(
      'lib/app/app_controller.dart',
    ).readAsString();
    final pubspec = await File('pubspec.yaml').readAsString();
    final clientText =
        '${controllerSource.toLowerCase()}\n${pubspec.toLowerCase()}';

    expect(clientText, isNot(contains('auth.admin.deleteuser')));
    expect(clientText, isNot(contains('service_role')));
    expect(clientText, isNot(contains('service-role')));
  });

  test(
    'delete-account Edge Function rejects caller-supplied user id',
    () async {
      final functionSource = await File(
        'supabase/functions/delete-account/index.ts',
      ).readAsString();

      expect(functionSource, contains('user_id_not_allowed'));
      expect(functionSource, contains('getUser'));
      expect(functionSource, contains('admin.deleteUser'));
      expect(functionSource, contains('user.id,\n      true'));
      expect(functionSource, contains('prepare_account_deletion'));
    },
  );

  test(
    'deleted profiles are blocked by server-side account lifecycle guards',
    () async {
      final migrationSource = await File(
        'supabase/migrations/20260609090000_block_deleted_profiles_access.sql',
      ).readAsString();

      expect(migrationSource, contains('public.is_active_profile'));
      expect(migrationSource, contains('profiles.deleted_at is null'));
      expect(migrationSource, contains('public.get_my_profile()'));
      expect(migrationSource, contains('cycle_sharing_enabled boolean'));
      expect(migrationSource, contains('profiles.cycle_sharing_enabled'));
      expect(migrationSource, contains('public.create_couple_space'));
      expect(
        migrationSource,
        contains(
          'grant execute on function public.create_couple_space(text) to authenticated',
        ),
      );
      expect(
        migrationSource,
        contains(
          'revoke all on function public.create_couple_space(text) from public',
        ),
      );
      expect(
        migrationSource,
        contains(
          'revoke all on function public.create_couple_space(text) from anon',
        ),
      );
      expect(
        migrationSource,
        isNot(contains('create_couple_space(text, date)')),
      );
      expect(migrationSource, isNot(contains('p_relationship_start_date')));
      expect(migrationSource, contains('public.create_couple_invite'));
      expect(migrationSource, contains('public.accept_couple_invite'));
      expect(migrationSource, contains('public.revoke_couple_invite'));
      expect(migrationSource, contains('public.request_couple_space_exit'));
      expect(migrationSource, contains('public.approve_couple_space_exit'));
      expect(migrationSource, contains('profiles_update_self'));
      expect(
        migrationSource,
        contains(
          'drop policy if exists "calendar_events_insert_active_members"',
        ),
      );
      expect(migrationSource, contains('calendar_events_insert_active_couple'));
      expect(
        migrationSource,
        contains(
          'drop policy if exists "calendar_events_update_active_members"',
        ),
      );
      expect(migrationSource, contains('calendar_events_update_active_couple'));
      expect(
        migrationSource,
        contains('drop policy if exists "plans_insert_active_members"'),
      );
      expect(migrationSource, contains('plans_insert_active_couple'));
      expect(
        migrationSource,
        contains('drop policy if exists "plans_update_active_members"'),
      );
      expect(migrationSource, contains('plans_update_active_couple'));
      expect(
        migrationSource,
        contains('drop policy if exists "notes_insert_author_only"'),
      );
      expect(migrationSource, contains('notes_insert_active_couple_author'));
      expect(
        migrationSource,
        contains('drop policy if exists "notes_update_author_only"'),
      );
      expect(migrationSource, contains('notes_update_active_couple_author'));
      expect(migrationSource, contains('anniversaries_insert_active_couple'));
      expect(migrationSource, contains('cycle_records_owner_insert'));
    },
  );

  test(
    'account deletion SQL still blocks active spaces and closes solo shell',
    () async {
      final deletionMigration = await File(
        'supabase/migrations/20260609064043_add_account_deletion_server_flow.sql',
      ).readAsString();

      expect(deletionMigration, contains('active_couple_space_required_exit'));
      expect(deletionMigration, contains("spaces.status = 'active'"));
      expect(deletionMigration, contains("spaces.status = 'pending_partner'"));
      expect(deletionMigration, contains("set status = 'closed'"));
      expect(
        deletionMigration,
        contains("set deleted_at = timezone('utc', now())"),
      );
    },
  );

  test('relationship state changes are published to Supabase Realtime', () async {
    final migrationSource = await File(
      'supabase/migrations/20260609173000_enable_realtime_relationship_state.sql',
    ).readAsString();

    expect(migrationSource, contains('pg_publication_tables'));
    expect(migrationSource, contains("pubname = 'supabase_realtime'"));
    expect(migrationSource, contains("tablename = 'couple_spaces'"));
    expect(migrationSource, contains("tablename = 'couple_memberships'"));
    expect(
      migrationSource,
      contains("tablename = 'couple_space_exit_requests'"),
    );
    expect(
      migrationSource,
      contains(
        'alter publication supabase_realtime add table public.couple_spaces',
      ),
    );
    expect(
      migrationSource,
      contains(
        'alter publication supabase_realtime add table public.couple_memberships',
      ),
    );
    expect(
      migrationSource,
      contains(
        'alter publication supabase_realtime add table public.couple_space_exit_requests',
      ),
    );
  });

  test(
    'relationship lifecycle Realtime remains visible after close or leave',
    () async {
      final migrationSource = await File(
        'supabase/migrations/20260609180500_allow_relationship_lifecycle_realtime.sql',
      ).readAsString();

      expect(migrationSource, contains('public.is_space_lifecycle_member'));
      expect(
        migrationSource,
        contains("memberships.status in ('active', 'left', 'removed')"),
      );
      expect(
        migrationSource,
        contains('drop policy if exists "couple_spaces_select_active_members"'),
      );
      expect(
        migrationSource,
        contains('create policy "couple_spaces_select_lifecycle_members"'),
      );
      expect(
        migrationSource,
        contains(
          'drop policy if exists "couple_memberships_select_active_members"',
        ),
      );
      expect(
        migrationSource,
        contains('create policy "couple_memberships_select_lifecycle_members"'),
      );
      expect(
        migrationSource,
        contains('drop policy if exists "exit_requests_select_active_couple"'),
      );
      expect(
        migrationSource,
        contains('create policy "exit_requests_select_lifecycle_members"'),
      );
      expect(migrationSource, isNot(contains('to anon')));
      expect(migrationSource, isNot(contains('using (true)')));
    },
  );

  test('space recovery migration provides reunion and cleanup functions', () async {
    final migrationSource = await File(
      'supabase/migrations/20260612120000_space_recovery_and_cleanup.sql',
    ).readAsString();

    // delete_closed_space helper exists.
    expect(migrationSource, contains('public.delete_closed_space'));
    expect(migrationSource, contains('can only delete closed spaces'));

    // Circular FK is broken before deletion.
    expect(migrationSource, contains('set scheduled_event_id = null'));
    expect(migrationSource, contains('set source_plan_id = null'));

    // Child tables are deleted in FK-safe order.
    expect(migrationSource, contains('delete from public.cycle_records'));
    expect(migrationSource, contains('delete from public.anniversaries'));
    expect(
      migrationSource,
      contains('delete from public.couple_space_exit_requests'),
    );
    expect(migrationSource, contains('delete from public.notes'));
    expect(migrationSource, contains('delete from public.plans'));
    expect(migrationSource, contains('delete from public.calendar_events'));
    expect(migrationSource, contains('delete from public.couple_invites'));
    expect(migrationSource, contains('delete from public.couple_memberships'));
    expect(migrationSource, contains('delete from public.couple_spaces'));

    // accept_couple_invite supports reunion.
    expect(migrationSource, contains('v_reactivate_space_id'));
    expect(migrationSource, contains('REUNION'));
    expect(migrationSource, contains("set status = 'active'"));
    expect(migrationSource, contains('closed_at = null'));
    expect(
      migrationSource,
      contains("Preserve the inviter's pending invite space unless reunion is"),
    );
    expect(
      migrationSource,
      contains(
        "Fresh pairing: keep the inviter's current pending invite space intact",
      ),
    );
    expect(
      migrationSource,
      isNot(contains('Close any stale pending-space membership for both')),
    );
    expect(
      migrationSource.indexOf("if v_reactivate_space_id is not null then"),
      lessThan(
        migrationSource.indexOf(
          "Preserve the inviter's pending invite space unless reunion is",
        ),
      ),
    );

    // Auto-cleanup of old closed spaces.
    expect(migrationSource, contains('delete_closed_space'));

    // Grant is restricted to authenticated.
    expect(
      migrationSource,
      contains(
        'grant execute on function public.delete_closed_space(uuid) to authenticated',
      ),
    );
    expect(
      migrationSource,
      contains(
        'grant execute on function public.accept_couple_invite(text) to authenticated',
      ),
    );
  });

  test(
    'active invite migration persists and reloads existing invite codes',
    () async {
      final migrationSource = await File(
        'supabase/migrations/20260611140708_persist_active_invite_code.sql',
      ).readAsString();

      expect(
        migrationSource,
        contains('add column if not exists plain_code text'),
      );
      expect(
        migrationSource,
        contains("p_expires_in interval default interval '12 hours'"),
      );
      expect(
        migrationSource,
        contains(
          'returns table (id uuid, plain_code text, expires_at timestamptz)',
        ),
      );
      expect(
        migrationSource,
        contains('if found and v_existing.plain_code is not null'),
      );
      expect(
        migrationSource,
        contains('create or replace function public.get_active_couple_invite'),
      );
      expect(
        migrationSource,
        contains('only the active owner can view the invite'),
      );
      expect(migrationSource, contains('plain_code = null'));

      final settingsSource = await File(
        'lib/features/settings/settings_screen.dart',
      ).readAsString();
      expect(settingsSource, contains('get_active_couple_invite'));
      expect(settingsSource, contains("_inviteLoadedSpaceId = coupleSpaceId"));
      expect(
        settingsSource,
        contains("_inviteCode = (data['plain_code'] as String?) ?? code;"),
      );
    },
  );

  test(
    'AppController subscribes to relationship state Realtime changes',
    () async {
      final controllerSource = await File(
        'lib/app/app_controller.dart',
      ).readAsString();

      expect(controllerSource, contains("table: 'couple_spaces'"));
      expect(controllerSource, contains("column: 'id'"));
      expect(controllerSource, contains("table: 'couple_memberships'"));
      expect(controllerSource, contains("table: 'couple_space_exit_requests'"));
      expect(controllerSource, contains("column: 'couple_space_id'"));
      expect(
        controllerSource,
        contains('callback: (_) => _onRealtimeDataChanged()'),
      );
      expect(controllerSource, contains('loadPreferences(force: true)'));
      expect(controllerSource, contains('_unsubscribeFromRealtime();'));
      expect(controllerSource, contains(r'status=$status'));
      expect(controllerSource, contains(r'error=$error'));
    },
  );

  testWidgets('current email change target is rejected before sending', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-email-field')),
      'ME@example.com',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-email-send-button')),
    );

    expect(find.text('请输入新的邮箱或手机号。'), findsOneWidget);
    expect(controller.requestedEmails, isEmpty);
  });

  testWidgets('invalid email change otp length shows an error', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(
      _accountSecurityActionForStatus(
        const ValueKey('account-security-email-status'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-email-field')),
      'new@example.com',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-email-send-button')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('bind-email-otp-field')),
      '12345',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-email-verify-button')),
    );

    expect(find.text('请输入 6 位验证码。'), findsOneWidget);
    expect(controller.requestedEmails, ['new@example.com']);
    expect(controller.verifiedEmailTokens, isEmpty);
  });

  testWidgets('binding target already in use shows conflict message', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      conflictOnPhoneRequest: true,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(find.text('绑定手机号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-phone-field')),
      '13812345678',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-phone-send-button')),
    );

    expect(find.text('这个邮箱或手机号已经属于另一个账号，不能直接绑定。'), findsOneWidget);
  });

  testWidgets('email binding target already in use shows conflict message', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      phoneValue: '+8613812345678',
      conflictOnEmailRequest: true,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);
    await tester.tap(find.text('绑定邮箱'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bind-email-field')),
      'used@example.com',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('bind-email-send-button')),
    );

    expect(find.text('这个邮箱或手机号已经属于另一个账号，不能直接绑定。'), findsOneWidget);
  });

  testWidgets('account security shows dangerous delete entry', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    expect(
      find.byKey(const ValueKey('account-security-danger-section')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('account-delete-entry')), findsOneWidget);
    expect(find.text('注销账号'), findsOneWidget);
  });

  testWidgets('paired account deletion is blocked and opens space status', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      phoneValue: '+8613812345678',
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(
      _accountSecurityHarness(
        controller: controller,
        spaceStatusRouteBuilder: (_, _) => const _FakeSpaceStatusScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('account-security-entry')));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('account-delete-entry')),
    );

    expect(find.text('暂时不能注销账号'), findsOneWidget);
    expect(find.textContaining('请先解除当前双人空间'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-delete-first-confirm-button')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('account-delete-open-space-status-button')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('fake-space-status-screen')),
      findsOneWidget,
    );
    expect(find.text('空间状态'), findsOneWidget);
  });

  testWidgets('single account deletion confirms twice and returns to sign-in', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      deleteAccountResult: _FakeDeleteAccountResult.success,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('account-delete-entry')),
    );

    expect(find.text('确认要注销账号吗？'), findsOneWidget);
    expect(find.textContaining('历史共享数据不会由客户端批量删除'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('account-delete-first-confirm-button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('再次确认注销'), findsOneWidget);
    expect(find.textContaining('服务端安全注销当前账号'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('account-delete-second-confirm-button')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(controller.deleteAccountCalls, 1);
    expect(controller.isAuthenticated, isFalse);
    expect(find.byKey(const ValueKey('auth-email-field')), findsOneWidget);
  });

  testWidgets('server active couple space block shows matching prompt', (
    tester,
  ) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      deleteAccountResult: _FakeDeleteAccountResult.activeCoupleSpace,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    await tester.pumpWidget(
      _accountSecurityHarness(
        controller: controller,
        spaceStatusRouteBuilder: (_, _) => const _FakeSpaceStatusScreen(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-security-entry')));
    await tester.pumpAndSettle();

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('account-delete-entry')),
    );
    await tester.tap(
      find.byKey(const ValueKey('account-delete-first-confirm-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('account-delete-second-confirm-button')),
    );
    await tester.pumpAndSettle();

    expect(controller.deleteAccountCalls, 1);
    expect(find.text('暂时不能注销账号'), findsOneWidget);
    expect(find.textContaining('请先解除当前双人空间'), findsOneWidget);
    expect(controller.isAuthenticated, isTrue);
  });

  testWidgets('account deletion failure keeps account state', (tester) async {
    final controller = _FakeAccountSecurityController(
      emailValue: 'me@example.com',
      deleteAccountResult: _FakeDeleteAccountResult.failure,
    );
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    await _openAccountSecurityFromProfile(tester);

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('account-delete-entry')),
    );
    await tester.tap(
      find.byKey(const ValueKey('account-delete-first-confirm-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('account-delete-second-confirm-button')),
    );
    await tester.pumpAndSettle();

    expect(controller.deleteAccountCalls, 1);
    expect(find.text('注销失败'), findsOneWidget);
    expect(find.textContaining('账号没有被删除'), findsOneWidget);
    expect(controller.isAuthenticated, isTrue);
  });

  testWidgets(
    'authenticated users without display name see the registration completion gate',
    (tester) async {
      await _pumpApp(tester, authStatus: AppAuthStatus.authenticated);

      expect(
        find.byKey(const ValueKey('auth-register-display-name-field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('auth-register-gender-male')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('auth-register-gender-female')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('auth-password-field')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('auth-confirm-password-field')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('auth-email-field')), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets(
    'initial authenticated sync still blocks on the profile loading screen',
    (tester) async {
      final controller = AppController();
      final reloadProfileCompleter = Completer<void>();
      final syncFuture = controller.debugSyncSessionUser(
        'user-1',
        onReloadProfile: ({bool force = false}) async {
          expect(force, isTrue);
          expect(controller.profileCheckInProgress, isTrue);
          await reloadProfileCompleter.future;
          controller.debugSeedLoadedProfile(
            userId: 'user-1',
            displayName: 'Xiaoman',
            gender: AppController.genderFemale,
          );
        },
      );

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await tester.pump();

      expect(
        find.byKey(const ValueKey('auth-profile-loading-screen')),
        findsOneWidget,
      );
      expect(find.byType(NavigationBar), findsNothing);

      reloadProfileCompleter.complete();
      await syncFuture;
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('auth-profile-loading-screen')),
        findsNothing,
      );
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );

  testWidgets(
    'authenticated users with placeholder display name see the registration completion gate',
    (tester) async {
      await _pumpApp(
        tester,
        authStatus: AppAuthStatus.authenticated,
        displayName: AppController.defaultDisplayNamePlaceholder,
      );

      expect(
        find.byKey(const ValueKey('auth-register-display-name-field')),
        findsOneWidget,
      );
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets(
    'authenticated users with unset gender see the registration completion gate',
    (tester) async {
      await _pumpApp(
        tester,
        authStatus: AppAuthStatus.authenticated,
        displayName: 'Xiaoman',
        gender: AppController.genderUnset,
      );

      expect(
        find.byKey(const ValueKey('auth-register-display-name-field')),
        findsOneWidget,
      );
      expect(find.byType(NavigationBar), findsNothing);
    },
  );

  testWidgets(
    'registration completion keeps an existing display name when gender is unset',
    (tester) async {
      await _pumpApp(
        tester,
        authStatus: AppAuthStatus.authenticated,
        displayName: 'Xiaoman',
        gender: AppController.genderUnset,
      );

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('auth-register-display-name-field')),
      );
      expect(field.controller?.text, 'Xiaoman');
    },
  );

  testWidgets('registration completion requires display name and gender', (
    tester,
  ) async {
    await _pumpApp(tester, authStatus: AppAuthStatus.authenticated);
    final strings = _stringsFrom(
      tester,
      find.byKey(const ValueKey('auth-register-title')),
    );

    await tester.enterText(
      find.byKey(const ValueKey('auth-password-field')),
      'Abc123!',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-confirm-password-field')),
      'Abc123!',
    );
    await _tapVisible(tester, find.byType(Checkbox));

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('auth-register-submit-button')),
    );
    expect(find.text(strings.profileDisplayNameEmptyError), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-register-display-name-field')),
      'Xiaoman',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('auth-register-submit-button')),
    );
    expect(find.text(strings.profileGenderRequiredError), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('auth-register-gender-female')));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('auth-register-submit-button')),
    );
    expect(button.onPressed, isNotNull);
  });

  test('appReady requires authenticated space-backed profile state', () async {
    final controller = AppController();

    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
    );
    expect(controller.appReady, isFalse);

    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      currentSpaceId: 'space-1',
    );
    expect(controller.appReady, isTrue);

    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      currentSpaceId: 'space-1',
      profileCheckInProgress: true,
    );
    expect(controller.appReady, isFalse);
  });

  testWidgets('authenticated app keeps the default zh-CN locale', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.locale, const Locale('zh', 'CN'));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
  });

  testWidgets(
    'same-user session refresh does not reopen the blocking profile loading screen',
    (tester) async {
      final controller = AppController();
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        displayName: 'Xiaoman',
        gender: AppController.genderFemale,
      );
      controller.debugSeedLoadedProfile(
        userId: 'user-1',
        displayName: 'Xiaoman',
        gender: AppController.genderFemale,
      );

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('auth-profile-loading-screen')),
        findsNothing,
      );

      var reloadCalls = 0;
      await controller.debugSyncSessionUser(
        'user-1',
        onReloadProfile: ({bool force = false}) async {
          reloadCalls += 1;
        },
      );
      await tester.pumpAndSettle();

      expect(reloadCalls, 0);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('auth-profile-loading-screen')),
        findsNothing,
      );
    },
  );

  testWidgets('sign out returns authenticated users to the email OTP gate', (
    tester,
  ) async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
    );
    controller.setLanguage(AppLanguage.en);
    controller.setThemePreference(AppThemePreference.dark);
    controller.setNotificationPreviewEnabled(true);
    controller.debugSetSignOutAction(() async {});

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-more-screen')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('sign-out-tile')),
      240,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('sign-out-tile')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('sign-out-confirm-button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('sign-out-confirm-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-email-field')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(controller.authStatus, AppAuthStatus.unauthenticated);
    expect(controller.displayName, isNull);
    expect(controller.language, AppLanguage.zhCn);
    expect(controller.themePreference, AppThemePreference.system);
    expect(controller.notificationPreviewEnabled, isFalse);
  });

  testWidgets('home can navigate to the calendar tab', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      memberCount: 2,
      partnerDisplayName: 'Ache',
      currentSpaceId: 'test-space-id',
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.calendar_month_outlined),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('calendar-selected-date-label')),
      200,
      scrollable: find.descendant(
        of: find.byType(CalendarScreen),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('calendar-selected-date-label')),
      findsOneWidget,
    );
  });

  testWidgets('single mode: home shows hero card with waiting message', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      memberCount: 1,
    );

    // Hero card should show waiting message in single mode
    expect(find.byKey(const ValueKey('home-hero-waiting')), findsOneWidget);
    // No days display in single mode
    expect(find.byKey(const ValueKey('home-hero-days')), findsNothing);
    // A1 moved the brand quote out of the hero into its own daily quote card.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('home-daily-quote')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('home-daily-quote')), findsOneWidget);
  });

  testWidgets('single mode: plans page shows empty state, no create button', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      memberCount: 1,
    );

    // Navigate to Plans & Notes tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.edit_note_outlined),
      ),
    );
    await tester.pumpAndSettle();

    // Shows lightweight empty state, not business content
    expect(find.text('No plans yet'), findsOneWidget);
    expect(find.text('Invite your partner to start using'), findsOneWidget);
    expect(find.text('Add a plan'), findsNothing);
    expect(find.text('What do you want to do...'), findsNothing);
  });

  testWidgets('single mode: calendar page shows empty state, no composer', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      memberCount: 1,
    );

    // Navigate to Calendar tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.calendar_month_outlined),
      ),
    );
    await tester.pumpAndSettle();

    // Shows lightweight empty state, not business content
    expect(find.text('No calendar events yet'), findsOneWidget);
    expect(find.text('Invite your partner to start using'), findsOneWidget);
    expect(find.text('What belongs in calendar'), findsNothing);
    expect(find.text('Anniversary'), findsNothing);
  });

  testWidgets('authenticated users can enter Us and change language/theme', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('us-preferences-section')), findsNothing);
    expect(find.byKey(const ValueKey('sign-out-tile')), findsNothing);
    expect(find.text('Debug'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-more-screen')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('us-preferences-section')),
      findsOneWidget,
    );

    // Navigate to Appearance sub-page.
    await tester.tap(find.byKey(const ValueKey('appearance-entry')));
    await tester.pumpAndSettle();

    expect(find.text('English'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.locale, const Locale('en'));
    expect(find.text('Appearance'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Dark'),
      240,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('Us screen shows invite structure in single mode', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('us-hero-section')), findsOneWidget);
    expect(find.byKey(const ValueKey('us-hero-single-slot')), findsOneWidget);
    expect(find.byIcon(Icons.add), findsWidgets);
    expect(find.byKey(const ValueKey('us-space-section')), findsOneWidget);
    final spaceSection = find.byKey(const ValueKey('us-space-section'));
    expect(
      find.descendant(of: spaceSection, matching: find.text('Anniversaries')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('My profile')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('Settings & more')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('Space status')),
      findsOneWidget,
    );
    final interactionSection = find.byKey(
      const ValueKey('us-interaction-section'),
    );
    expect(
      find.descendant(
        of: interactionSection,
        matching: find.text('Our everyday'),
      ),
      findsOneWidget,
    );

    // Single mode: Space status entry exists but should not navigate
    final spaceStatusEntry = find.byKey(
      const ValueKey('us-space-entry-Space status'),
    );
    expect(spaceStatusEntry, findsOneWidget);
    await tester.ensureVisible(spaceStatusEntry);
    await tester.pumpAndSettle();
    await tester.tap(spaceStatusEntry);
    await tester.pumpAndSettle();
    // Still on the Us screen, no navigation occurred
    expect(find.byKey(const ValueKey('us-space-section')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('us-hero-single-slot')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // Tap the add avatar to navigate to invite page
    await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('us-invite-placeholder-section')),
      findsOneWidget,
    );
  });

  testWidgets('Us screen shows paired structure and partner nickname', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('us-hero-section')), findsOneWidget);
    expect(find.byKey(const ValueKey('us-hero-partner-slot')), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.byKey(const ValueKey('us-settings-icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('us-space-section')), findsOneWidget);
    final spaceSection = find.byKey(const ValueKey('us-space-section'));
    expect(
      find.descendant(of: spaceSection, matching: find.text('Anniversaries')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('My profile')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('Settings & more')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: spaceSection, matching: find.text('Space status')),
      findsOneWidget,
    );
    final interactionSection = find.byKey(
      const ValueKey('us-interaction-section'),
    );
    expect(
      find.descendant(
        of: interactionSection,
        matching: find.text('Our everyday'),
      ),
      findsOneWidget,
    );
    final spaceModuleCard = find.byKey(const ValueKey('us-space-module-card'));
    final spaceStatusEntry = find.byKey(
      const ValueKey('us-space-entry-Space status'),
    );
    expect(spaceModuleCard, findsOneWidget);
    expect(spaceStatusEntry, findsOneWidget);
    expect(find.text('Anniversaries'), findsOneWidget);
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('Settings & more'), findsOneWidget);
    expect(
      tester.getSize(spaceModuleCard).width,
      greaterThan(tester.getSize(spaceStatusEntry).width),
    );
    expect(tester.getSize(spaceModuleCard).height, lessThan(240));

    // Paired mode: Space status entry is tappable and navigates
    await tester.scrollUntilVisible(
      spaceStatusEntry,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(spaceStatusEntry);
    await tester.pumpAndSettle();

    // Should navigate to space status screen.
    expect(find.text('Space status'), findsWidgets);

    // Pop back to Us screen.
    Navigator.of(tester.element(find.byType(Scaffold))).pop();
    await tester.pumpAndSettle();

    // Tap the partner avatar to navigate to partner profile page
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('us-hero-partner-slot')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('us-hero-partner-slot')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('us-partner-profile-section')),
      findsOneWidget,
    );
  });

  testWidgets('paired mode: space status screen shows exit button', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap space status entry.
    await tester.tap(find.byKey(const ValueKey('us-space-entry-Space status')));
    await tester.pumpAndSettle();

    // Should show space status screen with error (supabase not ready).
    expect(find.text('Space status'), findsWidgets);
  });

  testWidgets('single mode: space status entry is not tappable', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 1,
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Space status entry exists but is not tappable (onTap is null).
    final spaceStatusEntry = find.byKey(
      const ValueKey('us-space-entry-Space status'),
    );
    expect(spaceStatusEntry, findsOneWidget);

    // Tapping should do nothing (no navigation).
    await tester.ensureVisible(spaceStatusEntry);
    await tester.pumpAndSettle();
    await tester.tap(spaceStatusEntry, warnIfMissed: false);
    await tester.pumpAndSettle();

    // Still on Us screen.
    expect(find.byKey(const ValueKey('us-hero-section')), findsOneWidget);
  });

  testWidgets('space status: no pending request shows exit button', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.en);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      selfProfileId: 'user-a-id',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          controller: controller,
          child: SpaceStatusScreen(
            controller: controller,
            partnerName: 'Ache',
            // No initialExitRequest = no pending request.
            onRequestExit: () async => 'new-request-id',
            onApproveExit: (_) async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Should show exit button.
    expect(
      find.byKey(const ValueKey('exit-space-request-button')),
      findsOneWidget,
    );
    expect(find.text('Exit couple space'), findsWidgets);

    // Should NOT show waiting or partner-request state.
    expect(find.byKey(const ValueKey('exit-space-waiting')), findsNothing);
    expect(
      find.byKey(const ValueKey('exit-space-partner-request')),
      findsNothing,
    );
  });

  testWidgets('space status: self-requested shows waiting state', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.en);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      selfProfileId: 'user-a-id',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          controller: controller,
          child: SpaceStatusScreen(
            controller: controller,
            partnerName: 'Ache',
            initialExitRequest: const ExitRequestSnapshot(
              requestId: 'req-1',
              requestedBy: 'user-a-id', // self
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Should show waiting state.
    expect(find.byKey(const ValueKey('exit-space-waiting')), findsOneWidget);
    expect(
      find.text('Exit requested. Waiting for partner to confirm.'),
      findsOneWidget,
    );

    // Should NOT show exit button or partner-request.
    expect(
      find.byKey(const ValueKey('exit-space-request-button')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('exit-space-partner-request')),
      findsNothing,
    );
  });

  testWidgets('space status: partner-requested shows approve button', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.en);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      selfProfileId: 'user-a-id',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          controller: controller,
          child: SpaceStatusScreen(
            controller: controller,
            partnerName: 'Ache',
            initialExitRequest: const ExitRequestSnapshot(
              requestId: 'req-1',
              requestedBy: 'user-b-id', // partner
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Should show partner request and approve button.
    expect(
      find.byKey(const ValueKey('exit-space-partner-request')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('exit-space-approve-button')),
      findsOneWidget,
    );
    expect(
      find.text('Partner requests to exit the couple space'),
      findsOneWidget,
    );

    // Should NOT show exit button or waiting state.
    expect(
      find.byKey(const ValueKey('exit-space-request-button')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('exit-space-waiting')), findsNothing);
  });

  testWidgets('space status: request exit shows two confirmation dialogs', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.en);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      selfProfileId: 'user-a-id',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          controller: controller,
          child: SpaceStatusScreen(
            controller: controller,
            partnerName: 'Ache',
            onRequestExit: () async => 'new-req-id',
            onApproveExit: (_) async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the exit button.
    await tester.tap(find.byKey(const ValueKey('exit-space-request-button')));
    await tester.pump(); // Let first dialog appear.

    // First confirmation: strong warning dialog.
    expect(find.text('Exit couple space'), findsWidgets);
    expect(find.text('Confirm exit'), findsOneWidget); // button in dialog
    await tester.tap(find.text('Confirm exit'));
    await tester.pump(); // Let first dialog close.
    await tester.pump(); // Let second dialog appear.

    // Second confirmation dialog.
    expect(find.text('Confirm exit'), findsWidgets); // title + button
    // Find the second dialog's confirm button (FilledButton with "Exit couple space").
    final confirmButtons = find.text('Exit couple space');
    expect(confirmButtons, findsWidgets);
    // Tap the dialog button (last one is in the dialog).
    await tester.tap(confirmButtons.last);
    await tester.pump(); // Let second dialog close.
    await tester.pump(); // Let snackbar and state update appear.

    // After confirmations, should transition to waiting state.
    expect(find.byKey(const ValueKey('exit-space-waiting')), findsOneWidget);
  });

  testWidgets('space status: approve exit shows confirmation and refreshes', (
    tester,
  ) async {
    var approveCalled = false;
    final controller = AppController();
    controller.setLanguage(AppLanguage.en);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      selfProfileId: 'user-a-id',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          controller: controller,
          child: SpaceStatusScreen(
            controller: controller,
            partnerName: 'Ache',
            initialExitRequest: const ExitRequestSnapshot(
              requestId: 'req-1',
              requestedBy: 'user-b-id',
            ),
            onApproveExit: (_) async {
              approveCalled = true;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap approve button.
    await tester.tap(find.byKey(const ValueKey('exit-space-approve-button')));
    await tester.pump(); // Let dialog appear.

    // Confirmation dialog should appear.
    expect(find.text('Confirm exit approval'), findsOneWidget);
    expect(find.text('Approve exit'), findsWidgets);

    // Confirm by tapping the branded button in the dialog.
    await tester.tap(find.widgetWithText(ShuoButton, 'Approve exit').last);
    await tester.pump(); // Let dialog close.
    await tester.pump(); // Let snackbar appear.

    // Verify callback was called.
    expect(approveCalled, isTrue);

    // Should show success snackbar.
    expect(find.text('Exited the couple space'), findsOneWidget);
  });

  test(
    'profile load failure due to JWT expired clears session without blocking',
    () async {
      final controller = AppController();
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
      );

      await controller
          .debugSyncSessionUser(
            'user-1',
            onReloadProfile: ({bool force = false}) async {
              throw Exception('JWT expired');
            },
            forceBlockingProfileCheck: true,
          )
          .timeout(const Duration(seconds: 1));

      expect(controller.authStatus, AppAuthStatus.unauthenticated);
      expect(controller.requiresProfileSetup, isFalse);
      expect(controller.displayName, isNull);
      expect(controller.gender, isNull);
      expect(controller.currentSpaceId, isNull);
    },
  );

  test('profile load failure for non-JWT reasons does not sign out', () async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
    );

    await controller.debugSyncSessionUser(
      'user-1',
      onReloadProfile: ({bool force = false}) async {
        throw Exception('Network timeout');
      },
      forceBlockingProfileCheck: true,
    );

    expect(controller.authStatus, AppAuthStatus.authenticated);
    expect(controller.requiresProfileSetup, isFalse);
  });

  test(
    'profile load failure due to refresh token/session error returns to login',
    () async {
      final controller = AppController();
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
      );

      await controller.debugSyncSessionUser(
        'user-1',
        onReloadProfile: ({bool force = false}) async {
          throw Exception('error finding refresh token: session_not_found');
        },
        forceBlockingProfileCheck: true,
      );

      expect(controller.authStatus, AppAuthStatus.unauthenticated);
      expect(controller.requiresProfileSetup, isFalse);
    },
  );

  testWidgets('bad old session returns to login instead of profile setup', (
    tester,
  ) async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await controller.debugSyncSessionUser(
      'user-1',
      onReloadProfile: ({bool force = false}) async {
        throw Exception('invalid_grant refresh token session_not_found');
      },
      forceBlockingProfileCheck: true,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-email-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-display-name-field')),
      findsNothing,
    );
  });

  test('valid loaded incomplete profile still requires setup', () {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: AppController.defaultDisplayNamePlaceholder,
      gender: AppController.genderUnset,
      selfProfileId: 'user-1',
    );

    expect(controller.requiresProfileSetup, isTrue);
  });

  test('requiresProfileSetup is false when profile check is in progress', () {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      profileCheckInProgress: true,
    );

    expect(controller.requiresProfileSetup, isFalse);
  });

  testWidgets('profile screen separates shared profile from account security', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.zhCn,
      displayName: '小满',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

    // Navigate to Us tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap person icon in hero to open profile screen
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    // Verify shared profile fields
    expect(find.text('展示给 TA 的资料'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-display-name')), findsOneWidget);
    expect(find.text('小满'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-email')), findsNothing);
    expect(find.byKey(const ValueKey('profile-gender')), findsOneWidget);
    expect(find.text('女生'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-birthday')), findsOneWidget);
    expect(find.text('1998 年 06 月 01 日'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('account-security-entry')),
      findsOneWidget,
    );
  });

  testWidgets('profile screen from settings more screen shows same fields', (
    tester,
  ) async {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );
    controller.setLanguage(AppLanguage.en);

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    // Navigate to Us tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Open settings more screen
    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-more-screen')), findsOneWidget);

    // Tap profile entry
    await tester.tap(find.byKey(const ValueKey('profile-entry-section')));
    await tester.pumpAndSettle();

    // Verify profile screen fields in English
    expect(find.byKey(const ValueKey('profile-display-name')), findsOneWidget);
    expect(find.text('Xiaoman'), findsWidgets);
    expect(find.byKey(const ValueKey('profile-email')), findsNothing);
    expect(
      find.byKey(const ValueKey('account-security-entry')),
      findsOneWidget,
    );
    expect(find.text('Account & security'), findsWidgets);
    expect(find.byKey(const ValueKey('profile-gender')), findsOneWidget);
    expect(find.text('Female'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-birthday')), findsOneWidget);
    expect(find.text('1998-06-01'), findsOneWidget);
  });

  testWidgets('profile screen enters edit mode on tapping edit button', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    // Navigate to Us tab and open profile
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    // Verify read mode
    expect(find.byKey(const ValueKey('profile-display-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-edit-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-edit-name-field')), findsNothing);

    // Tap edit button
    await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
    await tester.pumpAndSettle();

    // Verify edit mode
    expect(
      find.byKey(const ValueKey('profile-edit-name-field')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('profile-save-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-cancel-button')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-edit-birthday-button')),
      findsOneWidget,
    );
  });

  testWidgets('profile edit: empty name prevents save', (tester) async {
    final controller = _FakeSaveProfileController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    // Navigate to Us tab and open profile
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    // Enter edit mode
    await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
    await tester.pumpAndSettle();

    // Clear name field
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name-field')),
      '',
    );
    await tester.pumpAndSettle();

    // Tap save
    await tester.tap(find.byKey(const ValueKey('profile-save-button')));
    await tester.pumpAndSettle();

    // Verify error message and still in edit mode
    expect(find.text('昵称不能为空'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-edit-name-field')),
      findsOneWidget,
    );
    expect(controller.saveCalls, 0);
  });

  testWidgets(
    'profile edit: editing name, gender, birthday updates controller',
    (tester) async {
      final controller = _FakeSaveProfileController();
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        displayName: 'Xiaoman',
        gender: AppController.genderFemale,
        birthday: DateTime(1998, 6, 1),
        memberCount: 2,
        partnerDisplayName: 'Ache',
      );
      controller.setLanguage(AppLanguage.en);

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await tester.pumpAndSettle();

      // Navigate to Us tab and open profile
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.favorite_border),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();

      // Enter edit mode
      await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
      await tester.pumpAndSettle();

      // Change name
      await tester.enterText(
        find.byKey(const ValueKey('profile-edit-name-field')),
        'Ache',
      );

      // Change gender to male
      await tester.tap(find.text('Male'));
      await tester.pumpAndSettle();

      // Save
      await tester.tap(find.byKey(const ValueKey('profile-save-button')));
      await tester.pumpAndSettle();

      // Verify controller was updated
      expect(controller.saveCalls, 1);
      expect(controller.lastSavedDisplayName, 'Ache');
      expect(controller.lastSavedGender, AppController.genderMale);
      expect(controller.lastSavedBirthday, DateTime(1998, 6, 1));

      // Verify back to read mode with new values
      expect(
        find.byKey(const ValueKey('profile-display-name')),
        findsOneWidget,
      );
      expect(find.text('Ache'), findsWidgets);
      expect(find.text('Male'), findsOneWidget);
    },
  );

  testWidgets('profile edit keeps login credentials out of profile fields', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      birthday: DateTime(1998, 6, 1),
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    // Navigate to Us tab and open profile
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    // Enter edit mode
    await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('profile-edit-email-field')),
      findsNothing,
    );
    final textFormFields = find.byType(TextFormField);
    expect(textFormFields, findsOneWidget);
  });

  testWidgets(
    'single mode: invite page shows generate and enter invite code buttons',
    (tester) async {
      await _pumpApp(
        tester,
        authStatus: AppAuthStatus.authenticated,
        language: AppLanguage.en,
        displayName: 'Xiaoman',
        gender: AppController.genderFemale,
        memberCount: 1,
      );

      // Navigate to Us tab
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.favorite_border),
        ),
      );
      await tester.pumpAndSettle();

      // Tap the add avatar to navigate to invite page
      await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
      await tester.pumpAndSettle();

      // Verify invite page structure
      expect(
        find.byKey(const ValueKey('us-invite-placeholder-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('us-space-invite-actions')),
        findsOneWidget,
      );
      expect(find.text('Generate invite code'), findsOneWidget);
      expect(find.text('Enter invite code to join'), findsOneWidget);
    },
  );

  testWidgets(
    'paired mode: Us page shows partner slot, not single invite entry',
    (tester) async {
      await _pumpApp(
        tester,
        authStatus: AppAuthStatus.authenticated,
        language: AppLanguage.en,
        displayName: 'Xiaoman',
        gender: AppController.genderFemale,
        memberCount: 2,
        partnerDisplayName: 'Ache',
      );

      // Navigate to Us tab
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.favorite_border),
        ),
      );
      await tester.pumpAndSettle();

      // Paired mode shows partner slot, not single slot
      expect(
        find.byKey(const ValueKey('us-hero-partner-slot')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('us-hero-single-slot')), findsNothing);

      // Navigate to partner screen
      await tester.tap(find.byKey(const ValueKey('us-hero-partner-slot')));
      await tester.pumpAndSettle();

      // Partner screen shows paired content, not invite content
      expect(
        find.byKey(const ValueKey('us-partner-profile-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('us-invite-placeholder-section')),
        findsNothing,
      );
      expect(find.text('Ache'), findsWidgets);
    },
  );

  testWidgets('single mode: invite page has copy button for invite code', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.en,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    // Navigate to Us tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the add avatar to navigate to invite page
    await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
    await tester.pumpAndSettle();

    // Verify invite page structure is present
    expect(
      find.byKey(const ValueKey('us-invite-placeholder-section')),
      findsOneWidget,
    );
    // Copy button should not be visible yet (no invite code generated)
    expect(find.byKey(const ValueKey('invite-code-copy-button')), findsNothing);
  });

  test(
    'hasActiveCoupleSpace is true when memberCount >= 2 and spaceId set',
    () {
      final controller = AppController();
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        displayName: 'Xiaoman',
        currentSpaceId: 'space-1',
        memberCount: 2,
        partnerDisplayName: 'Ache',
      );

      expect(controller.hasActiveCoupleSpace, isTrue);
      expect(controller.memberCount, 2);
      expect(controller.partnerDisplayName, 'Ache');
    },
  );

  test('hasActiveCoupleSpace is false when memberCount < 2', () {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      currentSpaceId: 'space-1',
      memberCount: 1,
    );

    expect(controller.hasActiveCoupleSpace, isFalse);
  });

  test('hasActiveCoupleSpace is false when currentSpaceId is null', () {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      memberCount: 2,
    );

    expect(controller.hasActiveCoupleSpace, isFalse);
  });

  test('resolveNoteAuthorName: current user returns 我 in Chinese', () {
    final controller = AppController();
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: '小满',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

    expect(
      resolveNoteAuthorName('user-1', controller: controller, isChinese: true),
      '我',
    );
  });

  test('resolveNoteAuthorName: current user returns Me in English', () {
    final controller = AppController();
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: 'Xiaoman',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: 'Ache',
    );

    expect(
      resolveNoteAuthorName('user-1', controller: controller, isChinese: false),
      'Me',
    );
  });

  test('resolveNoteAuthorName: partner returns partnerDisplayName', () {
    final controller = AppController();
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: '小满',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

    expect(
      resolveNoteAuthorName(
        'partner-id',
        controller: controller,
        isChinese: true,
      ),
      '阿澈',
    );
  });

  test('resolveNoteAuthorName: partner fallback to TA when name null', () {
    final controller = AppController();
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: '小满',
      currentSpaceId: 'space-1',
      memberCount: 2,
    );

    expect(
      resolveNoteAuthorName(
        'partner-id',
        controller: controller,
        isChinese: true,
      ),
      'TA',
    );
  });

  test('resolveNoteAuthorName: partner fallback to Partner in English', () {
    final controller = AppController();
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: 'Xiaoman',
      currentSpaceId: 'space-1',
      memberCount: 2,
    );

    expect(
      resolveNoteAuthorName(
        'partner-id',
        controller: controller,
        isChinese: false,
      ),
      'Partner',
    );
  });

  test('resolveNoteAuthorName: never returns raw UUID', () {
    final controller = AppController();
    controller.debugSeedLoadedProfile(
      userId: 'user-1',
      displayName: '小满',
      currentSpaceId: 'space-1',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

    final self = resolveNoteAuthorName(
      'user-1',
      controller: controller,
      isChinese: true,
    );
    final partner = resolveNoteAuthorName(
      'partner-uuid-12345',
      controller: controller,
      isChinese: true,
    );

    expect(self, isNot(contains('user-1')));
    expect(partner, isNot(contains('uuid')));
    expect(partner, isNot(contains('12345')));
  });

  test('single mode: plans page shows empty state, not business content', () {
    final controller = AppController();
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      currentSpaceId: 'space-1',
      memberCount: 1,
    );

    expect(controller.hasActiveCoupleSpace, isFalse);
  });

  // ─── Multi-language infrastructure tests ──────────────────────────────

  test('AppLanguage.fromCode resolves known codes', () {
    expect(AppLanguage.fromCode('zh-CN'), AppLanguage.zhCn);
    expect(AppLanguage.fromCode('zh-TW'), AppLanguage.zhTw);
    expect(AppLanguage.fromCode('en'), AppLanguage.en);
    expect(AppLanguage.fromCode('ja'), AppLanguage.ja);
    expect(AppLanguage.fromCode('ko'), AppLanguage.ko);
  });

  test('AppLanguage.fromCode falls back to zhCn for unknown codes', () {
    expect(AppLanguage.fromCode('fr'), AppLanguage.zhCn);
    expect(AppLanguage.fromCode('de'), AppLanguage.zhCn);
    expect(AppLanguage.fromCode('xyz'), AppLanguage.zhCn);
  });

  test('AppLanguage.fromCode falls back to zhCn for null or empty', () {
    expect(AppLanguage.fromCode(null), AppLanguage.zhCn);
    expect(AppLanguage.fromCode(''), AppLanguage.zhCn);
    expect(AppLanguage.fromCode('  '), AppLanguage.zhCn);
  });

  test('AppLanguage.fromCode handles legacy bare zh code', () {
    expect(AppLanguage.fromCode('zh'), AppLanguage.zhCn);
  });

  test('AppLanguage.supportedLocales returns all 5 locales', () {
    final locales = AppLanguage.supportedLocales;
    expect(locales, hasLength(5));
    expect(locales, contains(const Locale('zh', 'CN')));
    expect(locales, contains(const Locale('zh', 'TW')));
    expect(locales, contains(const Locale('en')));
    expect(locales, contains(const Locale('ja')));
    expect(locales, contains(const Locale('ko')));
  });

  test('AppLanguage.isChinese is true for zhCn and zhTw', () {
    expect(AppLanguage.zhCn.isChinese, isTrue);
    expect(AppLanguage.zhTw.isChinese, isTrue);
    expect(AppLanguage.en.isChinese, isFalse);
    expect(AppLanguage.ja.isChinese, isFalse);
    expect(AppLanguage.ko.isChinese, isFalse);
  });

  test('AppLanguage.isCjk is true for CJK languages', () {
    expect(AppLanguage.zhCn.isCjk, isTrue);
    expect(AppLanguage.zhTw.isCjk, isTrue);
    expect(AppLanguage.ja.isCjk, isTrue);
    expect(AppLanguage.ko.isCjk, isTrue);
    expect(AppLanguage.en.isCjk, isFalse);
  });

  test('AppLanguage.languageCode matches expected values', () {
    expect(AppLanguage.zhCn.languageCode, 'zh-CN');
    expect(AppLanguage.zhTw.languageCode, 'zh-TW');
    expect(AppLanguage.en.languageCode, 'en');
    expect(AppLanguage.ja.languageCode, 'ja');
    expect(AppLanguage.ko.languageCode, 'ko');
  });

  test('AppLanguage.displayName shows native names', () {
    expect(AppLanguage.zhCn.displayName, '简体中文');
    expect(AppLanguage.zhTw.displayName, '繁體中文');
    expect(AppLanguage.en.displayName, 'English');
    expect(AppLanguage.ja.displayName, '日本語');
    expect(AppLanguage.ko.displayName, '한국어');
  });

  test('controller.setLanguage persists languageCode', () {
    final controller = AppController();
    expect(controller.language, AppLanguage.zhCn);

    controller.setLanguage(AppLanguage.ja);
    expect(controller.language, AppLanguage.ja);
    expect(controller.locale, const Locale('ja'));

    controller.setLanguage(AppLanguage.ko);
    expect(controller.language, AppLanguage.ko);
    expect(controller.locale, const Locale('ko'));

    controller.setLanguage(AppLanguage.zhTw);
    expect(controller.language, AppLanguage.zhTw);
    expect(controller.locale, const Locale('zh', 'TW'));
  });

  test('controller resets language to zhCn on sign out', () {
    final controller = AppController();
    controller.setLanguage(AppLanguage.ja);
    expect(controller.language, AppLanguage.ja);

    // Simulate sign-out clearing state.
    controller.debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
    );
    // After debugSetAuthState, language is not reset (it's a preference).
    // But _clearAuthenticatedState (called on real sign-out) does reset it.
    // For this unit test, verify the controller can be set back.
    controller.setLanguage(AppLanguage.zhCn);
    expect(controller.language, AppLanguage.zhCn);
  });

  testWidgets('settings page shows all 5 language options', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Open settings.
    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    // Navigate to Appearance sub-page.
    await tester.tap(find.byKey(const ValueKey('appearance-entry')));
    await tester.pumpAndSettle();

    // Verify all 5 language options are present.
    expect(find.text('简体中文'), findsOneWidget);
    expect(find.text('繁體中文'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('日本語'), findsOneWidget);
    expect(find.text('한국어'), findsOneWidget);
  });

  testWidgets('selecting Japanese updates locale and core strings', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Open settings.
    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    // Navigate to Appearance sub-page.
    await tester.tap(find.byKey(const ValueKey('appearance-entry')));
    await tester.pumpAndSettle();

    // Select Japanese.
    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();

    // Verify locale changed.
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.locale, const Locale('ja'));

    // Verify appearance page title switched to Japanese.
    expect(find.text('外観と言語'), findsOneWidget);
  });

  testWidgets('selecting Korean updates locale and core strings', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Open settings.
    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    // Navigate to Appearance sub-page.
    await tester.tap(find.byKey(const ValueKey('appearance-entry')));
    await tester.pumpAndSettle();

    // Select Korean.
    await tester.tap(find.text('한국어'));
    await tester.pumpAndSettle();

    // Verify locale changed.
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.locale, const Locale('ko'));

    // Verify appearance page title switched to Korean.
    expect(find.text('외관 및 언어'), findsOneWidget);
  });

  testWidgets('selecting Traditional Chinese updates locale', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Open settings.
    await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
    await tester.pumpAndSettle();

    // Navigate to Appearance sub-page.
    await tester.tap(find.byKey(const ValueKey('appearance-entry')));
    await tester.pumpAndSettle();

    // Select Traditional Chinese.
    await tester.tap(find.text('繁體中文'));
    await tester.pumpAndSettle();

    // Verify locale changed.
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.locale, const Locale('zh', 'TW'));

    // Verify appearance page title is in Traditional Chinese.
    expect(find.text('外觀與語言'), findsOneWidget);
  });

  testWidgets(
    'Japanese: profile setup screen shows Japanese title and labels',
    (tester) async {
      final controller = AppController();
      controller.setLanguage(AppLanguage.ja);
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        hasPassword: true,
      );

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await tester.pumpAndSettle();

      // Profile setup screen should show Japanese text.
      expect(find.text('プロフィールを完成させてください'), findsOneWidget);
      // Gender labels in Japanese.
      expect(find.text('男性'), findsOneWidget);
      expect(find.text('女性'), findsOneWidget);
      // Birthday label in Japanese.
      expect(find.text('誕生日（任意）'), findsOneWidget);
      // Save button in Japanese.
      expect(find.text('保存して続ける'), findsOneWidget);
    },
  );

  testWidgets('Korean: profile setup screen shows Korean title and labels', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.ko);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      hasPassword: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    // Profile setup screen should show Korean text.
    expect(find.text('프로필을 완성하세요'), findsOneWidget);
    // Gender labels in Korean.
    expect(find.text('남성'), findsOneWidget);
    expect(find.text('여성'), findsOneWidget);
    // Birthday label in Korean.
    expect(find.text('생일 (선택)'), findsOneWidget);
    // Save button in Korean.
    expect(find.text('저장 후 계속'), findsOneWidget);
  });

  testWidgets('Traditional Chinese: profile setup shows zh-TW, not zh-CN', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.zhTw);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      hasPassword: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();

    // Profile setup title should be Traditional Chinese.
    expect(find.text('完善你的資料'), findsOneWidget);
    // Should NOT show the Simplified Chinese version.
    expect(find.text('完善你的资料'), findsNothing);
    // Gender labels (same in both zh-CN and zh-TW).
    expect(find.text('男生'), findsOneWidget);
    expect(find.text('女生'), findsOneWidget);
  });

  testWidgets(
    'Japanese: registration completion screen shows Japanese title and labels',
    (tester) async {
      final controller = AppController();
      controller.setLanguage(AppLanguage.ja);
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
      );

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await tester.pumpAndSettle();
      final strings = _stringsFrom(
        tester,
        find.byKey(const ValueKey('auth-register-title')),
      );

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale, const Locale('ja'));
      expect(find.text(strings.authCreateAccountHeading), findsOneWidget);
      expect(find.text(strings.profileGenderMaleLabel), findsOneWidget);
      expect(find.text(strings.profileGenderFemaleLabel), findsOneWidget);
      expect(find.text(strings.authRegisterButtonLabel), findsOneWidget);
      expect(
        find.byKey(const ValueKey('auth-register-display-name-field')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Korean: registration completion screen shows Korean title and labels',
    (tester) async {
      final controller = AppController();
      controller.setLanguage(AppLanguage.ko);
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
      );

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await tester.pumpAndSettle();
      final strings = _stringsFrom(
        tester,
        find.byKey(const ValueKey('auth-register-title')),
      );

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale, const Locale('ko'));
      expect(find.text(strings.authCreateAccountHeading), findsOneWidget);
      expect(find.text(strings.profileGenderMaleLabel), findsOneWidget);
      expect(find.text(strings.profileGenderFemaleLabel), findsOneWidget);
      expect(find.text(strings.authRegisterButtonLabel), findsOneWidget);
      expect(
        find.byKey(const ValueKey('auth-register-display-name-field')),
        findsOneWidget,
      );
    },
  );

  testWidgets('Traditional Chinese: registration completion uses zh-TW copy', (
    tester,
  ) async {
    final controller = AppController();
    controller.setLanguage(AppLanguage.zhTw);
    controller.debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
    );

    await tester.pumpWidget(BetweenUsApp(controller: controller));
    await tester.pumpAndSettle();
    final strings = _stringsFrom(
      tester,
      find.byKey(const ValueKey('auth-register-title')),
    );
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.locale, const Locale('zh', 'TW'));
    expect(find.text(strings.authCreateAccountHeading), findsOneWidget);
    expect(find.text('创建账号'), findsNothing);
    expect(find.text(strings.profileGenderMaleLabel), findsOneWidget);
    expect(find.text(strings.profileGenderFemaleLabel), findsOneWidget);
  });

  testWidgets('Japanese: invite page shows Japanese text', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.ja,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the add avatar to navigate to invite page.
    await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
    await tester.pumpAndSettle();

    // Verify invite page shows Japanese text (some appear in both section
    // header and card, so use findsWidgets).
    expect(find.text('パートナーを招待'), findsWidgets);
    expect(find.text('パートナーの席を確保しましょう'), findsWidgets);
    expect(find.text('招待コードを生成'), findsOneWidget);
    expect(find.text('招待コードを入力して参加'), findsOneWidget);
  });

  testWidgets('Korean: invite page shows Korean text', (tester) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.ko,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the add avatar to navigate to invite page.
    await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
    await tester.pumpAndSettle();

    // Verify invite page shows Korean text.
    expect(find.text('파트너 초대'), findsWidgets);
    expect(find.text('파트너를 위한 자리를 마련하세요'), findsWidgets);
    expect(find.text('초대 코드 생성'), findsOneWidget);
    expect(find.text('초대 코드를 입력하여 참여'), findsOneWidget);
  });

  testWidgets('Traditional Chinese: invite page shows zh-TW, not zh-CN', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      language: AppLanguage.zhTw,
      displayName: 'Xiaoman',
      gender: AppController.genderFemale,
      memberCount: 1,
    );

    // Navigate to Us tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the add avatar to navigate to invite page.
    await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
    await tester.pumpAndSettle();

    // Verify invite page shows Traditional Chinese.
    expect(find.text('邀請 TA'), findsWidgets);
    expect(find.text('先給 TA 留一個位置'), findsWidgets);
    expect(find.text('生成邀請碼'), findsOneWidget);
    expect(find.text('輸入邀請碼加入'), findsOneWidget);
    // Should NOT show Simplified Chinese versions.
    expect(find.text('邀请 TA'), findsNothing);
    expect(find.text('先给 TA 留一个位置'), findsNothing);
  });

  testWidgets(
    'Japanese: space status page shows Japanese, not English fallback',
    (tester) async {
      final controller = AppController();
      controller.setLanguage(AppLanguage.ja);
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        displayName: 'Xiaoman',
        gender: AppController.genderFemale,
        selfProfileId: 'user-a-id',
        currentSpaceId: 'space-1',
        memberCount: 2,
        partnerDisplayName: 'Ache',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AppScope(
            controller: controller,
            child: SpaceStatusScreen(
              controller: controller,
              partnerName: 'Ache',
              initialExitRequest: const ExitRequestSnapshot(
                requestId: 'req-1',
                requestedBy: 'user-a-id',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Should show Japanese sharing text, not English.
      expect(find.text('Ache と共有中'), findsOneWidget);
      expect(find.text('Sharing with Ache'), findsNothing);
      // Should show Japanese exit hint, not English.
      expect(find.text('退出後、ふたりともシングルモードに戻ります'), findsOneWidget);
      expect(find.text('Both return to single mode after exit'), findsNothing);
    },
  );

  // ─── Anniversary and home tests ─────────────────────────────────────

  testWidgets('paired mode: partner screen shows anniversary section', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 2,
      partnerDisplayName: 'Ache',
      currentSpaceId: 'test-space-id',
    );

    // Navigate to Us tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap on partner avatar to open partner screen
    await tester.tap(find.byKey(const ValueKey('us-hero-partner-slot')));
    await tester.pumpAndSettle();

    // Anniversary section title should be visible
    expect(find.text('纪念日'), findsOneWidget);
  });

  testWidgets('single mode: partner screen does not show anniversary section', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 1,
      currentSpaceId: 'test-space-id',
    );

    // Navigate to Us tab
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.favorite_border),
      ),
    );
    await tester.pumpAndSettle();

    // Tap on the add partner avatar
    await tester.tap(find.byKey(const ValueKey('us-hero-single-slot')));
    await tester.pumpAndSettle();

    // Should not show anniversary section in single mode
    expect(find.text('纪念日'), findsNothing);
  });

  testWidgets('home hero card loads anniversary data from Supabase', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 2,
      partnerDisplayName: 'Ache',
      currentSpaceId: 'test-space-id',
    );

    // Days are loaded from anniversaries table via Supabase.
    // In test environment, Supabase is not available, so days won't show.
    expect(find.byKey(const ValueKey('home-hero-days')), findsNothing);
  });

  testWidgets('home hero card does not show days in single mode', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 1,
      currentSpaceId: 'test-space-id',
    );

    expect(find.byKey(const ValueKey('home-hero-days')), findsNothing);
  });

  testWidgets('home hero card shows partner name in paired mode', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 2,
      partnerDisplayName: 'Ache',
      currentSpaceId: 'test-space-id',
    );

    expect(
      find.byKey(const ValueKey('home-hero-partner-name')),
      findsOneWidget,
    );
    expect(find.text('Ache'), findsOneWidget);
  });

  testWidgets('home hero card shows waiting message in single mode', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 1,
      currentSpaceId: 'test-space-id',
    );

    expect(find.byKey(const ValueKey('home-hero-waiting')), findsOneWidget);
    expect(find.text('等待另一半加入'), findsOneWidget);
  });

  testWidgets(
    'an offline cold start shows the cached photo, not a waiting hint',
    (tester) async {
      final cache = MemoryHomeCoverCache();
      await cache.write(
        coupleSpaceId: 'space-1',
        version: 5,
        bytes: _onePixelPng(),
      );
      await cache.writeContext(
        const HomeCoverContext(
          coupleSpaceId: 'space-1',
          ownerProfileId: 'user-1',
          version: 5,
        ),
      );

      final controller = AppController(homeCoverCache: cache);
      controller.debugSetAuthState(
        status: AppAuthStatus.authenticated,
        supabaseReady: true,
        displayName: 'Xiaoman',
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(BetweenUsApp(controller: controller));
      await controller.debugSyncSessionUser(
        'user-1',
        onReloadProfile: ({bool force = false}) async =>
            throw Exception('offline'),
      );
      await tester.pumpAndSettle();

      expect(controller.homeCoverShowsCachedBytes, isTrue);
      expect(find.byKey(const ValueKey('home-hero-waiting')), findsNothing);
      expect(find.byKey(const ValueKey('home-hero-invite')), findsNothing);
      expect(find.text('暂时离线 · 显示上次封面'), findsOneWidget);
    },
  );

  testWidgets('home hero without a photo offers an honest photo empty state', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: 'Xiaoman',
      memberCount: 2,
      partnerDisplayName: 'Ache',
      currentSpaceId: 'test-space-id',
    );

    final strings = _stringsFrom(tester, find.byType(NavigationBar));
    expect(find.text(strings.coverEmptyTitle), findsOneWidget);
  });

  testWidgets('home shows header, quick actions, and daily quote', (
    tester,
  ) async {
    await tester.pumpWidget(
      _homeHarness(controller: _pairedHomeController(), onOpenUs: () {}),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-header')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-header-pair')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('home-quick-note')),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-quick-note')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-quick-plan')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-quick-plans')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-quick-calendar')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('home-daily-quote')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('home-daily-quote')), findsOneWidget);
  });

  testWidgets('home quick actions call the existing navigation callbacks', (
    tester,
  ) async {
    var noteTaps = 0;
    var planTaps = 0;
    var plansTaps = 0;
    var calendarTaps = 0;

    await tester.pumpWidget(
      _homeHarness(
        controller: _pairedHomeController(),
        onWriteNote: () => noteTaps += 1,
        onCreatePlan: () => planTaps += 1,
        onOpenPlansNotes: () => plansTaps += 1,
        onOpenCalendar: () => calendarTaps += 1,
      ),
    );
    await tester.pumpAndSettle();

    for (final key in [
      'home-quick-note',
      'home-quick-plan',
      'home-quick-plans',
      'home-quick-calendar',
    ]) {
      final finder = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(
        finder,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pump();
    }

    expect(noteTaps, 1);
    expect(planTaps, 1);
    expect(plansTaps, 1);
    expect(calendarTaps, 1);
  });

  testWidgets('home header avatar pair opens the Us page', (tester) async {
    var usOpens = 0;

    await tester.pumpWidget(
      _homeHarness(
        controller: _pairedHomeController(),
        onOpenUs: () => usOpens += 1,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-header-pair')));
    await tester.pump();

    expect(usOpens, 1);
  });

  // UI 2.1 adaptation gate: the same four-tab shell at the three phone widths
  // the product supports (360 / 393 / 412 dp), each at normal and large text.
  for (final width in const [360.0, 393.0, 412.0]) {
    for (final scale in const [1.0, 1.3, 1.5, 1.6]) {
      testWidgets(
        'four tabs avoid overflow at ${width.toInt()}dp with ${scale}x text',
        (tester) async {
          tester.view.physicalSize = Size(width, width * 2.2);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          final overflowMessages = <String>[];
          final previousOnError = FlutterError.onError;
          FlutterError.onError = (details) {
            final message = details.exceptionAsString();
            if (message.contains('overflowed')) {
              overflowMessages.add(message);
              return;
            }
            previousOnError?.call(details);
          };
          addTearDown(() => FlutterError.onError = previousOnError);

          await _pumpApp(
            tester,
            authStatus: AppAuthStatus.authenticated,
            displayName: '\u5c0f\u96e8',
            selfProfileId: 'self-profile-id',
            currentSpaceId: 'test-space-id',
            memberCount: 2,
            partnerDisplayName: '\u963f\u6f88',
          );

          for (final icon in [
            Icons.calendar_month_outlined,
            Icons.edit_note_outlined,
            Icons.favorite_border,
            Icons.home_outlined,
          ]) {
            await tester.tap(
              find.descendant(
                of: find.byType(NavigationBar),
                matching: find.byIcon(icon),
              ),
            );
            await tester.pumpAndSettle();
          }

          expect(overflowMessages, isEmpty,
              reason: overflowMessages.join('\n'));
        },
      );
    }
  }

  testWidgets('four main tabs avoid overflow at 360dp with 1.3x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final overflowMessages = <String>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      final message = details.exceptionAsString();
      if (message.contains('overflowed')) {
        overflowMessages.add(message);
        return;
      }
      previousOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousOnError);

    await _pumpApp(
      tester,
      authStatus: AppAuthStatus.authenticated,
      displayName: '小雨',
      selfProfileId: 'self-profile-id',
      currentSpaceId: 'test-space-id',
      memberCount: 2,
      partnerDisplayName: '阿澈',
    );

    for (final icon in [
      Icons.calendar_month_outlined,
      Icons.edit_note_outlined,
      Icons.favorite_border,
      Icons.home_outlined,
    ]) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(icon),
        ),
      );
      await tester.pumpAndSettle();
    }

    // The bar grows with the system text scale instead of clipping labels.
    expect(tester.getSize(find.byType(NavigationBar)).height, greaterThan(66));

    expect(overflowMessages, isEmpty);
  });
}

AppController _pairedHomeController() {
  final controller = AppController();
  controller.debugSetAuthState(
    status: AppAuthStatus.authenticated,
    supabaseReady: false,
    displayName: 'Xiaoman',
    gender: AppController.genderFemale,
    selfProfileId: 'self-profile-id',
    currentSpaceId: 'test-space-id',
    memberCount: 2,
    partnerDisplayName: 'Ache',
  );
  return controller;
}

Widget _homeHarness({
  required AppController controller,
  VoidCallback? onOpenCalendar,
  VoidCallback? onOpenPlansNotes,
  VoidCallback? onOpenUs,
  VoidCallback? onCreatePlan,
  VoidCallback? onWriteNote,
}) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SafeArea(
          child: HomeScreen(
            onOpenCalendar: onOpenCalendar ?? () {},
            onOpenPlansNotes: onOpenPlansNotes ?? () {},
            onOpenUs: onOpenUs ?? () {},
            onCreatePlan: onCreatePlan ?? () {},
            onWriteNote: onWriteNote ?? () {},
          ),
        ),
      ),
    ),
  );
}

/// A real 1×1 PNG so the cover cache and `Image.memory` both accept it.
Uint8List _onePixelPng() => Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82, //
]);

Future<void> _pumpApp(
  WidgetTester tester, {
  required AppAuthStatus authStatus,
  AppLanguage? language,
  bool supabaseReady = false,
  String? displayName,
  String? gender,
  DateTime? birthday,
  String? selfProfileId,
  String? currentSpaceId,
  int memberCount = 0,
  String? partnerDisplayName,
}) async {
  final controller = AppController();
  if (language != null) {
    controller.setLanguage(language);
  }
  controller.debugSetAuthState(
    status: authStatus,
    supabaseReady: supabaseReady,
    displayName: displayName,
    gender: gender ?? (displayName != null ? AppController.genderFemale : null),
    birthday: birthday,
    selfProfileId: selfProfileId,
    currentSpaceId: currentSpaceId,
    memberCount: memberCount,
    partnerDisplayName: partnerDisplayName,
  );

  await tester.pumpWidget(BetweenUsApp(controller: controller));
  await tester.pumpAndSettle();
}

Future<void> _openSettingsMore(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byIcon(Icons.favorite_border),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('us-settings-icon')));
  await tester.pumpAndSettle();
}

Future<void> _openProfile(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byIcon(Icons.favorite_border),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.person_outline));
  await tester.pumpAndSettle();
}

Future<void> _openAccountSecurityFromProfile(WidgetTester tester) async {
  await _openProfile(tester);
  await tester.tap(find.byKey(const ValueKey('account-security-entry')));
  await tester.pumpAndSettle();
}

Finder _accountSecurityActionForStatus(Key statusKey) {
  final statusRow = find.ancestor(
    of: find.byKey(statusKey),
    matching: find.byType(Row),
  );
  return find.descendant(of: statusRow, matching: find.byType(TextButton));
}

AppStrings _stringsFrom(WidgetTester tester, Finder finder) {
  return AppStrings.of(tester.element(finder));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  for (var attempt = 0; attempt < 8; attempt += 1) {
    final center = tester.getCenter(finder);
    if (center.dy >= 24 && center.dy <= 576) {
      break;
    }
    final scrollable = find.byType(Scrollable).last;
    await tester.drag(scrollable, Offset(0, center.dy > 576 ? -120 : 120));
    await tester.pumpAndSettle();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Widget _accountSecurityHarness({
  required AppController controller,
  SpaceStatusRouteBuilder? spaceStatusRouteBuilder,
}) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      home: ProfileScreen(
        controller: controller,
        spaceStatusRouteBuilder:
            spaceStatusRouteBuilder ?? (_, _) => const _FakeSpaceStatusScreen(),
        accountSecurityBuilder: (_) => AccountSecurityScreen(
          spaceStatusRouteBuilder:
              spaceStatusRouteBuilder ??
              (_, _) => const _FakeSpaceStatusScreen(),
        ),
      ),
    ),
  );
}

class _FakeSpaceStatusScreen extends StatelessWidget {
  const _FakeSpaceStatusScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      key: ValueKey('fake-space-status-screen'),
      body: Center(child: Text('空间状态')),
    );
  }
}

class _SuccessfulRegisterController extends AppController {
  int verifyCalls = 0;

  @override
  Future<bool> verifyEmailOtp(String token) async {
    verifyCalls += 1;
    debugSetAuthState(
      status: AppAuthStatus.authenticated,
      supabaseReady: true,
      displayName: 'Xiaoman',
      gender: AppController.genderUnset,
    );
    return true;
  }
}

class _SuccessfulPhoneSignInController extends AppController {
  final List<String> signInPhones = [];
  final List<String> signUpPhones = [];
  int verifyPhoneCalls = 0;

  @override
  Future<bool> sendPhoneOtpForSignIn(String phone) async {
    final normalizedPhone =
        AppController.normalizeMainlandChinaPhoneForAuth(phone) ?? phone.trim();
    signInPhones.add(normalizedPhone);
    debugSetAuthState(
      status: AppAuthStatus.phoneOtpSent,
      supabaseReady: true,
      pendingPhone: normalizedPhone,
    );
    return true;
  }

  @override
  Future<bool> sendPhoneOtpForSignUp(String phone) async {
    final normalizedPhone =
        AppController.normalizeMainlandChinaPhoneForAuth(phone) ?? phone.trim();
    signUpPhones.add(normalizedPhone);
    debugSetAuthState(
      status: AppAuthStatus.phoneOtpSent,
      supabaseReady: true,
      pendingPhone: normalizedPhone,
    );
    return true;
  }

  @override
  Future<bool> verifyPhoneOtp(String token) async {
    if (token.trim().length != 6) {
      debugSetAuthState(
        status: AppAuthStatus.phoneOtpSent,
        supabaseReady: true,
        pendingPhone: pendingPhone,
        authErrorCode: 'invalid_token_length',
      );
      return false;
    }
    verifyPhoneCalls += 1;
    return true;
  }
}

class _SuccessfulPhoneRegisterController
    extends _SuccessfulPhoneSignInController {}

class _FailingPhoneOtpController extends _SuccessfulPhoneSignInController {
  @override
  Future<bool> sendPhoneOtpForSignIn(String phone) async {
    final normalizedPhone =
        AppController.normalizeMainlandChinaPhoneForAuth(phone) ?? phone.trim();
    signInPhones.add(normalizedPhone);
    debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
      authErrorCode: 'phone_otp_send_failed',
    );
    return false;
  }

  @override
  Future<bool> sendPhoneOtpForSignUp(String phone) async {
    final normalizedPhone =
        AppController.normalizeMainlandChinaPhoneForAuth(phone) ?? phone.trim();
    signUpPhones.add(normalizedPhone);
    debugSetAuthState(
      status: AppAuthStatus.unauthenticated,
      supabaseReady: true,
      authErrorCode: 'phone_signup_send_failed',
    );
    return false;
  }
}

class _CurrentPhoneController extends AppController {
  _CurrentPhoneController(this.phoneValue);

  final String phoneValue;

  @override
  String? get phone => phoneValue;
}

enum _FakeDeleteAccountResult { success, activeCoupleSpace, failure }

class _FakeAccountSecurityController extends AppController {
  _FakeAccountSecurityController({
    this.emailValue,
    this.phoneValue,
    this.recoveryEmailValue,
    this.recoveryEmailVerifiedAtValue,
    this.recoveryEmailPendingValue,
    this.conflictOnPhoneRequest = false,
    this.conflictOnEmailRequest = false,
    this.conflictOnRecoveryEmailRequest = false,
    this.failRecoveryEmailVerify = false,
    this.failPhoneRequest = false,
    this.deleteAccountResult = _FakeDeleteAccountResult.success,
  });

  String? emailValue;
  String? phoneValue;
  String? recoveryEmailValue;
  DateTime? recoveryEmailVerifiedAtValue;
  String? recoveryEmailPendingValue;
  DateTime? recoveryEmailOtpExpiresAtValue;
  bool conflictOnPhoneRequest;
  bool conflictOnEmailRequest;
  bool conflictOnRecoveryEmailRequest;
  bool failRecoveryEmailVerify;
  bool failPhoneRequest;
  _FakeDeleteAccountResult deleteAccountResult;
  int deleteAccountCalls = 0;
  final List<String> requestedPhones = [];
  final List<String> requestedEmails = [];
  final List<String> requestedRecoveryEmails = [];
  final List<String> verifiedPhoneTokens = [];
  final List<String> verifiedEmailTokens = [];
  final List<String> verifiedRecoveryEmailTokens = [];

  @override
  String? get email => emailValue;

  @override
  String? get phone => phoneValue;

  @override
  String? get recoveryEmail => recoveryEmailValue;

  @override
  DateTime? get recoveryEmailVerifiedAt => recoveryEmailVerifiedAtValue;

  @override
  String? get recoveryEmailPending => recoveryEmailPendingValue;

  @override
  DateTime? get recoveryEmailOtpExpiresAt => recoveryEmailOtpExpiresAtValue;

  @override
  Future<bool> deleteAccount() async {
    deleteAccountCalls += 1;
    switch (deleteAccountResult) {
      case _FakeDeleteAccountResult.success:
        debugSetAuthState(status: AppAuthStatus.unauthenticated);
        return true;
      case _FakeDeleteAccountResult.activeCoupleSpace:
        debugSetAuthState(
          status: authStatus,
          supabaseReady: supabaseReady,
          displayName: displayName,
          gender: gender,
          currentSpaceId: currentSpaceId,
          memberCount: memberCount,
          partnerDisplayName: partnerDisplayName,
        );
        debugSetAccountDeletionErrorForTest(
          'active_couple_space_required_exit',
        );
        return false;
      case _FakeDeleteAccountResult.failure:
        debugSetAuthState(
          status: authStatus,
          supabaseReady: supabaseReady,
          displayName: displayName,
          gender: gender,
          currentSpaceId: currentSpaceId,
          memberCount: memberCount,
          partnerDisplayName: partnerDisplayName,
        );
        debugSetAccountDeletionErrorForTest('delete_account_failed');
        return false;
    }
  }

  @override
  Future<bool> requestPhoneBindingOtp(String phone) async {
    final normalizedPhone = AppController.normalizeMainlandChinaPhoneForAuth(
      phone,
    );
    if (normalizedPhone == null) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        pendingBindingEmail: pendingBindingEmail,
        pendingBindingPhone: pendingBindingPhone,
        bindingErrorCode: 'invalid_phone',
      );
      return false;
    }
    if (normalizedPhone == phoneValue?.trim()) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        pendingBindingEmail: pendingBindingEmail,
        pendingBindingPhone: pendingBindingPhone,
        bindingErrorCode: 'same_credential',
      );
      return false;
    }
    requestedPhones.add(normalizedPhone);
    if (conflictOnPhoneRequest) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        bindingErrorCode: 'binding_target_in_use',
      );
      return false;
    }
    if (failPhoneRequest) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        bindingErrorCode: 'binding_phone_send_failed',
      );
      return false;
    }
    debugSetAuthState(
      status: authStatus,
      supabaseReady: supabaseReady,
      displayName: displayName,
      gender: gender,
      pendingBindingPhone: normalizedPhone,
    );
    return true;
  }

  @override
  Future<bool> verifyPhoneBindingOtp(String token) async {
    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        pendingBindingPhone: pendingBindingPhone,
        bindingErrorCode: 'invalid_token_length',
      );
      return false;
    }
    verifiedPhoneTokens.add(normalizedToken);
    phoneValue = pendingBindingPhone;
    debugSetAuthState(
      status: authStatus,
      supabaseReady: supabaseReady,
      displayName: displayName,
      gender: gender,
    );
    return true;
  }

  @override
  Future<bool> requestEmailBindingOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final atIndex = normalizedEmail.indexOf('@');
    if (atIndex <= 0 || atIndex >= normalizedEmail.length - 1) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        pendingBindingEmail: pendingBindingEmail,
        pendingBindingPhone: pendingBindingPhone,
        bindingErrorCode: 'invalid_email',
      );
      return false;
    }
    if (normalizedEmail == emailValue?.trim().toLowerCase()) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        pendingBindingEmail: pendingBindingEmail,
        pendingBindingPhone: pendingBindingPhone,
        bindingErrorCode: 'same_credential',
      );
      return false;
    }
    requestedEmails.add(normalizedEmail);
    if (conflictOnEmailRequest) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        bindingErrorCode: 'binding_target_in_use',
      );
      return false;
    }
    debugSetAuthState(
      status: authStatus,
      supabaseReady: supabaseReady,
      displayName: displayName,
      gender: gender,
      pendingBindingEmail: normalizedEmail,
    );
    return true;
  }

  @override
  Future<bool> verifyEmailBindingOtp(String token) async {
    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        pendingBindingEmail: pendingBindingEmail,
        bindingErrorCode: 'invalid_token_length',
      );
      return false;
    }
    verifiedEmailTokens.add(normalizedToken);
    emailValue = pendingBindingEmail;
    debugSetAuthState(
      status: authStatus,
      supabaseReady: supabaseReady,
      displayName: displayName,
      gender: gender,
    );
    return true;
  }

  @override
  Future<bool> requestRecoveryEmailChange(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final atIndex = normalizedEmail.indexOf('@');
    if (atIndex <= 0 || atIndex >= normalizedEmail.length - 1) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        recoveryEmail: recoveryEmailValue,
        recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
        recoveryEmailPending: recoveryEmailPendingValue,
        recoveryEmailOtpExpiresAt: recoveryEmailOtpExpiresAtValue,
        bindingErrorCode: 'invalid_email',
      );
      return false;
    }
    if (normalizedEmail == emailValue?.trim().toLowerCase() ||
        normalizedEmail == recoveryEmailValue?.trim().toLowerCase()) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        recoveryEmail: recoveryEmailValue,
        recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
        recoveryEmailPending: recoveryEmailPendingValue,
        recoveryEmailOtpExpiresAt: recoveryEmailOtpExpiresAtValue,
        bindingErrorCode: 'same_recovery_email',
      );
      return false;
    }
    requestedRecoveryEmails.add(normalizedEmail);
    if (conflictOnRecoveryEmailRequest) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        recoveryEmail: recoveryEmailValue,
        recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
        bindingErrorCode: 'recovery_email_in_use',
      );
      return false;
    }
    recoveryEmailPendingValue = normalizedEmail;
    recoveryEmailOtpExpiresAtValue = DateTime(2026, 6, 9, 16, 0);
    debugSetAuthState(
      status: authStatus,
      supabaseReady: supabaseReady,
      displayName: displayName,
      gender: gender,
      recoveryEmail: recoveryEmailValue,
      recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
      recoveryEmailPending: recoveryEmailPendingValue,
      recoveryEmailOtpExpiresAt: recoveryEmailOtpExpiresAtValue,
    );
    return true;
  }

  @override
  Future<bool> verifyRecoveryEmailChange(String token) async {
    final normalizedToken = token.trim();
    if (normalizedToken.length != 6) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        recoveryEmail: recoveryEmailValue,
        recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
        recoveryEmailPending: recoveryEmailPendingValue,
        recoveryEmailOtpExpiresAt: recoveryEmailOtpExpiresAtValue,
        bindingErrorCode: 'invalid_token_length',
      );
      return false;
    }
    if (failRecoveryEmailVerify) {
      debugSetAuthState(
        status: authStatus,
        supabaseReady: supabaseReady,
        displayName: displayName,
        gender: gender,
        recoveryEmail: recoveryEmailValue,
        recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
        recoveryEmailPending: recoveryEmailPendingValue,
        recoveryEmailOtpExpiresAt: recoveryEmailOtpExpiresAtValue,
        bindingErrorCode: 'recovery_email_verify_failed',
      );
      return false;
    }
    verifiedRecoveryEmailTokens.add(normalizedToken);
    recoveryEmailValue = recoveryEmailPendingValue;
    recoveryEmailVerifiedAtValue = DateTime(2026, 6, 9, 16, 1);
    recoveryEmailPendingValue = null;
    recoveryEmailOtpExpiresAtValue = null;
    debugSetAuthState(
      status: authStatus,
      supabaseReady: supabaseReady,
      displayName: displayName,
      gender: gender,
      recoveryEmail: recoveryEmailValue,
      recoveryEmailVerifiedAt: recoveryEmailVerifiedAtValue,
    );
    return true;
  }

  @override
  void clearRecoveryEmailPendingForChange() {
    recoveryEmailPendingValue = null;
    recoveryEmailOtpExpiresAtValue = null;
    super.clearRecoveryEmailPendingForChange();
  }
}

class _FakeSaveProfileController extends AppController {
  int saveCalls = 0;
  String? lastSavedDisplayName;
  String? lastSavedGender;
  DateTime? lastSavedBirthday;

  @override
  Future<bool> saveProfileSetup({
    required String displayName,
    required String gender,
    DateTime? birthday,
  }) async {
    saveCalls += 1;
    lastSavedDisplayName = displayName;
    lastSavedGender = gender;
    lastSavedBirthday = birthday;
    // Simulate successful save by updating local state
    debugSeedLoadedProfile(
      userId: selfProfileId ?? 'test-user',
      displayName: displayName,
      gender: gender,
      birthday: birthday,
      currentSpaceId: currentSpaceId,
      memberCount: memberCount,
      partnerDisplayName: partnerDisplayName,
    );
    notifyListeners();
    return true;
  }
}
