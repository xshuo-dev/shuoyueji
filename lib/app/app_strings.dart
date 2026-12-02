import 'package:flutter/material.dart';

import '../features/home/home_cover.dart';
import 'app_controller.dart';

class AppStrings {
  const AppStrings._(this.language);

  /// Test-only entry point. Production widgets read the language through
  /// [AppStrings.of] so the app controller stays the single source of truth.
  @visibleForTesting
  const AppStrings.forLanguage(this.language);

  /// Non-widget services (for example local notifications) use this entry
  /// point with the controller's current [AppLanguage].
  factory AppStrings.forAppLanguage(AppLanguage language) =>
      AppStrings._(language);

  final AppLanguage language;

  /// Whether the current language is a Chinese variant (zh-CN or zh-TW).
  /// Used for layout/formatting hints and as a fallback gate for inline copy.
  bool get isChinese => language.isChinese;

  static AppStrings of(BuildContext context) {
    final controller = AppScope.of(context);
    return AppStrings._(controller.language);
  }

  /// Resolve a string for the current language with automatic fallback to zh-CN.
  ///
  /// Every string getter should call this instead of using `isChinese ? ... : ...`.
  /// Core path strings provide all 5 translations; non-core strings provide
  /// zh-CN + en and let other languages fall back to zh-CN.
  String _resolve({
    required String zhCn,
    String? zhTw,
    String? en,
    String? ja,
    String? ko,
  }) {
    return switch (language) {
      AppLanguage.zhCn => zhCn,
      AppLanguage.zhTw => zhTw ?? zhCn,
      AppLanguage.en => en ?? zhCn,
      AppLanguage.ja => ja ?? zhCn,
      AppLanguage.ko => ko ?? zhCn,
    };
  }

  String get appName => '烁悦纪';
  String get authSignInTitle =>
      _resolve(zhCn: '登录', zhTw: '登入', en: 'Sign In', ja: 'ログイン', ko: '로그인');
  String get authRegisterTitle => _resolve(
    zhCn: '创建账号',
    zhTw: '建立帳號',
    en: 'Create Account',
    ja: 'アカウント作成',
    ko: '계정 생성',
  );
  String get authSignInSubtitle => _resolve(
    zhCn: '登录后才能进入属于你们的情侣共享空间。',
    zhTw: '登入後才能進入屬於你們的情侶共享空間。',
    en: 'Sign in before entering your shared space together.',
    ja: 'ログインしてから二人の共有スペースに入りましょう。',
    ko: '로그인 후 두 사람의 공유 공간에 들어갈 수 있습니다.',
  );
  String get authRegisterSubtitle => _resolve(
    zhCn: '为你们的情侣共享空间创建一个新账号。',
    zhTw: '為你們的情侶共享空間建立一個新帳號。',
    en: 'Create a new account for your shared couple space.',
    ja: '二人の共有スペース用の新しいアカウントを作成します。',
    ko: '두 사람의 공유 공간을 위한 새 계정을 만드세요.',
  );
  String get authCheckingSessionLabel => _resolve(
    zhCn: '正在检查登录状态...',
    zhTw: '正在檢查登入狀態...',
    en: 'Checking your session...',
    ja: 'セッションを確認中...',
    ko: '세션 확인 중...',
  );
  String get authRetryLabel =>
      _resolve(zhCn: '重试', zhTw: '重試', en: 'Retry', ja: '再試行', ko: '재시도');
  String get authEmailLabel =>
      _resolve(zhCn: '邮箱', zhTw: '電子郵件', en: 'Email', ja: 'メールアドレス', ko: '이메일');
  String get authEmailHint => _resolve(
    zhCn: '输入接收验证码的邮箱',
    zhTw: '輸入接收驗證碼的電子郵件',
    en: 'Enter the email that should receive the code',
    ja: '認証コードを受け取るメールアドレスを入力',
    ko: '인증 코드를 받을 이메일을 입력하세요',
  );
  String get authEmailMethodLabel =>
      _resolve(zhCn: '邮箱', zhTw: '電子郵件', en: 'Email');
  String get authPhoneMethodLabel =>
      _resolve(zhCn: '手机号', zhTw: '手機號', en: 'Phone');
  String get authPhoneLabel =>
      _resolve(zhCn: '手机号', zhTw: '手機號', en: 'Phone number');
  String get authPhoneHint => _resolve(
    zhCn: '输入 11 位大陆手机号，不需要填写 +86',
    zhTw: '輸入 11 位大陸手機號，不需要填寫 +86',
    en: 'Enter an 11-digit mainland China phone number, without +86',
  );
  String get authOtpLabel => _resolve(
    zhCn: '验证码',
    zhTw: '驗證碼',
    en: 'Verification code',
    ja: '認証コード',
    ko: '인증 코드',
  );
  String get authOtpHint => _resolve(
    zhCn: '输入 6 位数字',
    zhTw: '輸入 6 位數字',
    en: 'Enter 6 digits',
    ja: '6桁の数字を入力',
    ko: '6자리 숫자 입력',
  );
  String get authChangeEmailLabel => _resolve(
    zhCn: '更换邮箱',
    zhTw: '更換電子郵件',
    en: 'Change email',
    ja: 'メールアドレス変更',
    ko: '이메일 변경',
  );
  String get authChangePhoneLabel =>
      _resolve(zhCn: '更换手机号', zhTw: '更換手機號', en: 'Change phone');
  String get authSendSignInCodeLabel => _resolve(
    zhCn: '发送登录验证码',
    zhTw: '發送登入驗證碼',
    en: 'Send sign-in code',
    ja: 'ログインコードを送信',
    ko: '로그인 코드 전송',
  );
  String get authSendRegisterCodeLabel => _resolve(
    zhCn: '发送注册验证码',
    zhTw: '發送註冊驗證碼',
    en: 'Send sign-up code',
    ja: '登録コードを送信',
    ko: '가입 코드 전송',
  );
  String get authSendPhoneSignInCodeLabel => _resolve(
    zhCn: '发送手机号登录验证码',
    zhTw: '發送手機號登入驗證碼',
    en: 'Send phone sign-in code',
  );
  String get authSendPhoneRegisterCodeLabel => _resolve(
    zhCn: '发送手机号注册验证码',
    zhTw: '發送手機號註冊驗證碼',
    en: 'Send phone sign-up code',
  );
  String get authVerifyAndSignInLabel => _resolve(
    zhCn: '验证并登录',
    zhTw: '驗證並登入',
    en: 'Verify and sign in',
    ja: '確認してログイン',
    ko: '확인 후 로그인',
  );
  String get authVerifyAndCreateAccountLabel => _resolve(
    zhCn: '验证并创建账号',
    zhTw: '驗證並建立帳號',
    en: 'Verify and create account',
    ja: '確認してアカウント作成',
    ko: '확인 후 계정 생성',
  );
  String get authGoRegisterLabel => _resolve(
    zhCn: '没有账号？去注册',
    zhTw: '沒有帳號？去註冊',
    en: 'No account? Create one',
    ja: 'アカウントがない方は新規登録',
    ko: '계정이 없으신가요? 가입하기',
  );
  String get authGoSignInLabel => _resolve(
    zhCn: '已有账号？去登录',
    zhTw: '已有帳號？去登入',
    en: 'Already have an account? Sign in',
    ja: 'アカウントをお持ちの方はログイン',
    ko: '이미 계정이 있으신가요? 로그인',
  );
  String get authOtpStepSubtitle => _resolve(
    zhCn: '请在 App 内输入 6 位验证码完成验证。',
    zhTw: '請在 App 內輸入 6 位驗證碼完成驗證。',
    en: 'Enter the 6-digit code here to complete verification.',
    ja: '6桁のコードを入力して認証を完了してください。',
    ko: '6자리 코드를 입력하여 인증을 완료하세요.',
  );
  String authCodeSentTo(String email) => _resolve(
    zhCn: '验证码已发送至 $email',
    zhTw: '驗證碼已發送至 $email',
    en: 'A code has been sent to $email',
    ja: 'コードが$emailに送信されました',
    ko: '코드가 $email로 전송되었습니다',
  );
  String authPhoneCodeSentTo(String phone) => _resolve(
    zhCn: '验证码已发送至 $phone',
    zhTw: '驗證碼已發送至 $phone',
    en: 'A code has been sent to $phone',
  );
  String get authOtpSentToast => _resolve(
    zhCn: '验证码已发送，请在 App 内输入 6 位验证码',
    zhTw: '驗證碼已發送，請在 App 內輸入 6 位驗證碼',
    en: 'Verification code sent. Enter the 6-digit code in the app.',
    ja: '認証コードを送信しました。App内で6桁のコードを入力してください。',
    ko: '인증 코드가 전송되었습니다. 앱에서 6자리 코드를 입력하세요.',
  );
  String get authRegisterOtpSentToast => _resolve(
    zhCn: '注册验证码已发送，请在 App 内输入 6 位验证码',
    zhTw: '註冊驗證碼已發送，請在 App 內輸入 6 位驗證碼',
    en: 'Registration code sent. Enter the 6-digit code in the app.',
    ja: '登録コードを送信しました。App内で6桁のコードを入力してください。',
    ko: '가입 코드가 전송되었습니다. 앱에서 6자리 코드를 입력하세요.',
  );
  String get authPhoneOtpSentToast => _resolve(
    zhCn: '手机号验证码已发送，请在 App 内输入 6 位验证码',
    zhTw: '手機號驗證碼已發送，請在 App 內輸入 6 位驗證碼',
    en: 'Phone code sent. Enter the 6-digit code in the app.',
  );
  String get authPhoneRegisterOtpSentToast => _resolve(
    zhCn: '手机号注册验证码已发送，请在 App 内输入 6 位验证码',
    zhTw: '手機號註冊驗證碼已發送，請在 App 內輸入 6 位驗證碼',
    en: 'Phone registration code sent. Enter the 6-digit code in the app.',
  );
  String get authInitializeFailedMessage => _resolve(
    zhCn: '登录服务初始化失败，请检查 Supabase 配置后重试。',
    zhTw: '登入服務初始化失敗，請檢查 Supabase 設定後重試。',
    en: 'Failed to initialize auth. Check Supabase configuration and try again.',
    ja: '認証サービスの初期化に失敗しました。Supabaseの設定を確認してください。',
    ko: '인증 서비스 초기화에 실패했습니다. Supabase 설정을 확인하세요.',
  );
  String get authInvalidEmailMessage => _resolve(
    zhCn: '请输入有效的邮箱地址。',
    zhTw: '請輸入有效的電子郵件地址。',
    en: 'Enter a valid email address.',
    ja: '有効なメールアドレスを入力してください。',
    ko: '유효한 이메일 주소를 입력하세요.',
  );
  String get authInvalidPhoneMessage => _resolve(
    zhCn: '请输入 1 开头的 11 位大陆手机号。',
    zhTw: '請輸入 1 開頭的 11 位大陸手機號。',
    en: 'Enter an 11-digit mainland China phone number starting with 1.',
  );
  String get authOtpSendFailedMessage => _resolve(
    zhCn: '验证码发送失败，请稍后重试。',
    zhTw: '驗證碼發送失敗，請稍後重試。',
    en: 'Failed to send the verification code. Please try again later.',
    ja: '認証コードの送信に失敗しました。後でもう一度お試しください。',
    ko: '인증 코드 전송에 실패했습니다. 나중에 다시 시도하세요.',
  );
  String get authSignUpSendFailedMessage => _resolve(
    zhCn: '创建账号失败，请稍后重试。',
    zhTw: '建立帳號失敗，請稍後重試。',
    en: 'Failed to create the account. Please try again later.',
    ja: 'アカウントの作成に失敗しました。後でもう一度お試しください。',
    ko: '계정 생성에 실패했습니다. 나중에 다시 시도하세요.',
  );
  String get authPhoneOtpSendFailedMessage => _resolve(
    zhCn: '手机号验证码暂时无法发送。当前环境可能尚未配置短信服务，请稍后重试或改用邮箱。',
    zhTw: '手機號驗證碼暫時無法發送。當前環境可能尚未設定簡訊服務，請稍後重試或改用電子郵件。',
    en: 'Phone code could not be sent. SMS delivery may not be configured for this environment. Try again later or use email.',
  );
  String get authPhoneSignUpSendFailedMessage => _resolve(
    zhCn: '手机号验证码暂时无法发送。当前环境可能尚未配置短信服务，请稍后重试或改用邮箱。',
    zhTw: '手機號驗證碼暫時無法發送。當前環境可能尚未設定簡訊服務，請稍後重試或改用電子郵件。',
    en: 'Phone code could not be sent. SMS delivery may not be configured for this environment. Try again later or use email.',
  );
  String get authUserNotRegisteredMessage => _resolve(
    zhCn: '该邮箱尚未注册，请先创建账号。',
    zhTw: '該電子郵件尚未註冊，請先建立帳號。',
    en: 'This email is not registered yet. Please create an account first.',
    ja: 'このメールアドレスは登録されていません。先にアカウントを作成してください。',
    ko: '이 이메일은 아직 등록되지 않았습니다. 먼저 계정을 만드세요.',
  );
  String get authUserAlreadyRegisteredMessage => _resolve(
    zhCn: '该邮箱已经注册，请直接登录。',
    zhTw: '該電子郵件已經註冊，請直接登入。',
    en: 'This email is already registered. Please sign in instead.',
    ja: 'このメールアドレスは既に登録されています。ログインしてください。',
    ko: '이 이메일은 이미 등록되어 있습니다. 로그인하세요.',
  );
  String get authPhoneUserNotRegisteredMessage => _resolve(
    zhCn: '该手机号尚未注册，请先创建账号。',
    zhTw: '該手機號尚未註冊，請先建立帳號。',
    en: 'This phone number is not registered yet. Please create an account first.',
  );
  String get authPhoneUserAlreadyRegisteredMessage => _resolve(
    zhCn: '该手机号已经注册，请直接登录。',
    zhTw: '該手機號已經註冊，請直接登入。',
    en: 'This phone number is already registered. Please sign in instead.',
  );
  String get authMissingPendingEmailMessage => _resolve(
    zhCn: '请先输入邮箱并发送验证码。',
    zhTw: '請先輸入電子郵件並發送驗證碼。',
    en: 'Enter your email and request a code first.',
    ja: 'メールアドレスを入力してコードをリクエストしてください。',
    ko: '이메일을 입력하고 코드를 요청하세요.',
  );
  String get authMissingPendingPhoneMessage => _resolve(
    zhCn: '请先输入手机号并发送验证码。',
    zhTw: '請先輸入手機號並發送驗證碼。',
    en: 'Enter your phone number and request a code first.',
  );
  String get authInvalidTokenLengthMessage => _resolve(
    zhCn: '请输入 6 位验证码。',
    zhTw: '請輸入 6 位驗證碼。',
    en: 'Enter the 6-digit verification code.',
    ja: '6桁の認証コードを入力してください。',
    ko: '6자리 인증 코드를 입력하세요.',
  );
  String get authOtpVerifyFailedMessage => _resolve(
    zhCn: '验证码校验失败，请确认后重试。',
    zhTw: '驗證碼校驗失敗，請確認後重試。',
    en: 'Verification failed. Check the code and try again.',
    ja: '認証に失敗しました。コードを確認してもう一度お試しください。',
    ko: '인증에 실패했습니다. 코드를 확인하고 다시 시도하세요.',
  );
  String get authUnknownErrorMessage => _resolve(
    zhCn: '认证过程中发生异常，请重试。',
    zhTw: '認證過程中發生異常，請重試。',
    en: 'Something went wrong during authentication. Please try again.',
    ja: '認証中に問題が発生しました。もう一度お試しください。',
    ko: '인증 중 문제가 발생했습니다. 다시 시도하세요.',
  );

  String get authWelcomeBackTitle =>
      _resolve(zhCn: '欢迎回来', zhTw: '歡迎回來', en: 'Welcome Back');
  String get authWelcomeBackSubtitle => _resolve(
    zhCn: 'Welcome Back',
    zhTw: 'Welcome Back',
    en: 'Sign in to continue',
  );
  String get authCreateAccountHeading =>
      _resolve(zhCn: '创建账号', zhTw: '建立帳號', en: 'Create Account');
  String get authCreateAccountSubtitle => _resolve(
    zhCn: 'Create Account',
    zhTw: 'Create Account',
    en: 'Create your account',
  );
  String get authPasswordLoginTabLabel =>
      _resolve(zhCn: '密码登录', zhTw: '密碼登入', en: 'Password');
  String get authOtpLoginTabLabel =>
      _resolve(zhCn: '验证码登录', zhTw: '驗證碼登入', en: 'Code');
  String get authPasswordLabel =>
      _resolve(zhCn: '密码', zhTw: '密碼', en: 'Password');
  String get authEnterEmailHint =>
      _resolve(zhCn: '请输入邮箱', zhTw: '請輸入電子郵件', en: 'Enter email');
  String get authEnterPhoneHint =>
      _resolve(zhCn: '请输入手机号', zhTw: '請輸入手機號', en: 'Enter phone number');
  String get authPasswordHint =>
      _resolve(zhCn: '请输入密码', zhTw: '請輸入密碼', en: 'Enter password');
  String get authConfirmPasswordLabel =>
      _resolve(zhCn: '确认密码', zhTw: '確認密碼', en: 'Confirm password');
  String get authConfirmPasswordHint =>
      _resolve(zhCn: '请再次输入密码', zhTw: '請再次輸入密碼', en: 'Enter password again');
  String get authSendCodeLabel =>
      _resolve(zhCn: '发送验证码', zhTw: '發送驗證碼', en: 'Send code');
  String get authVerifyCodeLabel =>
      _resolve(zhCn: '验证验证码', zhTw: '驗證驗證碼', en: 'Verify code');
  String authCountdownLabel(int seconds) =>
      _resolve(zhCn: '${seconds}s', zhTw: '${seconds}s', en: '${seconds}s');
  String get authCodeVerifiedLabel =>
      _resolve(zhCn: '验证码验证通过', zhTw: '驗證碼驗證通過', en: 'Code verified');
  String get authRegisterCompletionHint => _resolve(
    zhCn: '验证码已验证，请设置密码并完成资料。',
    zhTw: '驗證碼已驗證，請設定密碼並完成資料。',
    en: 'Code verified. Set a password and finish your profile.',
  );
  String get authPasswordRequirementHint => _resolve(
    zhCn: '6-12 位，必须同时包含字母、数字、特殊符号',
    zhTw: '6-12 位，必須同時包含字母、數字、特殊符號',
    en: '6-12 characters with letters, numbers, and symbols.',
  );
  String get authInvalidPasswordMessage => _resolve(
    zhCn: '密码需为 6-12 位，且同时包含字母、数字、特殊符号。',
    zhTw: '密碼需為 6-12 位，且同時包含字母、數字、特殊符號。',
    en: 'Use 6-12 characters with letters, numbers, and symbols.',
  );
  String get authPasswordMismatchMessage => _resolve(
    zhCn: '两次输入的密码不一致。',
    zhTw: '兩次輸入的密碼不一致。',
    en: 'The two passwords do not match.',
  );
  String get authAgreementRequiredMessage => _resolve(
    zhCn: '请先勾选用户协议和隐私政策。',
    zhTw: '請先勾選使用者協議和隱私政策。',
    en: 'Agree to the terms and privacy policy first.',
  );
  String get authCodeVerificationRequiredMessage => _resolve(
    zhCn: '请先完成验证码验证。',
    zhTw: '請先完成驗證碼驗證。',
    en: 'Verify the code first.',
  );
  String get authPasswordSignInFailedMessage => _resolve(
    zhCn: '账号或密码错误，请重试。',
    zhTw: '帳號或密碼錯誤，請重試。',
    en: 'Incorrect account or password.',
  );
  String get authMissingVerifiedAccountMessage => _resolve(
    zhCn: '请先完成邮箱或手机号验证。',
    zhTw: '請先完成電子郵件或手機號驗證。',
    en: 'Verify your email or phone first.',
  );
  String get authRegisterButtonLabel =>
      _resolve(zhCn: '注册', zhTw: '註冊', en: 'Create account');
  String get authAgreementPrefix => _resolve(
    zhCn: '我已阅读并同意',
    zhTw: '我已閱讀並同意',
    en: 'I have read and agree to',
  );
  String get authUserAgreementLabel =>
      _resolve(zhCn: '《用户协议》', zhTw: '《使用者協議》', en: 'User Agreement');
  String get authPrivacyPolicyLabel =>
      _resolve(zhCn: '《隐私政策》', zhTw: '《隱私政策》', en: 'Privacy Policy');
  String get authLinkUnavailableMessage => _resolve(
    zhCn: '协议内容暂未提供。',
    zhTw: '協議內容暫未提供。',
    en: 'This link is not available yet.',
  );
  String get authRegisterSuccessMessage => _resolve(
    zhCn: '账号创建完成，欢迎来到烁悦纪。',
    zhTw: '帳號建立完成，歡迎來到爍悅紀。',
    en: 'Your account is ready. Welcome to Between Us.',
  );
  String get authPasswordUpdatedMessage =>
      _resolve(zhCn: '密码已更新', zhTw: '密碼已更新', en: 'Password updated');
  String get authPasswordSetupFailedMessage => _resolve(
    zhCn: '密码设置失败，请稍后重试。',
    zhTw: '密碼設定失敗，請稍後重試。',
    en: 'Failed to set the password. Please try again.',
  );
  String get authSwitchToEmailTooltip =>
      _resolve(zhCn: '切换到邮箱', zhTw: '切換到電子郵件', en: 'Switch to email');
  String get authSwitchToPhoneTooltip =>
      _resolve(zhCn: '切换到手机号', zhTw: '切換到手機號', en: 'Switch to phone');

  String get profileEntryTooltip => _resolve(
    zhCn: '我的资料',
    zhTw: '我的資料',
    en: 'My profile',
    ja: 'マイプロフィール',
    ko: '내 프로필',
  );
  String get profileEditLabel =>
      _resolve(zhCn: '编辑', zhTw: '編輯', en: 'Edit', ja: '編集', ko: '편집');
  String get profileCancelLabel =>
      _resolve(zhCn: '取消', zhTw: '取消', en: 'Cancel', ja: 'キャンセル', ko: '취소');
  String get profileSaveLabel =>
      _resolve(zhCn: '保存', zhTw: '儲存', en: 'Save', ja: '保存', ko: '저장');
  String get profileDisplayNameLabel => _resolve(
    zhCn: '昵称',
    zhTw: '暱稱',
    en: 'Display name',
    ja: '表示名',
    ko: '표시 이름',
  );
  String get profileDisplayNameHint => _resolve(
    zhCn: '输入你的昵称',
    zhTw: '輸入你的暱稱',
    en: 'Enter your display name',
    ja: '表示名を入力してください',
    ko: '표시 이름을 입력하세요',
  );
  String get profileDisplayNameEmptyError => _resolve(
    zhCn: '昵称不能为空',
    zhTw: '暱稱不能為空',
    en: 'Display name cannot be empty',
    ja: '表示名は空にできません',
    ko: '표시 이름은 비워둘 수 없습니다',
  );
  String get profileDisplayNameTooLongError => _resolve(
    zhCn: '昵称不能超过 40 个字符',
    zhTw: '暱稱不能超過 40 個字元',
    en: 'Display name cannot exceed 40 characters',
    ja: '表示名は40文字以内にしてください',
    ko: '표시 이름은 40자를 초과할 수 없습니다',
  );
  String get profileGenderLabel =>
      _resolve(zhCn: '性别', zhTw: '性別', en: 'Gender', ja: '性別', ko: '성별');
  String get profileGenderMaleLabel =>
      _resolve(zhCn: '男生', zhTw: '男生', en: 'Male', ja: '男性', ko: '남성');
  String get profileGenderFemaleLabel =>
      _resolve(zhCn: '女生', zhTw: '女生', en: 'Female', ja: '女性', ko: '여성');
  String get profileGenderRequiredError => _resolve(
    zhCn: '请选择性别',
    zhTw: '請選擇性別',
    en: 'Please select a gender',
    ja: '性別を選択してください',
    ko: '성별을 선택하세요',
  );
  String get profileBirthdayLabel =>
      _resolve(zhCn: '生日', zhTw: '生日', en: 'Birthday', ja: '誕生日', ko: '생일');
  String get profileBirthdayHint => _resolve(
    zhCn: '点击选择日期',
    zhTw: '點擊選擇日期',
    en: 'Tap to select date',
    ja: 'タップして日付を選択',
    ko: '날짜를 선택하려면 탭하세요',
  );
  String get profileBirthdayClearLabel =>
      _resolve(zhCn: '清空', zhTw: '清空', en: 'Clear', ja: 'クリア', ko: '지우기');
  String get profileEmailLabel =>
      _resolve(zhCn: '邮箱', zhTw: '電子郵件', en: 'Email', ja: 'メールアドレス', ko: '이메일');
  String get profileSharedInfoSectionTitle =>
      _resolve(zhCn: '展示给 TA 的资料', zhTw: '展示給 TA 的資料', en: 'Shared profile');
  String get profileSharedInfoSectionSubtitle => _resolve(
    zhCn: '昵称、性别和生日会用于你们的空间展示。',
    zhTw: '暱稱、性別和生日會用於你們的空間展示。',
    en: 'Name, gender, and birthday are used in your shared space.',
  );
  String get profileAccountSecuritySectionTitle =>
      _resolve(zhCn: '账号与安全', zhTw: '帳號與安全', en: 'Account & security');
  String get profileAccountSecuritySectionSubtitle => _resolve(
    zhCn: '登录邮箱、手机号和辅助邮箱只用于当前账号安全，不会默认展示给 TA。',
    zhTw: '登入電子郵件、手機號和輔助電子郵件只用於目前帳號安全，不會預設展示給 TA。',
    en: 'Login email, phone, and recovery email are for this account security only and are not shown by default.',
  );
  String get profileAccountSecurityBothBound => _resolve(
    zhCn: '已绑定邮箱和手机号',
    zhTw: '已綁定電子郵件和手機號',
    en: 'Email and phone bound',
  );
  String get profileAccountSecurityEmailOnly => _resolve(
    zhCn: '已绑定邮箱，可继续绑定手机号',
    zhTw: '已綁定電子郵件，可繼續綁定手機號',
    en: 'Email bound. Phone can be added.',
  );
  String get profileAccountSecurityPhoneOnly => _resolve(
    zhCn: '已绑定手机号，可继续绑定邮箱',
    zhTw: '已綁定手機號，可繼續綁定電子郵件',
    en: 'Phone bound. Email can be added.',
  );
  String get profileAccountSecurityUnbound => _resolve(
    zhCn: '可管理登录邮箱、手机号和账号操作',
    zhTw: '可管理登入電子郵件、手機號和帳號操作',
    en: 'Manage login email, phone, and account actions.',
  );
  String get profileSaveFailedMessage => _resolve(
    zhCn: '保存失败，请稍后重试',
    zhTw: '儲存失敗，請稍後重試',
    en: 'Failed to save. Please try again later.',
    ja: '保存に失敗しました。後でもう一度お試しください。',
    ko: '저장에 실패했습니다. 나중에 다시 시도하세요.',
  );
  String get profileSessionExpiredMessage => _resolve(
    zhCn: '登录已过期，请重新登录',
    zhTw: '登入已過期，請重新登入',
    en: 'Session expired. Please sign in again.',
    ja: 'セッションが期限切れです。再度ログインしてください。',
    ko: '세션이 만료되었습니다. 다시 로그인하세요.',
  );

  // ── Profile setup screen ──────────────────────────────────────────────

  String get profileSetupTitle => _resolve(
    zhCn: '完善你的资料',
    zhTw: '完善你的資料',
    en: 'Complete your profile',
    ja: 'プロフィールを完成させてください',
    ko: '프로필을 완성하세요',
  );
  String get profileSetupSubtitle => _resolve(
    zhCn: '登录已经完成。请先填写昵称和性别，生日可以稍后补充为空。保存后即可进入烁悦纪。',
    zhTw: '登入已經完成。請先填寫暱稱和性別，生日可以稍後補充為空。儲存後即可進入爍悅紀。',
    en: 'Sign-in is complete. Finish your name and gender first. Birthday is optional, and you can continue after saving.',
    ja: 'ログインが完了しました。まず名前と性別を入力してください。誕生日は任意です。保存後 Between Us を使用できます。',
    ko: '로그인이 완료되었습니다. 이름과 성별을 먼저 입력하세요. 생일은 선택 사항이며, 저장 후 Between Us를 사용할 수 있습니다.',
  );
  String get profileDisplayNameSetupHint => _resolve(
    zhCn: '输入你想展示的昵称',
    zhTw: '輸入你想展示的暱稱',
    en: 'Enter the name you want to show',
    ja: '表示したい名前を入力してください',
    ko: '표시할 이름을 입력하세요',
  );
  String get profileBirthdayOptionalLabel => _resolve(
    zhCn: '生日（可选）',
    zhTw: '生日（可選）',
    en: 'Birthday (optional)',
    ja: '誕生日（任意）',
    ko: '생일 (선택)',
  );
  String get profileClearBirthdayLabel => _resolve(
    zhCn: '清空生日',
    zhTw: '清空生日',
    en: 'Clear birthday',
    ja: '誕生日をクリア',
    ko: '생일 지우기',
  );
  String get profileSaveAndContinueLabel => _resolve(
    zhCn: '保存并进入',
    zhTw: '儲存並進入',
    en: 'Save and continue',
    ja: '保存して続ける',
    ko: '저장 후 계속',
  );
  String get profileChooseBirthdayLabel => _resolve(
    zhCn: '选择生日',
    zhTw: '選擇生日',
    en: 'Choose your birthday',
    ja: '誕生日を選択',
    ko: '생일 선택',
  );
  String get profilePreparingLabel => _resolve(
    zhCn: '正在准备你的资料...',
    zhTw: '正在準備你的資料...',
    en: 'Preparing your profile...',
    ja: 'プロフィールを準備中...',
    ko: '프로필 준비 중...',
  );

  // ── Profile setup error messages ──────────────────────────────────────

  String get profileSetupInitFailedError => _resolve(
    zhCn: '资料服务初始化失败，请稍后重试。',
    zhTw: '資料服務初始化失敗，請稍後重試。',
    en: 'Profile service failed to initialize. Please try again.',
    ja: 'プロフィールサービスの初期化に失敗しました。もう一度お試しください。',
    ko: '프로필 서비스 초기화에 실패했습니다. 다시 시도하세요.',
  );
  String get profileSetupMissingUserError => _resolve(
    zhCn: '当前登录状态无效，请重新登录。',
    zhTw: '當前登入狀態無效，請重新登入。',
    en: 'Your session is invalid. Please sign in again.',
    ja: 'セッションが無効です。再度ログインしてください。',
    ko: '세션이 유효하지 않습니다. 다시 로그인하세요.',
  );
  String get profileSetupInvalidNameError => _resolve(
    zhCn: '昵称不能为空、不能使用默认占位名，且不能超过 40 个字符。',
    zhTw: '暱稱不能為空、不能使用預設佔位名，且不能超過 40 個字元。',
    en: 'Display name must be 1 to 40 characters, and cannot be the default placeholder.',
    ja: '表示名は1〜40文字で、デフォルトのプレースホルダーは使用できません。',
    ko: '표시 이름은 1~40자여야 하며, 기본 플레이스홀더를 사용할 수 없습니다.',
  );
  String get profileSetupSaveFailedError => _resolve(
    zhCn: '资料保存失败，请稍后重试。',
    zhTw: '資料儲存失敗，請稍後重試。',
    en: 'Failed to save your profile. Please try again.',
    ja: 'プロフィールの保存に失敗しました。もう一度お試しください。',
    ko: '프로필 저장에 실패했습니다. 다시 시도하세요.',
  );
  String get profileSetupSessionExpiredError => _resolve(
    zhCn: '登录状态已过期，请重新登录。',
    zhTw: '登入狀態已過期，請重新登入。',
    en: 'Your session has expired. Please sign in again.',
    ja: 'セッションが期限切れです。再度ログインしてください。',
    ko: '세션이 만료되었습니다. 다시 로그인하세요.',
  );
  String get profileSetupUnknownError => _resolve(
    zhCn: '资料保存时发生异常，请重试。',
    zhTw: '資料儲存時發生異常，請重試。',
    en: 'Something went wrong while saving your profile. Please try again.',
    ja: 'プロフィールの保存中に問題が発生しました。もう一度お試しください。',
    ko: '프로필 저장 중 문제가 발생했습니다. 다시 시도하세요.',
  );

  // ── Invite page ───────────────────────────────────────────────────────

  String get invitePartnerTitle => _resolve(
    zhCn: 'TA 的资料',
    zhTw: 'TA 的資料',
    en: 'Partner profile',
    ja: 'パートナーのプロフィール',
    ko: '파트너 프로필',
  );
  String get inviteAboutPartnerTitle => _resolve(
    zhCn: '关于 TA',
    zhTw: '關於 TA',
    en: 'About partner',
    ja: 'パートナーについて',
    ko: '파트너 소개',
  );
  String get invitePartnerJoinedLabel => _resolve(
    zhCn: '已加入空间',
    zhTw: '已加入空間',
    en: 'Has joined the space',
    ja: 'スペースに参加済み',
    ko: '공간에 참여함',
  );
  String get invitePartnerMoreInfoLabel => _resolve(
    zhCn: '关于 TA 的更多资料，会出现在这里。',
    zhTw: '關於 TA 的更多資料，會出現在這裡。',
    en: 'More about your partner will appear here.',
    ja: 'パートナーの詳細情報がここに表示されます。',
    ko: '파트너의 추가 정보가 여기에 표시됩니다.',
  );
  String get inviteInvitePartnerTitle => _resolve(
    zhCn: '邀请 TA',
    zhTw: '邀請 TA',
    en: 'Invite your partner',
    ja: 'パートナーを招待',
    ko: '파트너 초대',
  );
  String get inviteLeaveSpotSubtitle => _resolve(
    zhCn: '先给 TA 留一个位置',
    zhTw: '先給 TA 留一個位置',
    en: 'Leave a spot for your partner',
    ja: 'パートナーの席を確保しましょう',
    ko: '파트너를 위한 자리를 마련하세요',
  );
  String get inviteSpotDescription => _resolve(
    zhCn: '等 TA 加入后，这里会慢慢变成只属于你们两个人的空间。',
    zhTw: '等 TA 加入後，這裡會慢慢變成只屬於你們兩個人的空間。',
    en: 'Once your partner joins, this space will start to feel like it belongs to the two of you.',
    ja: 'パートナーが参加すると、このスペースはふたりだけのものになります。',
    ko: '파트너가 참여하면 이 공간은 두 사람만의 공간이 됩니다.',
  );
  String get inviteActionsTitle => _resolve(
    zhCn: '邀请操作',
    zhTw: '邀請操作',
    en: 'Invite actions',
    ja: '招待アクション',
    ko: '초대 작업',
  );
  String get inviteActionsSubtitle => _resolve(
    zhCn: '生成或输入邀请码',
    zhTw: '生成或輸入邀請碼',
    en: 'Generate or enter an invite code',
    ja: '招待コードを生成または入力',
    ko: '초대 코드 생성 또는 입력',
  );
  String get inviteGenerateCodeButton => _resolve(
    zhCn: '生成邀请码',
    zhTw: '生成邀請碼',
    en: 'Generate invite code',
    ja: '招待コードを生成',
    ko: '초대 코드 생성',
  );
  String get inviteEnterCodeJoinButton => _resolve(
    zhCn: '输入邀请码加入',
    zhTw: '輸入邀請碼加入',
    en: 'Enter invite code to join',
    ja: '招待コードを入力して参加',
    ko: '초대 코드를 입력하여 참여',
  );
  String get inviteCurrentCodeLabel => _resolve(
    zhCn: '当前邀请码',
    zhTw: '當前邀請碼',
    en: 'Current invite code',
    ja: '現在の招待コード',
    ko: '현재 초대 코드',
  );
  String get inviteCopyCodeTooltip => _resolve(
    zhCn: '复制邀请码',
    zhTw: '複製邀請碼',
    en: 'Copy invite code',
    ja: '招待コードをコピー',
    ko: '초대 코드 복사',
  );
  String get inviteGenerateFailedMessage => _resolve(
    zhCn: '邀请码生成失败，请稍后重试',
    zhTw: '邀請碼生成失敗，請稍後重試',
    en: 'Failed to generate invite code. Please try again later.',
    ja: '招待コードの生成に失敗しました。後でもう一度お試しください。',
    ko: '초대 코드 생성에 실패했습니다. 나중에 다시 시도하세요.',
  );
  String get inviteEnterCodeDialogTitle => _resolve(
    zhCn: '输入邀请码',
    zhTw: '輸入邀請碼',
    en: 'Enter invite code',
    ja: '招待コードを入力',
    ko: '초대 코드 입력',
  );
  String get inviteEnterCodeDialogHint => _resolve(
    zhCn: '请输入对方分享的邀请码',
    zhTw: '請輸入對方分享的邀請碼',
    en: 'Enter the invite code shared by your partner',
    ja: 'パートナーが共有した招待コードを入力してください',
    ko: '파트너가 공유한 초대 코드를 입력하세요',
  );
  String get inviteJoinButton =>
      _resolve(zhCn: '加入', zhTw: '加入', en: 'Join', ja: '参加', ko: '참여');
  String get inviteJoinSuccessMessage => _resolve(
    zhCn: '已成功加入空间',
    zhTw: '已成功加入空間',
    en: 'Successfully joined the space',
    ja: 'スペースへの参加が完了しました',
    ko: '공간에 성공적으로 참여했습니다',
  );
  String get inviteCodeInvalidError => _resolve(
    zhCn: '邀请码无效或已过期',
    zhTw: '邀請碼無效或已過期',
    en: 'Invalid or expired invite code',
    ja: '招待コードが無効または期限切れです',
    ko: '초대 코드가 유효하지 않거나 만료되었습니다',
  );
  String get invitePartnerToStartUsing => _resolve(
    zhCn: '邀请对方加入后，即可开始使用',
    zhTw: '邀請對方加入後，即可開始使用',
    en: 'Invite your partner to start using',
    ja: 'パートナーを招待して使い始めましょう',
    ko: '파트너를 초대하여 사용을 시작하세요',
  );
  String inviteExpiryText(int month, int day, int hour, int minute) => _resolve(
    zhCn:
        '有效期至 $month 月 $day 日 ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
    zhTw:
        '有效期至 $month 月 $day 日 ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
    en: 'Expires $month/$day ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
    ja: '有効期限: $month月$day日 ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
    ko: '만료: $month월 $day일 ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
  );

  // ── Partner / self display names ──────────────────────────────────────

  String get partnerFallbackName =>
      _resolve(zhCn: 'TA', zhTw: 'TA', en: 'Partner', ja: 'パートナー', ko: '파트너');
  String get selfFallbackName =>
      _resolve(zhCn: '我', zhTw: '我', en: 'Me', ja: '自分', ko: '나');

  // ── 烁悦纪 brand ──────────────────────────────────────────────────────

  String get brandName => _resolve(
    zhCn: '烁悦纪',
    zhTw: '爍悅紀',
    en: 'SHUO & YUE',
    ja: 'ショウエツキ',
    ko: '슈오웨지',
  );
  String get brandWordmark => 'SHUO & YUE';
  String get coverTitle => _resolve(zhCn: '我们的封面', en: 'Our cover');
  String get coverSelect => _resolve(zhCn: '从相册选择', en: 'Choose from photos');
  String get coverSelectHint => _resolve(
    zhCn: '裁剪后会同步给你们两个人',
    en: 'The cropped photo is shared with you both',
  );
  String get coverLocalNotice =>
      _resolve(zhCn: '本机预览 · 尚未同步', en: 'Local preview · not shared');
  String get coverSharedNotice =>
      _resolve(zhCn: '仅你们两个人可见', en: 'Visible only to the two of you');
  String get coverPreview => _resolve(zhCn: '查看封面', en: 'View cover');
  String get coverRemove => _resolve(zhCn: '移除封面', en: 'Remove cover');
  String get coverRemoveConfirm => _resolve(
    zhCn: '移除我们的封面？另一半那边也会一起移除，原始照片不会被删除。',
    en: 'Remove our cover? It disappears for your partner too. Your original photo is kept.',
  );
  String get coverEmptyTitle =>
      _resolve(zhCn: '为我们的故事选一张封面', en: 'Choose a cover for our story');
  String get coverEmptyHint => _resolve(
    zhCn: '从相册挑选 · 与另一半共享',
    en: 'Pick from photos and share it with your partner',
  );
  String get coverChange => _resolve(zhCn: '更换封面', en: 'Change cover');
  String get coverCropTitle => _resolve(zhCn: '调整封面', en: 'Frame your cover');
  String get coverCropHint => _resolve(
    zhCn: '拖动照片，留下想珍藏的画面',
    en: 'Drag to frame the moment you want to keep',
  );
  String get coverZoomLabel => _resolve(zhCn: '放大', en: 'Zoom');
  String get coverPrivacyHint => _resolve(
    zhCn: '封面保存在你们的私有空间，仅你和另一半可见。',
    en: 'Stored in your private space. Only you and your partner can see it.',
  );
  String get coverUsePreview => _resolve(zhCn: '使用这张照片', en: 'Use this photo');
  String get coverFailed => _resolve(
    zhCn: '无法处理这张照片，请换一张试试',
    en: 'Could not process this photo. Please try another.',
  );
  String get coverRetry => _resolve(zhCn: '重试同步', en: 'Retry sync');
  String get coverStatusUploading => _resolve(zhCn: '正在上传…', en: 'Uploading…');
  String get coverStatusSyncing => _resolve(zhCn: '正在同步…', en: 'Syncing…');
  String get coverStatusSynced => _resolve(zhCn: '已同步', en: 'Synced');
  String get coverStatusFailed =>
      _resolve(zhCn: '同步失败 · 点按重试', en: 'Sync failed · tap to retry');
  String get coverStatusOfflineCache =>
      _resolve(zhCn: '暂时离线 · 显示上次封面', en: 'Offline · showing the last cover');
  String get coverErrorTooLarge =>
      _resolve(zhCn: '照片太大，请换一张', en: 'That photo is too large.');
  String get coverErrorUnsupported => _resolve(
    zhCn: '只支持 JPG、PNG 或 WebP 照片',
    en: 'Only JPG, PNG or WebP photos are supported.',
  );
  String get coverErrorPermission => _resolve(
    zhCn: '没有权限同步封面，请检查是否仍在情侣空间',
    en: 'No permission to sync the cover. Check that you are still in the space.',
  );
  String get coverErrorOffline =>
      _resolve(zhCn: '网络不可用，封面稍后自动重试', en: 'No network. We will retry later.');
  String get coverErrorServer =>
      _resolve(zhCn: '同步失败，请稍后重试', en: 'Sync failed. Please try again.');
  String get coverErrorMissingSpace =>
      _resolve(zhCn: '尚未连接到情侣空间', en: 'Not connected to a couple space yet.');
  String get coverErrorConflict => _resolve(
    zhCn: '另一半也在修改封面，已为你刷新，请再试一次',
    en: 'Your partner edited the cover too. We refreshed it — please try again.',
  );
  String get coverErrorAlbumFull => _resolve(
    zhCn: '封面最多 12 张，先移除一张再添加',
    en: 'The cover holds up to 12 photos. Remove one before adding more.',
  );

  String get coverAlbumManage => _resolve(
    zhCn: '管理封面',
    zhTw: '管理封面',
    en: 'Manage covers',
    ja: 'カバーを管理',
    ko: '커버 관리',
  );
  String get coverAlbumAdd => _resolve(
    zhCn: '添加照片',
    zhTw: '新增照片',
    en: 'Add photos',
    ja: '写真を追加',
    ko: '사진 추가',
  );
  String get coverAlbumEmptyHint => _resolve(
    zhCn: '挑几张你们喜欢的照片，做成会轮播的封面',
    zhTw: '挑幾張你們喜歡的照片，做成會輪播的封面',
    en: 'Pick a few favorite photos to make a rotating cover',
    ja: 'お気に入りの写真を選んで、めくれるカバーにしましょう',
    ko: '좋아하는 사진을 골라 넘겨 보는 커버를 만들어 보세요',
  );
  String coverAlbumCountLabel(int count) => _resolve(
    zhCn: '共 $count 张',
    zhTw: '共 $count 張',
    en: '$count photos',
    ja: '全 $count 枚',
    ko: '총 $count장',
  );
  String get coverAlbumReorderHint => _resolve(
    zhCn: '按住手柄拖动可以调整顺序',
    zhTw: '按住把手拖動可以調整順序',
    en: 'Drag the handle to change the order',
    ja: 'ハンドルを押しながら動かして順番を変えられます',
    ko: '손잡이를 잡고 끌어서 순서를 바꿀 수 있어요',
  );
  String get coverAlbumDeleteTitle => _resolve(
    zhCn: '移除这张照片',
    zhTw: '移除這張照片',
    en: 'Remove this photo',
    ja: 'この写真を外す',
    ko: '이 사진 삭제',
  );
  String get coverAlbumDeleteConfirm => _resolve(
    zhCn: '另一半那边也会一起移除，原始照片不会被删除。',
    zhTw: '另一半那邊也會一起移除，原始照片不會被刪除。',
    en: 'It disappears for your partner too. Your original photo is kept.',
    ja: '相手の画面からも消えます。元の写真は残ります。',
    ko: '상대에게서도 함께 사라집니다. 원본 사진은 유지돼요.',
  );
  String get coverAlbumDeleteAction =>
      _resolve(zhCn: '移除', zhTw: '移除', en: 'Remove', ja: '外す', ko: '삭제');
  String get coverAlbumPendingLabel => _resolve(
    zhCn: '等待同步',
    zhTw: '等待同步',
    en: 'Waiting to sync',
    ja: '同期待ち',
    ko: '동기화 대기',
  );
  String get coverAlbumRetryAll => _resolve(
    zhCn: '重试待同步照片',
    zhTw: '重試待同步照片',
    en: 'Retry pending photos',
    ja: '同期待ちを再試行',
    ko: '대기 중인 사진 다시 시도',
  );
  String get coverAlbumUploadingLabel => _resolve(
    zhCn: '正在同步…',
    zhTw: '正在同步…',
    en: 'Syncing…',
    ja: '同期中…',
    ko: '동기화 중…',
  );

  String coverStatusLabel(HomeCoverStatus status, {bool showsCached = false}) {
    return switch (status) {
      HomeCoverStatus.empty => '',
      HomeCoverStatus.localPreview => coverLocalNotice,
      HomeCoverStatus.uploading => coverStatusUploading,
      HomeCoverStatus.syncing => coverStatusSyncing,
      HomeCoverStatus.synced => coverStatusSynced,
      HomeCoverStatus.failed =>
        showsCached ? coverStatusOfflineCache : coverStatusFailed,
    };
  }

  String coverErrorLabel(HomeCoverErrorKind kind) {
    return switch (kind) {
      HomeCoverErrorKind.tooLarge => coverErrorTooLarge,
      HomeCoverErrorKind.unsupportedType => coverErrorUnsupported,
      HomeCoverErrorKind.permissionDenied => coverErrorPermission,
      HomeCoverErrorKind.offline => coverErrorOffline,
      HomeCoverErrorKind.server => coverErrorServer,
      HomeCoverErrorKind.missingSpace => coverErrorMissingSpace,
      HomeCoverErrorKind.conflict => coverErrorConflict,
      HomeCoverErrorKind.albumFull => coverErrorAlbumFull,
    };
  }

  String get relationshipStartEmpty =>
      _resolve(zhCn: '设置我们的纪念起点', en: 'Set the start of our story');
  String get nextDateEmpty =>
      _resolve(zhCn: '留一个值得期待的日子', en: 'A day to look forward to');
  String get calendarPageSubtitle => _resolve(
    zhCn: '把值得期待的日子，都留给彼此。',
    en: 'Keep the days we look forward to together.',
  );
  String get brandSlogan => _resolve(
    zhCn: '把平凡的日子，写成我们的诗',
    zhTw: '把平凡的日子，寫成我們的詩',
    en: 'Ordinary days, written as our poem',
    ja: 'ありふれた日々を、ふたりの詩に',
    ko: '평범한 날들을 우리의 시로',
  );
  String get homeGreeting => _resolve(
    zhCn: '晚上好',
    zhTw: '晚上好',
    en: 'Good evening',
    ja: 'こんばんは',
    ko: '좋은 저녁이에요',
  );
  String get homeGreetingLine => _resolve(
    zhCn: '忙碌的一天也要记得，我们在一起 ♡',
    zhTw: '忙碌的一天也要記得，我們在一起 ♡',
    en: 'Even on busy days, remember we are together ♡',
    ja: '忙しい日も、ふたりでいることを忘れないで ♡',
    ko: '바쁜 하루에도 우리가 함께라는 걸 기억해 ♡',
  );
  String get homePageTitle => _resolve(
    zhCn: '我们的日常',
    zhTw: '我們的日常',
    en: 'Our Days',
    ja: 'ふたりの日常',
    ko: '우리의 하루',
  );
  String get homePageSubtitle => _resolve(
    zhCn: '今天也把彼此，写进日子里',
    zhTw: '今天也把彼此，寫進日子裡',
    en: 'Writing each other into today',
    ja: '今日もふたりを、日々の中へ',
    ko: '오늘도 서로를 하루에 담아',
  );
  String get calendarPageTitle => _resolve(
    zhCn: '岁月有约',
    zhTw: '歲月有約',
    en: 'Dates with Time',
    ja: '歳月の約束',
    ko: '시간과의 약속',
  );
  String get plansNotesPageTitle => _resolve(
    zhCn: '记录琐碎，也收藏心动',
    zhTw: '記錄瑣碎，也收藏心動',
    en: 'Small things, saved with love',
    ja: 'ささやかな日々と、ときめきを',
    ko: '사소한 것도, 설렘도 담아',
  );
  String get usPageTitle => _resolve(
    zhCn: '只属于我们',
    zhTw: '只屬於我們',
    en: 'Only Ours',
    ja: 'ふたりだけの',
    ko: '오직 우리만의',
  );
  String get usUniverseTitle => _resolve(
    zhCn: '两个人的小宇宙',
    zhTw: '兩個人的小宇宙',
    en: 'Our little universe',
    ja: 'ふたりの小宇宙',
    ko: '우리의 작은 우주',
  );
  String get usPageSubtitle => _resolve(
    zhCn: '两个人的小世界，珍藏现在的点滴。',
    zhTw: '兩個人的小世界，珍藏現在的點滴。',
    en: 'A little world for two, keeping today.',
    ja: 'ふたりだけの小さな世界。',
    ko: '둘만의 작은 세계, 오늘을 간직해요.',
  );
  String get viewAllLabel => _resolve(
    zhCn: '查看全部',
    zhTw: '查看全部',
    en: 'View all',
    ja: 'すべて見る',
    ko: '전체 보기',
  );
  String get homeRecentTitle => _resolve(
    zhCn: '最近的回忆',
    zhTw: '最近的回憶',
    en: 'Recent memories',
    ja: '最近の思い出',
    ko: '최근의 추억',
  );
  String get homeRecentEmpty => _resolve(
    zhCn: '还没有新的记录，去写下第一句吧',
    zhTw: '還沒有新的記錄，去寫下第一句吧',
    en: 'Nothing yet — write the first line',
    ja: 'まだ何もない。最初の一行を書いてみよう',
    ko: '아직 기록이 없어요. 첫 문장을 남겨 보세요',
  );

  // ── UI 2.2.1 touch-target semantic labels ────────────────────────
  String get homeNextDateLabel => _resolve(
    zhCn: '查看下一个庆典',
    zhTw: '查看下一個慶典',
    en: 'View next occasion',
    ja: '次の祝祭を見ていきます',
    ko: '다음 할 일을 확인합니다',
  );
  String get homePartnerActivityLabel => _resolve(
    zhCn: '查看伴侣动态',
    zhTw: '查看伴侶動態',
    en: 'View partner activity',
    ja: 'パートナーの近況を見ていきます',
    ko: '반려자의 동태를 확인합니다',
  );
  String get homeRecentEntryLabel => _resolve(
    zhCn: '查看最近记录',
    zhTw: '查看最近記錄',
    en: 'View recent entry',
    ja: '最近の記録を見ていきます',
    ko: '최근 기록을 확인합니다',
  );

  // ── v0.1.7 light interactions ──────────────────────────────────────
  String get todayTogetherTitle => _resolve(
    zhCn: '今日彼此',
    zhTw: '今日彼此',
    en: 'Today, together',
    ja: '今日のふたり',
    ko: '오늘의 우리',
  );
  String get missYouAction => _resolve(
    zhCn: '想你了',
    zhTw: '想你了',
    en: 'Thinking of you',
    ja: '会いたい',
    ko: '보고 싶어',
  );
  String get missSentLabel =>
      _resolve(zhCn: '已送到', zhTw: '已送到', en: 'Sent', ja: '届きました', ko: '전달됨');
  String get missQueuedLabel => _resolve(
    zhCn: '已记下，联网后送到',
    zhTw: '已記下，連網後送到',
    en: 'Saved — will send when online',
    ja: 'オフライン保存。接続後に送ります',
    ko: '오프라인 저장. 연결되면 보낼게요',
  );
  String get missRateLimitedLabel => _resolve(
    zhCn: '刚刚已经想过了，一分钟后再试',
    zhTw: '剛剛已經想過了，一分鐘後再試',
    en: 'Already sent one — try again in a minute',
    ja: 'さっき送りました。1分後にもう一度',
    ko: '방금 보냈어요. 1분 후 다시',
  );
  String missUnreadLabel(int count) {
    final n = count.toString();
    return _resolve(
      zhCn: 'TA 也想你了 ×$n',
      zhTw: 'TA 也想你了 ×$n',
      en: 'Your partner is thinking of you ×$n',
      ja: '相手も会いたいと思っています ×$n',
      ko: '상대도 보고 싶어 해요 ×$n',
    );
  }

  String get moodSectionTitle => _resolve(
    zhCn: '今日心情',
    zhTw: '今日心情',
    en: "Today's mood",
    ja: '今日の気分',
    ko: '오늘의 기분',
  );
  String get moodEmptyHint => _resolve(
    zhCn: '今天想被怎样记住？',
    zhTw: '今天想被怎樣記住？',
    en: 'How should today remember you?',
    ja: '今日はどんな気分？',
    ko: '오늘 기분은 어때요?',
  );
  String get moodPrivateLabel => _resolve(
    zhCn: '只给自己看',
    zhTw: '只給自己看',
    en: 'Just for me',
    ja: '自分のみ',
    ko: '나만 보기',
  );
  String get moodSharedLabel => _resolve(
    zhCn: '和 TA 分享',
    zhTw: '和 TA 分享',
    en: 'Shared with partner',
    ja: '相手と共有',
    ko: '상대와 공유',
  );
  String get moodSavedLabel => _resolve(
    zhCn: '心情已记下',
    zhTw: '心情已記下',
    en: 'Mood saved',
    ja: '気分を記録しました',
    ko: '기분을 저장했어요',
  );
  String get moodWithdrawAction =>
      _resolve(zhCn: '撤回', zhTw: '撤回', en: 'Withdraw', ja: '取り消す', ko: '취소');
  String get moodWithdrawnLabel => _resolve(
    zhCn: '心情已撤回',
    zhTw: '心情已撤回',
    en: 'Mood withdrawn',
    ja: '気分を取り消しました',
    ko: '기분을 취소했어요',
  );
  String get partnerMoodPrefix => _resolve(
    zhCn: 'TA 今天',
    zhTw: 'TA 今天',
    en: 'Partner today',
    ja: '相手の今日',
    ko: '상대 오늘',
  );
  String get partnerMoodEmpty => _resolve(
    zhCn: '还没记录',
    zhTw: '還沒記錄',
    en: 'Nothing shared yet',
    ja: 'まだ記録なし',
    ko: '아직 없어요',
  );
  String moodLabel(String moodKey) {
    return switch (moodKey) {
      'happy' => _resolve(
        zhCn: '开心',
        zhTw: '開心',
        en: 'Happy',
        ja: 'うれしい',
        ko: '기뻐요',
      ),
      'calm' => _resolve(
        zhCn: '平静',
        zhTw: '平靜',
        en: 'Calm',
        ja: 'おだやか',
        ko: '평온',
      ),
      'tired' => _resolve(
        zhCn: '有点累',
        zhTw: '有點累',
        en: 'Tired',
        ja: 'つかれた',
        ko: '피곤',
      ),
      'sad' => _resolve(
        zhCn: '难过',
        zhTw: '難過',
        en: 'Sad',
        ja: 'かなしい',
        ko: '슬퍼요',
      ),
      'missing' => _resolve(
        zhCn: '想你',
        zhTw: '想你',
        en: 'Missing you',
        ja: '会いたい',
        ko: '보고 싶어',
      ),
      'excited' => _resolve(
        zhCn: '雀跃',
        zhTw: '雀躍',
        en: 'Excited',
        ja: 'わくわく',
        ko: '설레요',
      ),
      'grateful' => _resolve(
        zhCn: '感恩',
        zhTw: '感恩',
        en: 'Grateful',
        ja: 'ありがとう',
        ko: '고마워요',
      ),
      _ => _resolve(zhCn: '安静', zhTw: '安靜', en: 'Quiet', ja: 'しずか', ko: '조용'),
    };
  }

  String get dailyQuestionTitle => _resolve(
    zhCn: '每日恋爱问答',
    zhTw: '每日戀愛問答',
    en: 'Daily question',
    ja: '毎日の質問',
    ko: '오늘의 질문',
  );
  // The masthead icons open the same screens as two tiles below, so they need
  // their own names: two controls with one name confuse screen-reader users.
  String get settingsOpenLabel =>
      _resolve(zhCn: '打开设置', zhTw: '開啟設定', en: 'Open settings', ja: '設定を開く', ko: '설정 열기');
  String get profileOpenLabel => _resolve(
    zhCn: '打开我的资料',
    zhTw: '開啟我的資料',
    en: 'Open my profile',
    ja: 'プロフィールを開く',
    ko: '내 프로필 열기',
  );
  String get answerAction =>
      _resolve(zhCn: '写答案', zhTw: '寫答案', en: 'Answer', ja: '答えを書く', ko: '답하기');
  String get myAnswerPrefix => _resolve(
    zhCn: '我的答案',
    zhTw: '我的答案',
    en: 'My answer',
    ja: 'わたしの答え',
    ko: '내 답',
  );
  String get partnerAnswerPrefix => _resolve(
    zhCn: 'TA 的答案',
    zhTw: 'TA 的答案',
    en: "Partner's answer",
    ja: '相手の答え',
    ko: '상대의 답',
  );
  String get waitingPartnerAnswer => _resolve(
    zhCn: '等 TA 写完，答案就一起打开',
    zhTw: '等 TA 寫完，答案就一起打開',
    en: 'Unlocks when your partner answers',
    ja: '相手が答えると開きます',
    ko: '상대가 답하면 열려요',
  );
  String get answerSubmittedWaiting => _resolve(
    zhCn: '已提交，等 TA 的回答',
    zhTw: '已提交，等 TA 的回答',
    en: 'Submitted — waiting for your partner',
    ja: '送信しました。相手を待っています',
    ko: '제출했어요. 상대를 기다려요',
  );
  String get answerUnlockedLabel => _resolve(
    zhCn: '答案已互相打开',
    zhTw: '答案已互相打開',
    en: 'Answers unlocked',
    ja: '答えが開きました',
    ko: '답이 열렸어요',
  );
  String get answerAlreadyUnlocked => _resolve(
    zhCn: '答案已经打开，不能再改',
    zhTw: '答案已經打開，不能再改',
    en: 'Answers are unlocked and locked in',
    ja: '答えは開いたので変更できません',
    ko: '답이 열려 수정할 수 없어요',
  );
  String get lateAnswerAction => _resolve(
    zhCn: '补写答案',
    zhTw: '補寫答案',
    en: 'Add yours',
    ja: 'あとから答える',
    ko: '나중에 답하기',
  );
  String get lateAnswerPartnerHint => _resolve(
    zhCn: 'TA 已经写了，补上你的答案，就能看到彼此的答案',
    zhTw: 'TA 已經寫了，補上你的答案，就能看到彼此的答案',
    en: 'Your partner already answered — add yours to unlock both',
    ja: '相手はもう書いています。あなたも書くと、ふたりの答えが開きます',
    ko: '상대가 이미 답했어요. 내 답을 보태면 서로의 답이 열려요',
  );
  String get lateAnswerHint => _resolve(
    zhCn: '写下你的答案，等 TA 写完后一起打开',
    zhTw: '寫下你的答案，等 TA 寫完後一起打開',
    en: 'Write your answer; it opens once your partner answers',
    ja: 'あなたの答えを書くと、相手が書いたあとに開きます',
    ko: '내 답을 쓰면 상대가 답한 뒤 함께 열려요',
  );
  String get lateAnswerNeeded => _resolve(
    zhCn: 'TA 已作答，点开补上你的答案',
    zhTw: 'TA 已作答，點開補上你的答案',
    en: 'Your partner answered — open to add yours',
    ja: '相手が答えました。開いてあなたも書きましょう',
    ko: '상대가 답했어요. 열어서 내 답을 남겨요',
  );
  String get lateAnswerClosed => _resolve(
    zhCn: '这一天的补写时间已经结束，答案不会再打开了',
    zhTw: '這一天的補寫時間已經結束，答案不會再打開了',
    en: 'Late answers for this day are closed',
    ja: 'この日のあとからの回答は終了しました',
    ko: '이 날의 나중 답하기는 끝났어요',
  );
  String get lateAnswerPlaceholder => _resolve(
    zhCn: '写下你想对 TA 说的话…',
    zhTw: '寫下你想對 TA 說的話…',
    en: 'Write what you want to tell your partner…',
    ja: '相手に伝えたいことを書いてください…',
    ko: '상대에게 하고 싶은 말을 적어 주세요…',
  );
  String get noDailyQuestion => _resolve(
    zhCn: '这一天还没有恋爱问答',
    zhTw: '這一天還沒有戀愛問答',
    en: 'No daily question on this day',
    ja: 'この日はまだ毎日の質問がありません',
    ko: '이 날은 아직 오늘의 질문이 없어요',
  );
  String get spaceNotReady => _resolve(
    zhCn: '恋爱空间状态异常，暂时无法解锁',
    zhTw: '戀愛空間狀態異常，暫時無法解鎖',
    en: 'Your shared space is not ready, so answers stay locked',
    ja: 'ふたりのスペースの状態が整っていないため、答えは開きません',
    ko: '공유 공간 상태가 정상이 아니어서 답이 열리지 않아요',
  );
  String get editMyAnswer => _resolve(
    zhCn: '编辑我的答案',
    zhTw: '編輯我的答案',
    en: 'Edit my answer',
    ja: '自分の答えを編集',
    ko: '내 답 수정',
  );
  String get saveAnswerEdit => _resolve(
    zhCn: '保存修改',
    zhTw: '儲存修改',
    en: 'Save changes',
    ja: '変更を保存',
    ko: '수정 저장',
  );
  String get cancelAnswerEdit =>
      _resolve(zhCn: '取消', zhTw: '取消', en: 'Cancel', ja: 'キャンセル', ko: '취소');
  String get answerEditSaved => _resolve(
    zhCn: '答案已更新',
    zhTw: '答案已更新',
    en: 'Your answer was updated',
    ja: '答えを更新しました',
    ko: '답을 수정했어요',
  );
  String get pendingLateAnswers => _resolve(
    zhCn: '待补答',
    zhTw: '待補答',
    en: 'To answer',
    ja: 'あとで答える',
    ko: '답할 질문',
  );
  String get pendingLateAnswersFilter => _resolve(
    zhCn: '只看待补答',
    zhTw: '只看待補答',
    en: 'Only unanswered',
    ja: '未回答のみ',
    ko: '답 안 한 것만',
  );
  String get lateAnswerAvailable => _resolve(
    zhCn: '可补答',
    zhTw: '可補答',
    en: 'Can answer',
    ja: 'あとから答えられます',
    ko: '답할 수 있어요',
  );
  String get answeredCanEdit => _resolve(
    zhCn: '已回答，可修改',
    zhTw: '已回答，可修改',
    en: 'Answered — can edit',
    ja: '回答済み・編集できます',
    ko: '답했어요 · 수정 가능',
  );
  String get questionLoadFailed => _resolve(
    zhCn: '今天的问题暂时没打开',
    zhTw: '今天的問題暫時沒打開',
    en: "Could not load today's question",
    ja: '今日の質問を読み込めません',
    ko: '질문을 불러오지 못했어요',
  );
  String get historyAction => _resolve(
    zhCn: '往期问答',
    zhTw: '往期問答',
    en: 'Past questions',
    ja: '過去の質問',
    ko: '지난 질문',
  );
  String get historyEmpty => _resolve(
    zhCn: '还没有往期问答',
    zhTw: '還沒有往期問答',
    en: 'No past questions yet',
    ja: 'まだありません',
    ko: '아직 없어요',
  );
  String get historyBrowseByDate => _resolve(
    zhCn: '按日期看',
    zhTw: '按日期看',
    en: 'Browse by date',
    ja: '日付で見る',
    ko: '날짜로 보기',
  );
  String get historyLoadMore => _resolve(
    zhCn: '看更早的问答',
    zhTw: '看更早的問答',
    en: 'Load earlier questions',
    ja: 'もっと前の質問を見る',
    ko: '이전 질문 더 보기',
  );
  String get historyAllLoaded => _resolve(
    zhCn: '已经看到最早的一天了',
    zhTw: '已經看到最早的一天了',
    en: "You've reached the earliest day",
    ja: 'いちばん前の日まで見ました',
    ko: '가장 이른 날까지 봤어요',
  );
  String get historyMonthEmpty => _resolve(
    zhCn: '这个月还没有问答',
    zhTw: '這個月還沒有問答',
    en: 'No questions this month',
    ja: '今月の質問はまだありません',
    ko: '이번 달 질문이 아직 없어요',
  );
  String get historyBackToToday => _resolve(
    zhCn: '回到今天',
    zhTw: '回到今天',
    en: 'Back to today',
    ja: '今日に戻る',
    ko: '오늘로 돌아가기',
  );
  String get historyUnlockedMark => _resolve(
    zhCn: '互相解锁',
    zhTw: '互相解鎖',
    en: 'Both answered',
    ja: 'ふたりで回答済み',
    ko: '둘 다 답함',
  );
  String get historyAnsweredMark => _resolve(
    zhCn: '我已回答',
    zhTw: '我已回答',
    en: 'You answered',
    ja: '回答済み',
    ko: '내가 답함',
  );
  String get lightInteractionSendFailed => _resolve(
    zhCn: '暂时没送到，已帮你保存在本地',
    zhTw: '暫時沒送到，已幫你保存在本地',
    en: 'Not delivered yet — saved on this device',
    ja: '送信できませんでした。端末に保存しました',
    ko: '전송 실패, 기기에 저장했어요',
  );
  String get lightInteractionSaveFailed => _resolve(
    zhCn: '没有记上，请稍后再试',
    zhTw: '沒有記上，請稍後再試',
    en: 'Could not save — try again shortly',
    ja: '保存できませんでした。あとで試してください',
    ko: '저장하지 못했어요. 잠시 후 다시',
  );

  // ── plan & note comments ──────────────────────────────────────────
  String get commentsTitle => _resolve(zhCn: '评论', zhTw: '評論', en: 'Comments');
  String get dailyQaCommentsTitle => _resolve(
    zhCn: '我们的悄悄话',
    zhTw: '我們的悄悄話',
    en: 'Our little whispers',
    ja: 'ふたりのひそひそ話',
    ko: '우리의 속삭임',
  );
  String get dailyQaCommentsLocked => _resolve(
    zhCn: '等你们都回答后，悄悄话就打开',
    zhTw: '等你們都回答後，悄悄話就打開',
    en: 'Whispers open when you have both answered',
    ja: 'ふたりの答えがそろうと開きます',
    ko: '두 사람 모두 답하면 열려요',
  );
  String get dailyQaCommentsEmpty => _resolve(
    zhCn: '还没有悄悄话，说点什么吧',
    zhTw: '還沒有悄悄話，說點什麼吧',
    en: 'No whispers yet — say the first thing',
    ja: 'まだひそひそ話はありません',
    ko: '아직 속삭임이 없어요',
  );
  String get dailyQaCommentsLoadFailed => _resolve(
    zhCn: '悄悄话暂时没加载出来',
    zhTw: '悄悄話暫時沒載入出來',
    en: 'Could not load your whispers',
    ja: 'ひそひそ話を読み込めません',
    ko: '속삭임을 불러오지 못했어요',
  );
  String get dailyQaCommentsLoadMore => _resolve(
    zhCn: '加载更早的悄悄话',
    zhTw: '載入更早的悄悄話',
    en: 'Load earlier whispers',
    ja: '前のひそひそ話を読み込む',
    ko: '이전 속삭임 더 보기',
  );
  String get dailyQaDetailTitle => _resolve(
    zhCn: '问答详情',
    zhTw: '問答詳情',
    en: 'Question details',
    ja: '質問の詳細',
    ko: '질문 상세',
  );
  String get dailyQaAnswersLocked => _resolve(
    zhCn: '答案还没有打开',
    zhTw: '答案還沒有打開',
    en: 'Answers are still sealed',
    ja: '答えはまだ開いていません',
    ko: '아직 답이 열리지 않았어요',
  );
  String get commentsEmpty => _resolve(
    zhCn: '还没有评论，说点什么吧',
    zhTw: '還沒有評論，說點什麼吧',
    en: 'No comments yet — say something',
    ja: 'まだコメントはありません',
    ko: '아직 댓글이 없어요',
  );
  String get commentHint =>
      _resolve(zhCn: '写一句评论…', zhTw: '寫一句評論…', en: 'Write a comment…');
  String get commentWriteAction =>
      _resolve(zhCn: '写评论', zhTw: '寫評論', en: 'Write', ja: 'コメント', ko: '댓글');
  String get commentSend =>
      _resolve(zhCn: '发送', zhTw: '傳送', en: 'Send', ja: '送信', ko: '보내기');
  String get commentFailed => _resolve(
    zhCn: '评论没发出去，请重试',
    zhTw: '評論沒有送出，請重試',
    en: 'Comment did not send — try again',
    ja: 'コメントを送信できませんでした',
    ko: '댓글을 보내지 못했어요',
  );
  String commentsShowAll(int count) => _resolve(
    zhCn: '查看全部 $count 条评论',
    zhTw: '查看全部 $count 條評論',
    en: 'View all $count comments',
    ja: 'コメント $count 件をすべて見る',
    ko: '댓글 $count개 모두 보기',
  );
  String get commentsCollapse => _resolve(
    zhCn: '收起评论',
    zhTw: '收起評論',
    en: 'Collapse comments',
    ja: 'コメントを閉じる',
    ko: '댓글 접기',
  );
  String get commentReplyAction =>
      _resolve(zhCn: '回复', zhTw: '回覆', en: 'Reply', ja: '返信', ko: '답글');
  String commentReplyBanner(String name) => _resolve(
    zhCn: '回复 @$name',
    zhTw: '回覆 @$name',
    en: 'Replying to @$name',
    ja: '@$name に返信',
    ko: '@$name에게 답글',
  );
  String get commentDeleteTitle => _resolve(
    zhCn: '删除这条评论？',
    zhTw: '刪除這條評論？',
    en: 'Delete this comment?',
    ja: 'このコメントを削除しますか？',
    ko: '이 댓글을 삭제할까요?',
  );
  String get commentDeleteBody => _resolve(
    zhCn: '删除后双方都将看不到这条评论。',
    zhTw: '刪除後雙方都將看不到這條評論。',
    en: 'Both of you will stop seeing this comment.',
    ja: '削除すると二人とも見られなくなります。',
    ko: '삭제하면 두 사람 모두 볼 수 없게 됩니다.',
  );
  String get commentDeleteFailed => _resolve(
    zhCn: '删除失败，请重试',
    zhTw: '刪除失敗，請重試',
    en: 'Could not delete — try again',
    ja: '削除できませんでした',
    ko: '삭제하지 못했어요',
  );
  String get commentDeletedPlaceholder => _resolve(
    zhCn: '这条评论已删除',
    zhTw: '這條評論已刪除',
    en: 'This comment was deleted',
    ja: 'このコメントは削除されました',
    ko: '삭제된 댓글입니다',
  );
  String get timelineEntryUnavailable => _resolve(
    zhCn: '这条内容已被删除或暂时不可见',
    zhTw: '這條內容已被刪除或暫時不可見',
    en: 'This entry was deleted or is no longer visible',
    ja: 'この内容は削除されたか、表示できません',
    ko: '삭제되었거나 더 이상 볼 수 없는 콘텐츠예요',
  );

  String get memorySearchEntry => _resolve(
    zhCn: '搜索回忆',
    zhTw: '搜尋回憶',
    en: 'Search memories',
    ja: '思い出を検索',
    ko: '추억 검색',
  );
  // ── v0.2.0 shared memories ─────────────────────────────────────────
  String get memoriesSectionTitle =>
      _resolve(zhCn: '共同回忆', zhTw: '共同回憶', en: 'Our memories');
  String get interactionSectionTitle => _resolve(
    zhCn: '我们的互动',
    zhTw: '我們的互動',
    en: 'Our everyday',
    ja: 'ふたりの交流',
    ko: '우리의 상호작용',
  );
  String get profileAndManagementTitle => _resolve(
    zhCn: '个人资料与管理',
    zhTw: '個人資料與管理',
    en: 'Profile & settings',
    ja: 'プロフィールと管理',
    ko: '프로필 및 관리',
  );
  String get timeLettersTitle =>
      _resolve(zhCn: '时光信箱', zhTw: '時光信箱', en: 'Time letters');
  String get timeLettersSubtitle => _resolve(
    zhCn: '写给未来，到期才能打开',
    zhTw: '寫給未來，到期才能打開',
    en: 'Written for later, sealed until the day',
  );
  String get bucketListTitle => _resolve(
    zhCn: '一起完成的 100 件事',
    zhTw: '一起完成的 100 件事',
    en: '100 things together',
  );
  String get timelineTitle =>
      _resolve(zhCn: '我们的时光轴', zhTw: '我們的時光軸', en: 'Our timeline');
  String get letterComposeAction =>
      _resolve(zhCn: '写一封信', zhTw: '寫一封信', en: 'Write a letter');
  String get letterTitleHint => _resolve(
    zhCn: '给这封信起个名字（可选）',
    zhTw: '給這封信起個名字（可選）',
    en: 'Name this letter (optional)',
  );
  String get letterBodyHint => _resolve(
    zhCn: '想对未来的 TA 说什么？',
    zhTw: '想對未來的 TA 說什麼？',
    en: 'What do you want to tell your future partner?',
  );
  String get letterDeliverLabel =>
      _resolve(zhCn: '开启时间', zhTw: '開啟時間', en: 'Unlocks on');
  String get letterSaveAction =>
      _resolve(zhCn: '封存这封信', zhTw: '封存這封信', en: 'Seal this letter');
  String get letterSavedLabel => _resolve(
    zhCn: '已经封存，等时间打开',
    zhTw: '已經封存，等時間打開',
    en: 'Sealed — time will open it',
  );
  String letterSealedMine(int days) => _resolve(
    zhCn: '由你写给 TA · $days 天后开启',
    zhTw: '由你寫給 TA · $days 天後開啟',
    en: 'Written by you · unlocks in $days days',
  );
  String letterSealedIncoming(int days) => _resolve(
    zhCn: '有一封给你的信 · $days 天后开启',
    zhTw: '有一封給你的信 · $days 天後開啟',
    en: 'A letter for you · unlocks in $days days',
  );
  String get letterReadyLabel =>
      _resolve(zhCn: '可以打开了', zhTw: '可以打開了', en: 'Ready to open');
  String get letterOpenAction =>
      _resolve(zhCn: '打开这封信', zhTw: '打開這封信', en: 'Open the letter');
  String get letterOpenedLabel =>
      _resolve(zhCn: '已打开', zhTw: '已打開', en: 'Opened');
  String get letterEmpty => _resolve(
    zhCn: '还没有信。写给未来一点什么吧。',
    zhTw: '還沒有信。寫給未來一點什麼吧。',
    en: 'No letters yet. Write something for later.',
  );
  String get letterStillSealedLabel =>
      _resolve(zhCn: '还没到打开的时候', zhTw: '還沒到打開的時候', en: 'Not time yet');
  String get bucketAddAction =>
      _resolve(zhCn: '加一件事', zhTw: '加一件事', en: 'Add one');
  String get bucketAddHint => _resolve(
    zhCn: '想一起完成什么？',
    zhTw: '想一起完成什麼？',
    en: 'What do you want to do together?',
  );
  String get bucketEmpty => _resolve(
    zhCn: '还没开始列，写下第一件想一起做的事',
    zhTw: '還沒開始列，寫下第一件想一起做的事',
    en: 'Start with one thing you both want to do',
  );
  String bucketProgressLabel(int done, int total) => _resolve(
    zhCn: '$done / $total 已完成',
    zhTw: '$done / $total 已完成',
    en: '$done of $total done',
  );
  String get bucketMarkDone =>
      _resolve(zhCn: '完成这件事', zhTw: '完成這件事', en: 'Mark as done');
  String get bucketUndo =>
      _resolve(zhCn: '标记没完成', zhTw: '標記沒完成', en: 'Mark as not done');
  String get bucketDeleteAction =>
      _resolve(zhCn: '删除', zhTw: '刪除', en: 'Delete');
  String get bucketConflictLabel => _resolve(
    zhCn: 'TA 刚改过这件事，看看最新内容',
    zhTw: 'TA 剛改過這件事，看看最新內容',
    en: 'Your partner just changed this — look again',
  );
  String get bucketCompletedAtLabel =>
      _resolve(zhCn: '完成于', zhTw: '完成於', en: 'Completed');
  String get timelineEmpty => _resolve(
    zhCn: '还没有回忆，从今天的随记开始吧',
    zhTw: '還沒有回憶，從今天的隨記開始吧',
    en: 'No memories yet — start with a note today',
  );
  String get timelineAllYears =>
      _resolve(zhCn: '全部年份', zhTw: '全部年份', en: 'All years');
  String get timelineAllMonths =>
      _resolve(zhCn: '全部月份', zhTw: '全部月份', en: 'All months');
  String get timelineCoverPhotoLabel =>
      _resolve(zhCn: '封面相册照片', zhTw: '封面相簿照片', en: 'Cover album photo');
  String get memoryLoadFailed => _resolve(
    zhCn: '暂时没能打开，稍后再试',
    zhTw: '暫時沒能打開，稍後再試',
    en: 'Could not open this — try again shortly',
  );
  String get memorySaveAction => _resolve(zhCn: '保存', zhTw: '保存', en: 'Save');
  String get memoryCancelAction =>
      _resolve(zhCn: '取消', zhTw: '取消', en: 'Cancel');
  String get memoryDeletedLabel =>
      _resolve(zhCn: '已移除', zhTw: '已移除', en: 'Removed');
  String timelineKindLabel(String kind) => switch (kind) {
    'note' => _resolve(zhCn: '随记', zhTw: '隨記', en: 'Note'),
    'event' => _resolve(zhCn: '约会', zhTw: '約會', en: 'Date'),
    'anniversary' => _resolve(zhCn: '纪念日', zhTw: '紀念日', en: 'Anniversary'),
    'photo' => _resolve(zhCn: '照片', zhTw: '照片', en: 'Photo'),
    'wish_completed' => _resolve(
      zhCn: '完成的心愿',
      zhTw: '完成的心願',
      en: 'Finished wish',
    ),
    _ => _resolve(zhCn: '回忆', zhTw: '回憶', en: 'Memory'),
  };

  // ── v0.3.0 long-term experience ─────────────────────────────────────
  String get annualReportTitle =>
      _resolve(zhCn: '年度报告', zhTw: '年度報告', en: 'Annual report');
  String annualReportHeadline(int year) =>
      _resolve(zhCn: '我们的 $year 年', zhTw: '我們的 $year 年', en: 'Our $year');
  String annualReportDaysTogether(int days) => _resolve(
    zhCn: '我们已经一起走过 $days 天',
    zhTw: '我們已經一起走過 $days 天',
    en: "We've been together for $days days",
  );
  String get annualReportNoStartDate => _resolve(
    zhCn: '还没有设置恋爱纪念日',
    zhTw: '還沒有設定戀愛紀念日',
    en: 'No relationship start date yet',
  );
  String get annualReportNumbersTitle => _resolve(
    zhCn: '这一年留下的数字',
    zhTw: '這一年留下的數字',
    en: 'Numbers from this year',
  );
  String get annualReportNotesLabel =>
      _resolve(zhCn: '随记', zhTw: '隨記', en: 'Notes');
  String get annualReportPhotosLabel =>
      _resolve(zhCn: '照片', zhTw: '照片', en: 'Photos');
  String get annualReportEventsLabel =>
      _resolve(zhCn: '约会与提醒', zhTw: '約會與提醒', en: 'Dates & reminders');
  String get annualReportWishesLabel =>
      _resolve(zhCn: '完成的心愿', zhTw: '完成的心願', en: 'Wishes done');
  String get annualReportMonthsTitle =>
      _resolve(zhCn: '月份分布', zhTw: '月份分布', en: 'By month');
  String get annualReportNoRecords => _resolve(
    zhCn: '这一年还没有记录',
    zhTw: '這一年還沒有記錄',
    en: 'No records this year yet',
  );
  String get annualReportAnniversariesTitle =>
      _resolve(zhCn: '这一年的纪念日', zhTw: '這一年的紀念日', en: 'Anniversaries this year');
  String get annualReportLatestNoteTitle =>
      _resolve(zhCn: '最近写下的一句', zhTw: '最近寫下的一句', en: 'The latest line');
  String get annualReportWishesDoneTitle => _resolve(
    zhCn: '今年完成的心愿',
    zhTw: '今年完成的心願',
    en: 'Wishes finished this year',
  );
  String get festivalTitle =>
      _resolve(zhCn: '节日惊喜', zhTw: '節日驚喜', en: 'Little celebrations');
  String get festivalSubtitle => _resolve(
    zhCn: '值得期待的温柔日子',
    zhTw: '值得期待的溫柔日子',
    en: 'Gentle days worth looking forward to',
  );
  String festivalDaysUntil(int days) =>
      _resolve(zhCn: '$days 天后', zhTw: '$days 天後', en: 'in $days days');
  String get festivalToday => _resolve(zhCn: '就是今天', zhTw: '就是今天', en: 'Today');
  String festivalSourceLabel(String source) => switch (source) {
    'anniversary' => _resolve(zhCn: '纪念日', zhTw: '紀念日', en: 'Anniversary'),
    'birthday' => _resolve(zhCn: '生日', zhTw: '生日', en: 'Birthday'),
    'festival' => _resolve(zhCn: '节日', zhTw: '節日', en: 'Festival'),
    _ => _resolve(zhCn: '日子', zhTw: '日子', en: 'Day'),
  };
  String get festivalEmpty => _resolve(
    zhCn: '最近没有节日，平凡日子本身也值得庆祝',
    zhTw: '最近沒有節日，平凡日子本身也值得慶祝',
    en: 'No festival soon — ordinary days are worth celebrating too',
  );
  String get festivalScopeNote => _resolve(
    zhCn: '仅包含固定日期与已记录的生日、纪念日；农历节日暂未接入',
    zhTw: '僅包含固定日期與已記錄的生日、紀念日；農曆節日暫未接入',
    en: 'Fixed dates and recorded birthdays/anniversaries only; lunar festivals are not included yet',
  );
  String get exportTitle =>
      _resolve(zhCn: '回忆导出', zhTw: '回憶匯出', en: 'Export memories');
  String get exportSubtitle => _resolve(
    zhCn: '把你授权范围内的回忆打包成一份文件',
    zhTw: '把你授權範圍內的回憶打包成一份檔案',
    en: 'Package the memories you own into one file',
  );
  String get exportAction =>
      _resolve(zhCn: '生成导出文件', zhTw: '生成匯出檔案', en: 'Create export file');
  String get exportSuccess =>
      _resolve(zhCn: '已导出', zhTw: '已匯出', en: 'Exported');
  String get exportChecksumLabel => _resolve(
    zhCn: '校验和（SHA-256）',
    zhTw: '校驗和（SHA-256）',
    en: 'Checksum (SHA-256)',
  );
  String get exportPathLabel =>
      _resolve(zhCn: '文件位置', zhTw: '檔案位置', en: 'File location');
  String get exportHint => _resolve(
    zhCn: '导出内容包含随记、照片路径、日历事件、纪念日、愿望，以及未拆封信件的元数据。',
    zhTw: '匯出內容包含隨記、照片路徑、日曆事件、紀念日、願望，以及未拆封信件的元資料。',
    en: 'The bundle includes notes, photo paths, calendar events, anniversaries, wishes and metadata of sealed letters.',
  );
  String get exportSealedNote => _resolve(
    zhCn: '未到打开时间的信件只导出元数据，不含正文',
    zhTw: '未到打開時間的信件只匯出元資料，不含正文',
    en: 'Letters not yet due export metadata only, never their body',
  );
  String get exportFailed => _resolve(
    zhCn: '导出失败，请稍后再试',
    zhTw: '匯出失敗，請稍後再試',
    en: 'Export failed — try again shortly',
  );

  String get moreActionsLabel => _resolve(
    zhCn: '更多操作',
    zhTw: '更多操作',
    en: 'More actions',
    ja: 'その他の操作',
    ko: '더 보기',
  );
  String get planMarkDoneAction => _resolve(
    zhCn: '标记完成',
    zhTw: '標記完成',
    en: 'Mark done',
    ja: '完了にする',
    ko: '완료로 표시',
  );
  String get planReopenAction => _resolve(
    zhCn: '恢复为想做',
    zhTw: '恢復為想做',
    en: 'Reopen',
    ja: '未完了に戻す',
    ko: '다시 열기',
  );
  String get editAction =>
      _resolve(zhCn: '编辑', zhTw: '編輯', en: 'Edit', ja: '編集', ko: '편집');
  String get deleteAction =>
      _resolve(zhCn: '删除', zhTw: '刪除', en: 'Delete', ja: '削除', ko: '삭제');
  String get cancelAction =>
      _resolve(zhCn: '取消', zhTw: '取消', en: 'Cancel', ja: 'キャンセル', ko: '취소');
  String get planDeleteDialogTitle => _resolve(
    zhCn: '删除这条计划？',
    zhTw: '刪除這條計劃？',
    en: 'Delete this plan?',
    ja: 'このプランを削除しますか？',
    ko: '이 계획을 삭제할까요?',
  );
  String get noteDeleteDialogTitle => _resolve(
    zhCn: '删除这条随记？',
    zhTw: '刪除這條隨記？',
    en: 'Delete this note?',
    ja: 'このメモを削除しますか？',
    ko: '이 메모를 삭제할까요?',
  );
  String get deleteDialogMessage => _resolve(
    zhCn: '删除后，它不再出现在你们的时间线里。',
    zhTw: '刪除後，它不再出現在你們的時間線裡。',
    en: 'It will no longer appear in either timeline.',
    ja: '削除すると、ふたりのタイムラインから消えます。',
    ko: '삭제하면 두 사람의 타임라인에서 사라져요.',
  );

  String get bucketAddPhotoLabel => _resolve(
    zhCn: '添加一张照片',
    zhTw: '新增一張照片',
    en: 'Add a photo',
    ja: '写真を追加',
    ko: '사진 추가',
  );
  String get bucketRemovePhotoLabel => _resolve(
    zhCn: '移除照片',
    zhTw: '移除照片',
    en: 'Remove photo',
    ja: '写真を削除',
    ko: '사진 삭제',
  );
  String get bucketPhotoSavedLabel => _resolve(
    zhCn: '照片已保存',
    zhTw: '照片已儲存',
    en: 'Photo saved',
    ja: '写真を保存しました',
    ko: '사진을 저장했어요',
  );
  String get bucketPhotoFailedLabel => _resolve(
    zhCn: '照片没有上传成功，再试一次',
    zhTw: '照片沒有上傳成功，再試一次',
    en: 'Photo upload failed — try again',
    ja: '写真をアップロードできませんでした',
    ko: '사진 업로드에 실패했어요',
  );
  String get festivalBlessingAction => _resolve(
    zhCn: '送上祝福',
    zhTw: '送上祝福',
    en: 'Send a blessing',
    ja: '祝福を送る',
    ko: '축복 보내기',
  );
  String get festivalBlessingSent => _resolve(
    zhCn: '祝福已经收在心里',
    zhTw: '祝福已經收在心裡',
    en: 'Blessing kept close',
    ja: '祝福を胸にしまいました',
    ko: '마음에 담아 두었어요',
  );
  String festivalTodayTitle(String title) => _resolve(
    zhCn: '今天是 $title',
    zhTw: '今天是 $title',
    en: 'Today is $title',
    ja: '今日は $title',
    ko: '오늘은 $title',
  );
  String festivalBlessingMessage(String title) => _resolve(
    zhCn: '$title快乐。愿今天的光很轻，风很软，身边的人一直在。',
    zhTw: '$title快樂。願今天的光很輕，風很軟，身邊的人一直在。',
    en: 'Happy $title. May today be gentle, and may the person beside you stay.',
    ja: '$titleおめでとう。今日がやさしくありますように。',
    ko: '$title 축하해요. 오늘이 부드럽게 빛나길.',
  );

  String get homeStatDaysLabel =>
      _resolve(zhCn: '相伴', zhTw: '相伴', en: 'Together', ja: '一緒に', ko: '함께한');
  String get homeStatAnniversaryLabel =>
      _resolve(zhCn: '纪念日', zhTw: '紀念日', en: 'Dates', ja: '記念日', ko: '기념일');
  String get homeStatNotesLabel =>
      _resolve(zhCn: '随记', zhTw: '隨記', en: 'Notes', ja: 'メモ', ko: '메모');
  String get homeStatPlansLabel =>
      _resolve(zhCn: '计划', zhTw: '計畫', en: 'Plans', ja: 'プラン', ko: '계획');
  String get statUnavailableLabel => '—';
  String get homeNoUpcomingDate => _resolve(
    zhCn: '还没有记下重要的日子',
    zhTw: '還沒有記下重要的日子',
    en: 'No special dates saved yet',
    ja: '大切な日はまだありません',
    ko: '아직 중요한 날이 없어요',
  );
  String get homeDaysUnitShort =>
      _resolve(zhCn: '天', zhTw: '天', en: 'd', ja: '日', ko: '일');
  String get homeSincePrefix =>
      _resolve(zhCn: '从', zhTw: '從', en: 'Since', ja: 'から', ko: '부터');
  String get nextDateCountdownLabel =>
      _resolve(zhCn: '倒计时', zhTw: '倒數', en: 'left', ja: 'まで', ko: '남음');
  String get homeImageNotePreview => _resolve(
    zhCn: '图片随记',
    zhTw: '圖片隨記',
    en: 'Photo note',
    ja: '写真メモ',
    ko: '사진 메모',
  );
  String get homeHeroPhotoLabel => _resolve(
    zhCn: '我们的照片',
    zhTw: '我們的照片',
    en: 'Our photo',
    ja: 'ふたりの写真',
    ko: '우리의 사진',
  );

  // ── Home hero card ────────────────────────────────────────────────────

  /// 预设情绪文案列表，每次打开 APP 随机选择一条。
  List<String> get homeHeroQuotes => [
    _resolve(
      zhCn: '我们的故事',
      zhTw: '我們的故事',
      en: 'Our Story',
      ja: '私たちの物語',
      ko: '우리의 이야기',
    ),
    _resolve(
      zhCn: '今天也是想你的一天',
      zhTw: '今天也是想你的一天',
      en: 'Missing you today too',
      ja: '今日もあなたが恋しい',
      ko: '오늘도 보고픈 하루',
    ),
    _resolve(
      zhCn: '今晚月色很温柔',
      zhTw: '今晚月色很溫柔',
      en: 'The moon is gentle tonight',
      ja: '今夜の月は優しい',
      ko: '오늘 밤 달이 부드러워',
    ),
    _resolve(
      zhCn: '每一天都值得纪念',
      zhTw: '每一天都值得紀念',
      en: 'Every day is worth celebrating',
      ja: '毎日が記念日',
      ko: '매일매일이 기념일',
    ),
    _resolve(
      zhCn: '有你真好',
      zhTw: '有你真好',
      en: 'So glad to have you',
      ja: 'いてくれてよかった',
      ko: '있어줘서 고마워',
    ),
  ];

  String get homeHeroDaysTogetherLabel => _resolve(
    zhCn: '我们已经一起走过',
    zhTw: '我們已經一起走過',
    en: 'We have been together for',
    ja: '一緒に過ごした日数',
    ko: '함께한 날',
  );

  String get homeHeroDaysUnit =>
      _resolve(zhCn: '天', zhTw: '天', en: 'days', ja: '日', ko: '일');

  String get homeHeroWaitingForPartner => _resolve(
    zhCn: '等待另一半加入',
    zhTw: '等待另一半加入',
    en: 'Waiting for your partner to join',
    ja: 'パートナーの参加を待っています',
    ko: '파트너의 참여를 기다리고 있어요',
  );

  String partnerActivityTitle(int count) => _resolve(
    zhCn: 'TA 新写了 $count 条内容',
    zhTw: 'TA 新寫了 $count 條內容',
    en: 'Your partner added $count new item${count == 1 ? '' : 's'}',
    ja: 'パートナーが $count 件追加しました',
    ko: '파트너가 $count개를 새로 남겼어요',
  );
  String get partnerActivityHint => _resolve(
    zhCn: '点开看看',
    zhTw: '點開看看',
    en: 'Tap to see',
    ja: 'タップして見る',
    ko: '눌러서 보기',
  );

  String get homeDailyQuoteLabel => _resolve(
    zhCn: '今日心语',
    zhTw: '今日心語',
    en: "Today's note",
    ja: '今日のひとこと',
    ko: '오늘의 한마디',
  );

  String homeHeroAnniversaryCountdown(String title, int days) => _resolve(
    zhCn: '距离$title还有 $days 天',
    zhTw: '距離$title還有 $days 天',
    en: '$title in $days days',
    ja: '$titleまで $days 日',
    ko: '$title까지 $days 일',
  );

  // ── Network error ─────────────────────────────────────────────────────

  String get networkCheckConnectionError => _resolve(
    zhCn: '请检查网络连接',
    zhTw: '請檢查網路連線',
    en: 'Please check your network connection',
    ja: 'ネットワーク接続を確認してください',
    ko: '네트워크 연결을 확인하세요',
  );

  String get homeTab =>
      _resolve(zhCn: '首页', zhTw: '首頁', en: 'Home', ja: 'ホーム', ko: '홈');
  String get calendarTab =>
      _resolve(zhCn: '日历', zhTw: '日曆', en: 'Calendar', ja: 'カレンダー', ko: '캘린더');
  String get plansNotesTab => _resolve(
    zhCn: '计划笔记',
    zhTw: '計畫筆記',
    en: 'Plans & Notes',
    ja: 'プラン・メモ',
    ko: '계획・메모',
  );
  String get usTab =>
      _resolve(zhCn: '我们', zhTw: '我們', en: 'Us', ja: 'ふたり', ko: '우리');

  String get overviewSection => _resolve(
    zhCn: '我们概览',
    zhTw: '我們概覽',
    en: 'Our overview',
    ja: 'ふたりの概要',
    ko: '우리의 개요',
  );
  String get nextDateSection => _resolve(
    zhCn: '下一个重要日期',
    zhTw: '下一個重要日期',
    en: 'Next important date',
    ja: '次の記念日',
    ko: '다음 중요한 날',
  );
  String get recentUpdateSection => _resolve(
    zhCn: '最近随记',
    zhTw: '最近隨記',
    en: 'Recent note',
    ja: '最近のメモ',
    ko: '최근 메모',
  );
  String get recentPlanSection => _resolve(
    zhCn: '最近计划',
    zhTw: '最近計畫',
    en: 'Recent plan',
    ja: '最近のプラン',
    ko: '최근 계획',
  );
  String get quickLinksSection => _resolve(
    zhCn: '快速操作',
    zhTw: '快速操作',
    en: 'Quick actions',
    ja: 'クイックアクション',
    ko: '빠른 실행',
  );

  String get writeNoteLabel => _resolve(
    zhCn: '写随记',
    zhTw: '寫隨記',
    en: 'Write a note',
    ja: 'メモを書く',
    ko: '메모 작성',
  );
  String get createPlanLabel => _resolve(
    zhCn: '新建计划',
    zhTw: '新建計畫',
    en: 'New plan',
    ja: '新しいプラン',
    ko: '새 계획',
  );
  String get goCalendarLabel => _resolve(
    zhCn: '去日历',
    zhTw: '去日曆',
    en: 'Open calendar',
    ja: 'カレンダーを開く',
    ko: '캘린더 열기',
  );
  String get goUsLabel => _resolve(
    zhCn: '去我们',
    zhTw: '去我們',
    en: 'Open Us',
    ja: 'ふたりを開く',
    ko: '우리 열기',
  );

  String get avatarLabelOne => isChinese ? '满' : 'X';
  String get avatarLabelTwo => isChinese ? '澈' : 'A';
  String get coupleNames => isChinese ? '小满 和 阿澈' : 'Xiaoman & Ache';
  String get relationshipStatus => isChinese ? '一起第 214 天' : 'Day 214 together';
  String get relationshipMood => isChinese
      ? '这周都不算太忙，周五晚上留给一起出门。'
      : 'This week feels calm enough. Friday night is still saved for the two of you.';
  String get spaceStatusLabel => _resolve(
    zhCn: '空间状态',
    zhTw: '空間狀態',
    en: 'Space status',
    ja: 'スペースの状態',
    ko: '공간 상태',
  );
  String get spaceStatusValue => isChinese ? '稳定同步中' : 'Steady and shared';
  String get overviewChipOne => isChinese ? '今晚都在线' : 'Both around tonight';
  String get overviewChipTwo => isChinese ? '周五留给约会' : 'Friday kept for a date';

  String get noteComposerTitle => _resolve(
    zhCn: '想留一句话时，就写在这里',
    en: 'Leave a note whenever it feels right',
  );
  String get noteComposerHint => _resolve(
    zhCn: '不用写很多，想到什么就留一点。',
    en: 'Keep it light. A few words are enough.',
  );
  String get noteComposerExample => _resolve(
    zhCn: '比如：回来的路上别忘了买点水果，我想留一半给明天早上。',
    en: 'For example: grab some fruit on the way back. I want to save half for tomorrow morning.',
  );

  List<String> get weekLabels => switch (language) {
    AppLanguage.zhCn ||
    AppLanguage.zhTw => const ['一', '二', '三', '四', '五', '六', '日'],
    AppLanguage.en => const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
    AppLanguage.ja => const ['月', '火', '水', '木', '金', '土', '日'],
    AppLanguage.ko => const ['월', '화', '수', '목', '금', '토', '일'],
  };
  String get monthYearLabel => _resolve(
    zhCn: '2026 年 6 月',
    zhTw: '2026 年 6 月',
    en: 'June 2026',
    ja: '2026年6月',
    ko: '2026년 6월',
  );

  String get calendarTitle => calendarTab;
  String get calendarLeadTitle =>
      _resolve(zhCn: '本月安排', en: 'This month at a glance');
  String get calendarLeadSubtitle => _resolve(
    zhCn: '纪念日、约会和提醒，都放在这里。',
    en: 'Anniversaries, scheduled plans, and reminders stay here.',
  );
  String get selectedDateSection =>
      _resolve(zhCn: '选中日期详情', en: 'Selected date details');
  String get upcomingEventsSection => _resolve(
    zhCn: '近期事项',
    zhTw: '近期事項',
    en: 'Coming up soon',
    ja: '近日の予定',
    ko: '다가오는 일정',
  );
  String get createCalendarEntrySection => _resolve(
    zhCn: '添加事件',
    zhTw: '新增事件',
    en: 'Add event',
    ja: 'イベント追加',
    ko: '이벤트 추가',
  );
  String get selectedDateLabel =>
      isChinese ? '6 月 6 日 · 周六' : 'June 6 · Saturday';
  String get createAnniversaryLabel => _resolve(
    zhCn: '纪念日',
    zhTw: '紀念日',
    en: 'Anniversary',
    ja: '記念日',
    ko: '기념일',
  );
  String get createDatePlanLabel =>
      _resolve(zhCn: '约会', zhTw: '約會', en: 'Date plan', ja: 'デート', ko: '데이트');
  String get createReminderLabel =>
      _resolve(zhCn: '提醒', zhTw: '提醒', en: 'Reminder', ja: 'リマインダー', ko: '알림');
  String get plansNotesTitle => plansNotesTab;
  String get plansNotesLeadTitle =>
      _resolve(zhCn: '没定日期的，先放这里', en: 'Keep undecided things here first');
  String get plansNotesLeadSubtitle => _resolve(
    zhCn: '有日期的去日历，没日期的计划和随记留在这里。',
    en: 'Dated items belong in calendar. Undated plans and notes stay here.',
  );
  String get plansSectionTitle =>
      _resolve(zhCn: '计划', zhTw: '計畫', en: 'Plans', ja: 'プラン', ko: '계획');
  String get plansSectionSubtitle => _resolve(
    zhCn: '还没定日期的想法、待讨论事项和约会意向。',
    en: 'Undated ideas, date intentions, and things to discuss.',
  );
  String get notesSectionTitle =>
      _resolve(zhCn: '随记', zhTw: '隨記', en: 'Notes', ja: 'メモ', ko: '메모');
  String get notesSectionSubtitle => _resolve(
    zhCn: '随手记下的小事、心情和共享日常。',
    en: 'Light shared notes, little thoughts, and daily moments.',
  );
  String get moveToCalendarLabel =>
      _resolve(zhCn: '以后放进日历', en: 'Later move to calendar');
  String get addPlanLabel => _resolve(
    zhCn: '加一个计划',
    zhTw: '加一個計畫',
    en: 'Add a plan',
    ja: 'プランを追加',
    ko: '계획 추가',
  );
  String get addNoteLabel => _resolve(
    zhCn: '写一条随记',
    zhTw: '寫一條隨記',
    en: 'Write a note',
    ja: 'メモを書く',
    ko: '메모 작성',
  );

  String get switchToNotesHint => _resolve(
    zhCn: '看看随记',
    zhTw: '看看隨記',
    en: 'Switch to notes',
    ja: 'メモを見る',
    ko: '메모 보기',
  );
  String get switchToPlansHint => _resolve(
    zhCn: '看看计划',
    zhTw: '看看計畫',
    en: 'Switch to plans',
    ja: 'プランを見る',
    ko: '계획 보기',
  );

  String get usTitle => usTab;
  String get usLeadTitle => _resolve(
    zhCn: '我们的空间',
    zhTw: '我們的空間',
    en: 'Our shared space',
    ja: 'ふたりのスペース',
    ko: '우리의 공간',
  );
  String get usLeadSubtitle => _resolve(
    zhCn: '把自己的偏好和两个人一起用的规则，都放在同一个地方。',
    zhTw: '把自己的偏好和兩個人一起用的規則，都放在同一個地方。',
    en: 'Keep your personal preferences and shared space rules together.',
    ja: '個人の設定とふたりのルールを一か所にまとめましょう。',
    ko: '개인 설정과 두 사람의 규칙을 한 곳에 모아보세요.',
  );
  String get settingsMoreTitle => _resolve(
    zhCn: '设置与更多',
    zhTw: '設定與更多',
    en: 'Settings & more',
    ja: '設定とその他',
    ko: '설정 및 기타',
  );
  String get settingsMoreSubtitle => _resolve(
    zhCn: '语言、主题、通知和账号相关设置都在这里。',
    zhTw: '語言、主題、通知和帳號相關設定都在這裡。',
    en: 'Language, theme, notifications, and account settings are all here.',
    ja: '言語、テーマ、通知、アカウント設定がすべてここにあります。',
    ko: '언어, 테마, 알림, 계정 설정이 모두 여기에 있습니다.',
  );
  String get preferencesSection => _resolve(
    zhCn: '我的偏好',
    zhTw: '我的偏好',
    en: 'My preferences',
    ja: '個人設定',
    ko: '내 설정',
  );
  String get spaceSection => _resolve(
    zhCn: '我们的空间',
    zhTw: '我們的空間',
    en: 'Our space',
    ja: 'ふたりのスペース',
    ko: '우리의 공간',
  );
  String get sessionSection => _resolve(
    zhCn: '当前会话',
    zhTw: '目前工作階段',
    en: 'Current session',
    ja: '現在のセッション',
    ko: '현재 세션',
  );

  // ── Anniversary ──────────────────────────────────────────────────────

  String get anniversarySectionTitle => _resolve(
    zhCn: '纪念日',
    zhTw: '紀念日',
    en: 'Anniversaries',
    ja: '記念日',
    ko: '기념일',
  );
  String get firstMetAnniversary => _resolve(
    zhCn: '相识纪念日',
    zhTw: '相識紀念日',
    en: 'First Met',
    ja: '出会った記念日',
    ko: '처음 만난 날',
  );
  String get relationshipStartAnniversary => _resolve(
    zhCn: '恋爱纪念日',
    zhTw: '戀愛紀念日',
    en: 'Together Since',
    ja: '付き合い始めた記念日',
    ko: '사귀기 시작한 날',
  );
  String get addCustomAnniversary => _resolve(
    zhCn: '添加自定义纪念日',
    zhTw: '添加自定義紀念日',
    en: 'Add custom anniversary',
    ja: 'カスタム記念日を追加',
    ko: '커스텀 기념일 추가',
  );
  String get customAnniversaryTitleHint => _resolve(
    zhCn: '纪念日名称',
    zhTw: '紀念日名稱',
    en: 'Anniversary title',
    ja: '記念日の名前',
    ko: '기념일 이름',
  );
  String get deleteAnniversary => _resolve(
    zhCn: '删除纪念日',
    zhTw: '刪除紀念日',
    en: 'Delete anniversary',
    ja: '記念日を削除',
    ko: '기념일 삭제',
  );
  String get deleteAnniversaryConfirm => _resolve(
    zhCn: '确定要删除这个纪念日吗？',
    zhTw: '確定要刪除這個紀念日嗎？',
    en: 'Are you sure you want to delete this anniversary?',
    ja: 'この記念日を削除しますか？',
    ko: '이 기념일을 삭제하시겠습니까?',
  );
  String get maxCustomAnniversariesReached => _resolve(
    zhCn: '最多只能添加两个自定义纪念日',
    zhTw: '最多只能添加兩個自定義紀念日',
    en: 'You can add up to 2 custom anniversaries',
    ja: 'カスタム記念日は最大2つまで',
    ko: '커스텀 기념일은 최대 2개까지',
  );
  String get anniversaryDateLabel =>
      _resolve(zhCn: '日期', zhTw: '日期', en: 'Date', ja: '日付', ko: '날짜');

  String get nextEventLabel => _resolve(
    zhCn: '下一个安排',
    zhTw: '下一個安排',
    en: 'Next event',
    ja: '次の予定',
    ko: '다음 일정',
  );
  String get noUpcomingEvent => _resolve(
    zhCn: '暂无安排',
    zhTw: '暫無安排',
    en: 'No upcoming events',
    ja: '予定なし',
    ko: '예정 없음',
  );
  String get privacySection => _resolve(
    zhCn: '隐私与共享',
    zhTw: '隱私與共享',
    en: 'Privacy & sharing',
    ja: 'プライバシーと共有',
    ko: '개인정보 및 공유',
  );
  String get languageTitle =>
      _resolve(zhCn: '语言', zhTw: '語言', en: 'Language', ja: '言語', ko: '언어');
  String get themeTitle => _resolve(
    zhCn: '主题模式',
    zhTw: '主題模式',
    en: 'Theme mode',
    ja: 'テーマ',
    ko: '테마',
  );
  String get timeZoneTitle => _resolve(
    zhCn: '时区',
    zhTw: '時區',
    en: 'Time zone',
    ja: 'タイムゾーン',
    ko: '시간대',
  );
  String get timeZoneHint => _resolve(
    zhCn: '首页、日历和随记时间都会按这里展示。',
    zhTw: '首頁、日曆和隨記時間都會按這裡展示。',
    en: 'Home, calendar, and note times follow this device time zone.',
    ja: 'ホーム、カレンダー、メモの時間はこのデバイスのタイムゾーンに従います。',
    ko: '홈, 캘린더, 메모 시간은 이 기기의 시간대를 따릅니다.',
  );
  String get notificationPreviewTitle => _resolve(
    zhCn: '通知预览',
    zhTw: '通知預覽',
    en: 'Notification previews',
    ja: '通知プレビュー',
    ko: '알림 미리보기',
  );
  String get notificationPreviewSubtitle => _resolve(
    zhCn: '在通知里直接显示随记和提醒内容。',
    zhTw: '在通知裡直接顯示隨記和提醒內容。',
    en: 'Show note and reminder text directly inside notifications.',
    ja: '通知内にメモとリマインダーの内容を直接表示します。',
    ko: '알림에 메모와 알림 내용을 직접 표시합니다.',
  );
  String get appearanceSettingsTitle => _resolve(
    zhCn: '外观与语言',
    zhTw: '外觀與語言',
    en: 'Appearance',
    ja: '外観と言語',
    ko: '외관 및 언어',
  );
  String get notificationSettingsTitle => _resolve(
    zhCn: '通知设置',
    zhTw: '通知設定',
    en: 'Notifications',
    ja: '通知設定',
    ko: '알림 설정',
  );
  String get systemNotificationTitle => _resolve(
    zhCn: '系统通知',
    zhTw: '系統通知',
    en: 'System notifications',
    ja: 'システム通知',
    ko: '시스템 알림',
  );
  String get systemNotificationSubtitle => _resolve(
    zhCn: '在通知栏显示评论、回复、计划和纪念日提醒',
    zhTw: '在通知列顯示評論、回覆、計畫和紀念日提醒',
    en: 'Show comments, replies, plans and anniversaries in the notification shade',
  );
  String get commentNotificationTitle => _resolve(
    zhCn: '评论通知',
    zhTw: '評論通知',
    en: 'Comment notifications',
    ja: 'コメント通知',
    ko: '댓글 알림',
  );
  String get replyNotificationTitle => _resolve(
    zhCn: '回复通知',
    zhTw: '回覆通知',
    en: 'Reply notifications',
    ja: '返信通知',
    ko: '답글 알림',
  );
  String get planNotificationTitle => _resolve(
    zhCn: '共同计划通知',
    zhTw: '共同計畫通知',
    en: 'Shared-plan notifications',
    ja: '共同プラン通知',
    ko: '공동 계획 알림',
  );
  String get anniversaryNotificationTitle => _resolve(
    zhCn: '纪念日通知',
    zhTw: '紀念日通知',
    en: 'Anniversary notifications',
    ja: '記念日通知',
    ko: '기념일 알림',
  );
  String get notificationPermissionDenied => _resolve(
    zhCn: '系统通知权限未开启；站内消息中心仍可正常使用。',
    zhTw: '系統通知權限未開啟；站內訊息中心仍可正常使用。',
    en: 'System notification permission is off. The in-app message center still works.',
  );
  String get notificationPermissionHint => _resolve(
    zhCn: '可在 Android 系统设置中允许烁悦纪发送通知，不会反复弹窗。',
    zhTw: '可在 Android 系統設定中允許爍悅紀傳送通知，不會反覆彈窗。',
    en: 'You can allow notifications in Android settings; this app will not keep prompting.',
  );
  String get notificationInAppUnaffected => _resolve(
    zhCn: '关闭系统通知不会删除站内消息，未读数量仍会正常更新。',
    zhTw: '關閉系統通知不會刪除站內訊息，未讀數量仍會正常更新。',
    en: 'Turning off system notifications does not remove in-app messages or unread counts.',
  );
  String get notificationSavedLocally => _resolve(
    zhCn: '已保存在本机，联网后会同步到云端。',
    zhTw: '已保存在本機，連網後會同步到雲端。',
    en: 'Saved on this device; it will sync when online.',
  );

  // ── in-app message center ────────────────────────────────────────
  String get notificationsTitle =>
      _resolve(zhCn: '消息', zhTw: '訊息', en: 'Messages', ja: 'メッセージ', ko: '메시지');
  String get notificationsAll =>
      _resolve(zhCn: '全部', zhTw: '全部', en: 'All', ja: 'すべて', ko: '전체');
  String get notificationsUnread =>
      _resolve(zhCn: '未读', zhTw: '未讀', en: 'Unread', ja: '未読', ko: '읽지 않음');
  String get notificationsMarkAllRead => _resolve(
    zhCn: '全部已读',
    zhTw: '全部已讀',
    en: 'Mark all read',
    ja: 'すべて既読',
    ko: '모두 읽음',
  );
  String get notificationsEmpty => _resolve(
    zhCn: '还没有消息，去记录一点什么吧',
    zhTw: '還沒有訊息，去記錄一點什麼吧',
    en: 'No messages yet — record something together',
    ja: 'まだメッセージはありません',
    ko: '아직 메시지가 없어요',
  );
  String get notificationsUnreadEmpty => _resolve(
    zhCn: '所有消息都看过了',
    zhTw: '所有訊息都看過了',
    en: 'You are all caught up',
    ja: 'すべて読みました',
    ko: '모두 읽었어요',
  );
  String get notificationsLoadFailed => _resolve(
    zhCn: '消息加载失败，请重试',
    zhTw: '訊息載入失敗，請重試',
    en: 'Could not load messages — retry',
    ja: 'メッセージを読み込めませんでした',
    ko: '메시지를 불러오지 못했어요',
  );
  String get notificationsMarkedAll => _resolve(
    zhCn: '已全部标记为已读',
    zhTw: '已全部標記為已讀',
    en: 'All marked as read',
    ja: 'すべて既読にしました',
    ko: '모두 읽음으로 표시했어요',
  );
  String get notificationsOpenMissing => _resolve(
    zhCn: '原内容可能已被删除，已为你打开对应页面',
    zhTw: '原內容可能已被刪除，已為你開啟對應頁面',
    en: 'That content may be gone — opened the matching page',
    ja: '元の内容は削除された可能性があります',
    ko: '원본이 삭제되었을 수 있어요',
  );
  String notificationTypeLabel(String type) {
    switch (type) {
      case 'comment':
        return _resolve(zhCn: '评论', zhTw: '評論', en: 'Comment');
      case 'reply':
        return _resolve(zhCn: '回复', zhTw: '回覆', en: 'Reply');
      case 'plan_created':
        return _resolve(zhCn: '新计划', zhTw: '新計畫', en: 'New plan');
      case 'plan_updated':
        return _resolve(zhCn: '计划更新', zhTw: '計畫更新', en: 'Plan update');
      case 'note_created':
        return _resolve(zhCn: '新随记', zhTw: '新隨記', en: 'New note');
      case 'note_updated':
        return _resolve(zhCn: '随记更新', zhTw: '隨記更新', en: 'Note update');
      case 'anniversary':
        return _resolve(zhCn: '纪念日', zhTw: '紀念日', en: 'Anniversary');
      default:
        return _resolve(zhCn: '消息', zhTw: '訊息', en: 'Message');
    }
  }

  String get notificationTimeJustNow =>
      _resolve(zhCn: '刚刚', zhTw: '剛剛', en: 'Just now');
  String notificationTimeMinutes(int minutes) => _resolve(
    zhCn: '$minutes 分钟前',
    zhTw: '$minutes 分鐘前',
    en: '$minutes min ago',
  );
  String notificationTimeHours(int hours) =>
      _resolve(zhCn: '$hours 小时前', zhTw: '$hours 小時前', en: '$hours h ago');
  String notificationTimeDays(int days) =>
      _resolve(zhCn: '$days 天前', zhTw: '$days 天前', en: '$days d ago');

  String get privacySettingsTitle => _resolve(
    zhCn: '隐私与共享',
    zhTw: '隱私與共享',
    en: 'Privacy & sharing',
    ja: 'プライバシーと共有',
    ko: '개인정보 및 공유',
  );
  String get accountSecurityTitle =>
      _resolve(zhCn: '账号与安全', zhTw: '帳號與安全', en: 'Account & security');
  String get accountSecuritySettingsSubtitle => _resolve(
    zhCn: '登录邮箱、手机号和辅助邮箱',
    zhTw: '登入電子郵件、手機號和輔助電子郵件',
    en: 'Login email, phone, and recovery email',
  );
  String get accountSecuritySubtitle => _resolve(
    zhCn: '管理登录方式和用于账号安全的辅助邮箱。',
    zhTw: '管理登入方式和用於帳號安全的輔助電子郵件。',
    en: 'Manage sign-in methods and the recovery email for account security.',
  );
  String get accountSecurityEmailTitle =>
      _resolve(zhCn: '登录邮箱', zhTw: '登入電子郵件', en: 'Login email');
  String get accountSecurityPhoneTitle =>
      _resolve(zhCn: '登录手机号', zhTw: '登入手機號', en: 'Login phone');
  String get accountSecurityRecoveryEmailTitle =>
      _resolve(zhCn: '辅助邮箱', zhTw: '輔助電子郵件', en: 'Recovery email');
  String get accountSecurityEmailUnbound =>
      _resolve(zhCn: '未绑定邮箱', zhTw: '未綁定電子郵件', en: 'No email bound');
  String get accountSecurityPhoneUnbound =>
      _resolve(zhCn: '未绑定手机号', zhTw: '未綁定手機號', en: 'No phone bound');
  String get accountSecurityRecoveryEmailUnbound =>
      _resolve(zhCn: '未绑定', zhTw: '未綁定', en: 'Not bound');
  String get accountSecurityBindEmailLabel =>
      _resolve(zhCn: '绑定邮箱', zhTw: '綁定電子郵件', en: 'Bind email');
  String get accountSecurityBindPhoneLabel =>
      _resolve(zhCn: '绑定手机号', zhTw: '綁定手機號', en: 'Bind phone');
  String get accountSecurityBindRecoveryEmailLabel =>
      _resolve(zhCn: '绑定辅助邮箱', zhTw: '綁定輔助電子郵件', en: 'Bind recovery email');
  String get accountSecurityChangeLabel =>
      _resolve(zhCn: '更换', zhTw: '更換', en: 'Change');
  String get accountSecurityContinueVerifyLabel =>
      _resolve(zhCn: '继续验证', zhTw: '繼續驗證', en: 'Continue');
  String get accountSecurityPrivacyHint => _resolve(
    zhCn:
        '登录邮箱用于登录当前账号；辅助邮箱用于账号安全和后续找回，不会默认展示给 TA。手机号只用于登录和账号安全，当前版本仅支持中国大陆手机号。',
    zhTw:
        '登入電子郵件用於登入目前帳號；輔助電子郵件用於帳號安全和後續找回，不會預設展示給 TA。手機號只用於登入和帳號安全，目前版本僅支援中國大陸手機號。',
    en: 'Login email signs in to this account. Recovery email is for account security and future recovery, and is not shown to your partner by default. Phone is only for sign-in and account security.',
  );
  String get accountSecurityBindPhoneTitle =>
      _resolve(zhCn: '绑定手机号', zhTw: '綁定手機號', en: 'Bind phone number');
  String get accountSecurityBindEmailTitle =>
      _resolve(zhCn: '绑定邮箱', zhTw: '綁定電子郵件', en: 'Bind email');
  String get accountSecurityChangePhoneTitle =>
      _resolve(zhCn: '更换手机号', zhTw: '更換手機號', en: 'Change phone number');
  String get accountSecurityChangeEmailTitle =>
      _resolve(zhCn: '更换邮箱', zhTw: '更換電子郵件', en: 'Change email');
  String get accountSecurityBindRecoveryEmailTitle =>
      _resolve(zhCn: '绑定辅助邮箱', zhTw: '綁定輔助電子郵件', en: 'Bind recovery email');
  String get accountSecurityChangeRecoveryEmailTitle =>
      _resolve(zhCn: '更换辅助邮箱', zhTw: '更換輔助電子郵件', en: 'Change recovery email');
  String get accountSecurityBindPhoneHint => _resolve(
    zhCn: '请输入 11 位大陆手机号。绑定后，它会成为当前账号的登录方式。',
    zhTw: '請輸入 11 位大陸手機號。綁定後，它會成為目前帳號的登入方式。',
    en: 'Enter an 11-digit mainland China phone number. After binding, it can sign in to this account.',
  );
  String get accountSecurityBindEmailHint => _resolve(
    zhCn: '绑定后，这个邮箱会成为当前账号的登录方式。',
    zhTw: '綁定後，這個電子郵件會成為目前帳號的登入方式。',
    en: 'After binding, this email can sign in to this account.',
  );
  String get accountSecurityChangePhoneHint => _resolve(
    zhCn: '请输入新的 11 位大陆手机号，不需要填写 +86。验证后，它会替换当前登录手机号。',
    zhTw: '請輸入新的 11 位大陸手機號，不需要填寫 +86。驗證後，它會取代目前登入手機號。',
    en: 'Enter a new 11-digit mainland China phone number, without +86. After verification, it replaces the current login phone.',
  );
  String get accountSecurityChangeEmailHint => _resolve(
    zhCn: '请输入新的邮箱。验证后，它会替换当前登录邮箱。',
    zhTw: '請輸入新的電子郵件。驗證後，它會取代目前登入電子郵件。',
    en: 'Enter a new email. After verification, it replaces the current login email.',
  );
  String get accountSecurityBindRecoveryEmailHint => _resolve(
    zhCn: '请输入辅助邮箱。验证后，它会用于账号安全和后续找回，不会成为登录邮箱。',
    zhTw: '請輸入輔助電子郵件。驗證後，它會用於帳號安全和後續找回，不會成為登入電子郵件。',
    en: 'Enter a recovery email. After verification, it is used for account security and future recovery, not sign-in.',
  );
  String get accountSecurityChangeRecoveryEmailHint => _resolve(
    zhCn: '请输入新的辅助邮箱。验证后，它会替换当前辅助邮箱，不会成为登录邮箱。',
    zhTw: '請輸入新的輔助電子郵件。驗證後，它會取代目前輔助電子郵件，不會成為登入電子郵件。',
    en: 'Enter a new recovery email. After verification, it replaces the current recovery email and does not become a login email.',
  );
  String get accountSecuritySendBindingCodeLabel =>
      _resolve(zhCn: '发送绑定验证码', zhTw: '發送綁定驗證碼', en: 'Send binding code');
  String get accountSecurityVerifyBindingLabel =>
      _resolve(zhCn: '验证并绑定', zhTw: '驗證並綁定', en: 'Verify and bind');
  String accountSecurityBindingCodeSentTo(String target) => _resolve(
    zhCn: '验证码已发送至 $target',
    zhTw: '驗證碼已發送至 $target',
    en: 'A code has been sent to $target',
  );
  String accountSecurityRecoveryEmailCodeSentTo(String target) => _resolve(
    zhCn: '验证码已发送至辅助邮箱 $target。开发环境可在 Inbucket 查看。',
    zhTw: '驗證碼已發送至輔助電子郵件 $target。開發環境可在 Inbucket 查看。',
    en: 'A code has been sent to recovery email $target. In development, view it in Inbucket.',
  );
  String accountSecurityRecoveryEmailPendingValue(String email) => _resolve(
    zhCn: '$email · 待验证',
    zhTw: '$email · 待驗證',
    en: '$email · Pending',
  );
  String accountSecurityRecoveryEmailVerifiedValue(String email) => _resolve(
    zhCn: '$email · 已验证',
    zhTw: '$email · 已驗證',
    en: '$email · Verified',
  );
  String get accountSecurityNotAuthenticatedMessage => _resolve(
    zhCn: '请先登录后再管理账号安全。',
    zhTw: '請先登入後再管理帳號安全。',
    en: 'Sign in before managing account security.',
  );
  String get accountSecurityBindingConflictMessage => _resolve(
    zhCn: '这个邮箱或手机号已经属于另一个账号，不能直接绑定。',
    zhTw: '這個電子郵件或手機號已經屬於另一個帳號，不能直接綁定。',
    en: 'This email or phone number already belongs to another account.',
  );
  String get accountSecurityRecoveryEmailConflictMessage => _resolve(
    zhCn: '这个邮箱已经属于另一个账号，不能直接绑定。',
    zhTw: '這個電子郵件已經屬於另一個帳號，不能直接綁定。',
    en: 'This email already belongs to another account.',
  );
  String get accountSecuritySameCredentialMessage => _resolve(
    zhCn: '请输入新的邮箱或手机号。',
    zhTw: '請輸入新的電子郵件或手機號。',
    en: 'Enter a new email or phone number.',
  );
  String get accountSecuritySameRecoveryEmailMessage => _resolve(
    zhCn: '请输入新的辅助邮箱。',
    zhTw: '請輸入新的輔助電子郵件。',
    en: 'Enter a new recovery email.',
  );
  String get accountSecurityPhoneBindingSendFailedMessage => _resolve(
    zhCn: '手机号验证码暂时无法发送。当前环境可能尚未配置短信服务，请稍后重试或改用邮箱。',
    zhTw: '手機號驗證碼暫時無法發送。當前環境可能尚未設定簡訊服務，請稍後重試或改用電子郵件。',
    en: 'Phone code could not be sent. SMS delivery may not be configured for this environment. Try again later or use email.',
  );
  String get accountSecurityEmailBindingSendFailedMessage => _resolve(
    zhCn: '邮箱绑定验证码发送失败，请稍后重试。',
    zhTw: '電子郵件綁定驗證碼發送失敗，請稍後重試。',
    en: 'Failed to send the email binding code. Please try again later.',
  );
  String get accountSecurityRecoveryEmailSendFailedMessage => _resolve(
    zhCn: '辅助邮箱验证码发送失败，请稍后重试。',
    zhTw: '輔助電子郵件驗證碼發送失敗，請稍後重試。',
    en: 'Failed to send the recovery email code. Please try again later.',
  );
  String get accountSecurityMissingPendingRecoveryEmailMessage => _resolve(
    zhCn: '请先输入辅助邮箱并发送验证码。',
    zhTw: '請先輸入輔助電子郵件並發送驗證碼。',
    en: 'Enter a recovery email and request a code first.',
  );
  String get accountSecurityRecoveryEmailTokenExpiredMessage => _resolve(
    zhCn: '验证码已过期，请重新发送。',
    zhTw: '驗證碼已過期，請重新發送。',
    en: 'The code has expired. Please send it again.',
  );
  String get accountSecurityBindingVerifyFailedMessage => _resolve(
    zhCn: '绑定验证码校验失败，请确认后重试。',
    zhTw: '綁定驗證碼校驗失敗，請確認後重試。',
    en: 'Binding verification failed. Check the code and try again.',
  );
  String get accountSecurityRecoveryEmailVerifyFailedMessage => _resolve(
    zhCn: '辅助邮箱验证码校验失败，请确认后重试。',
    zhTw: '輔助電子郵件驗證碼校驗失敗，請確認後重試。',
    en: 'Recovery email verification failed. Check the code and try again.',
  );
  String get accountSecurityDangerSectionTitle =>
      _resolve(zhCn: '危险操作', zhTw: '危險操作', en: 'Dangerous actions');
  String get accountSecurityDangerSectionSubtitle => _resolve(
    zhCn: '这些操作会影响当前账号，请慢慢确认。',
    zhTw: '這些操作會影響目前帳號，請慢慢確認。',
    en: 'These actions affect this account. Review them carefully.',
  );
  String get accountSecurityDeleteAccountTitle =>
      _resolve(zhCn: '注销账号', zhTw: '註銷帳號', en: 'Delete account');
  String get accountSecurityDeleteAccountSubtitle => _resolve(
    zhCn: '单人态可注销账号，历史共享数据不会批量删除。',
    zhTw: '單人狀態可註銷帳號，歷史共享資料不會批量刪除。',
    en: 'Available in solo mode. Historical shared data is not batch-deleted.',
  );
  String get accountSecurityDeleteBlockedTitle => _resolve(
    zhCn: '暂时不能注销账号',
    zhTw: '暫時不能註銷帳號',
    en: 'Account deletion is paused',
  );
  String get accountSecurityDeleteBlockedBody => _resolve(
    zhCn: '你们仍在一个双人空间中。为了避免影响 TA 的空间状态，请先解除当前双人空间，再注销账号。',
    zhTw: '你們仍在一個雙人空間中。為了避免影響 TA 的空間狀態，請先解除目前雙人空間，再註銷帳號。',
    en: 'You are still in a couple space. To avoid affecting your partner’s space state, leave the current couple space before deleting the account.',
  );
  String get accountSecurityOpenSpaceStatusLabel =>
      _resolve(zhCn: '去空间状态', zhTw: '去空間狀態', en: 'Open space status');
  String get accountSecurityDeleteFirstConfirmTitle => _resolve(
    zhCn: '确认要注销账号吗？',
    zhTw: '確認要註銷帳號嗎？',
    en: 'Delete this account?',
  );
  String get accountSecurityDeleteFirstConfirmBody => _resolve(
    zhCn: '注销后将无法继续用当前账号登录，个人资料和账号凭证会停止使用。历史共享数据不会由客户端批量删除。',
    zhTw: '註銷後將無法繼續用目前帳號登入，個人資料和帳號憑證會停止使用。歷史共享資料不會由客戶端批量刪除。',
    en: 'After deletion, this account can no longer sign in. Profile and login credentials stop being used. Historical shared data is not batch-deleted by the client.',
  );
  String get accountSecurityDeleteFirstConfirmLabel =>
      _resolve(zhCn: '继续确认', zhTw: '繼續確認', en: 'Continue');
  String get accountSecurityDeleteSecondConfirmTitle =>
      _resolve(zhCn: '再次确认注销', zhTw: '再次確認註銷', en: 'Confirm deletion again');
  String get accountSecurityDeleteSecondConfirmBody => _resolve(
    zhCn: '确认后将由服务端安全注销当前账号，并清理本地会话。客户端不会批量删除共享数据。',
    zhTw: '確認後將由服務端安全註銷目前帳號，並清理本地工作階段。客戶端不會批量刪除共享資料。',
    en: 'After confirmation, the server will delete this account and clear the local session. The client will not batch-delete shared data.',
  );
  String get accountSecurityDeleteSecondConfirmLabel =>
      _resolve(zhCn: '确认注销', zhTw: '確認註銷', en: 'Confirm deletion');
  String get accountSecurityDeleteFailedTitle =>
      _resolve(zhCn: '注销失败', zhTw: '註銷失敗', en: 'Deletion failed');
  String get accountSecurityDeleteFailedBody => _resolve(
    zhCn: '账号没有被删除。请稍后重试，或先确认你已经解除当前双人空间。',
    zhTw: '帳號沒有被刪除。請稍後重試，或先確認你已解除目前雙人空間。',
    en: 'The account was not deleted. Try again later, or make sure you have left the current couple space.',
  );
  String get accountSecurityDeleteDialogOkLabel =>
      _resolve(zhCn: '知道了', zhTw: '知道了', en: 'OK');
  String get accountSecurityPasswordTitle =>
      _resolve(zhCn: '登录密码', zhTw: '登入密碼', en: 'Password');
  String get accountSecurityPasswordUnsetValue =>
      _resolve(zhCn: '未设置', zhTw: '未設定', en: 'Not set');
  String get accountSecurityPasswordSetValue =>
      _resolve(zhCn: '已设置', zhTw: '已設定', en: 'Set');
  String get accountSecuritySetPasswordLabel =>
      _resolve(zhCn: '设置密码', zhTw: '設定密碼', en: 'Set password');
  String get accountSecurityChangePasswordLabel =>
      _resolve(zhCn: '修改密码', zhTw: '修改密碼', en: 'Change password');
  String get accountSecuritySetPasswordTitle =>
      _resolve(zhCn: '设置密码', zhTw: '設定密碼', en: 'Set password');
  String get accountSecurityChangePasswordTitle =>
      _resolve(zhCn: '修改密码', zhTw: '修改密碼', en: 'Change password');
  String get accountSecurityPasswordHint => _resolve(
    zhCn: '密码要求：6-12 位，必须同时包含字母、数字、特殊符号。',
    zhTw: '密碼要求：6-12 位，必須同時包含字母、數字、特殊符號。',
    en: 'Use 6-12 characters with letters, numbers, and symbols.',
  );
  String get accountSecuritySavePasswordLabel =>
      _resolve(zhCn: '保存密码', zhTw: '儲存密碼', en: 'Save password');
  String get accountSecurityPasswordUpdatedMessage =>
      _resolve(zhCn: '密码已更新', zhTw: '密碼已更新', en: 'Password updated');
  String get accountSecurityPasswordUpdateFailedMessage => _resolve(
    zhCn: '密码更新失败，请稍后重试。',
    zhTw: '密碼更新失敗，請稍後重試。',
    en: 'Failed to update password. Please try again.',
  );

  String get cycleSharingTitle => _resolve(
    zhCn: '经期记录共享',
    zhTw: '經期記錄共享',
    en: 'Share cycle records',
    ja: '生理期間の記録を共有',
    ko: '생리 기간 기록 공유',
  );
  String get cycleSharingSubtitle => _resolve(
    zhCn: '开启后，伴侣可以在日历中看到你的经期记录',
    zhTw: '開啟後，伴侶可以在日曆中看到你的經期記錄',
    en: 'When enabled, your partner can see your cycle records on the calendar',
    ja: 'オンにすると、パートナーがカレンダーであなたの生理期間の記録を確認できます',
    ko: '켜면 파트너가 캘린더에서 내 생리 기간 기록을 볼 수 있습니다',
  );
  String get cycleSharingEnabledLabel =>
      _resolve(zhCn: '已共享', zhTw: '已共享', en: 'Shared', ja: '共有中', ko: '공유됨');
  String get cycleSharingDisabledLabel => _resolve(
    zhCn: '未共享',
    zhTw: '未共享',
    en: 'Not shared',
    ja: '未共有',
    ko: '공유 안 함',
  );
  String get privacySettingsHiddenForMale => _resolve(
    zhCn: '当前没有需要设置的隐私共享项。',
    zhTw: '目前沒有需要設定的隱私共享項。',
    en: 'There are no privacy sharing options for this profile.',
    ja: 'このプロフィールで設定できる共有項目はありません。',
    ko: '이 프로필에서 설정할 개인정보 공유 항목이 없습니다.',
  );
  String get viewProfileTitle => _resolve(
    zhCn: '个人资料',
    zhTw: '個人資料',
    en: 'Profile',
    ja: 'プロフィール',
    ko: '프로필',
  );
  String get signOutTitle => _resolve(
    zhCn: '退出登录',
    zhTw: '登出',
    en: 'Sign out',
    ja: 'ログアウト',
    ko: '로그아웃',
  );
  String get notificationPreviewEnabledLabel => _resolve(
    zhCn: '预览已开启',
    zhTw: '預覽已開啟',
    en: 'Preview on',
    ja: 'プレビュー有効',
    ko: '미리보기 켜짐',
  );
  String get notificationPreviewDisabledLabel => _resolve(
    zhCn: '预览已关闭',
    zhTw: '預覽已關閉',
    en: 'Preview off',
    ja: 'プレビュー無効',
    ko: '미리보기 꺼짐',
  );
  String get petalAnimationTitle => _resolve(
    zhCn: '浪漫花瓣动效',
    zhTw: '浪漫花瓣動效',
    en: 'Falling petals',
    ja: '花びらの演出',
    ko: '꽃잎 효과',
  );
  String get petalAnimationEnabledLabel => _resolve(
    zhCn: '已开启 · 首页轻柔飘落',
    zhTw: '已開啟 · 首頁輕柔飄落',
    en: 'On · drifting gently on Home',
    ja: 'オン · ホームでやさしく漂う',
    ko: '켜짐 · 홈에서 부드럽게 흩날림',
  );
  String get petalAnimationDisabledLabel => _resolve(
    zhCn: '已关闭 · 不播放任何动画',
    zhTw: '已關閉 · 不播放任何動畫',
    en: 'Off · no animation',
    ja: 'オフ · アニメーションなし',
    ko: '꺼짐 · 애니메이션 없음',
  );
  String get spaceNameTitle => _resolve(
    zhCn: '空间名称',
    zhTw: '空間名稱',
    en: 'Space name',
    ja: 'スペース名',
    ko: '공간 이름',
  );
  String get inviteStatusTitle => _resolve(
    zhCn: '邀请状态',
    zhTw: '邀請狀態',
    en: 'Invite status',
    ja: '招待状態',
    ko: '초대 상태',
  );
  String get inviteCodeCopied => _resolve(
    zhCn: '邀请码已复制',
    zhTw: '邀請碼已複製',
    en: 'Invite code copied',
    ja: '招待コードをコピーしました',
    ko: '초대 코드가 복사되었습니다',
  );
  String get inviteCodeEmptyError => _resolve(
    zhCn: '请输入邀请码',
    zhTw: '請輸入邀請碼',
    en: 'Please enter an invite code',
    ja: '招待コードを入力してください',
    ko: '초대 코드를 입력하세요',
  );
  String get inviteAlreadyPairedError => _resolve(
    zhCn: '你已经在配对空间中',
    zhTw: '你已經在配對空間中',
    en: 'You are already in a paired space',
    ja: '既にペアのスペースに参加しています',
    ko: '이미 페어 공간에 있습니다',
  );
  String get inviteAccepting => _resolve(
    zhCn: '正在加入...',
    zhTw: '正在加入...',
    en: 'Joining...',
    ja: '参加中...',
    ko: '참여 중...',
  );
  String get exitSpaceSection => _resolve(
    zhCn: '退出空间',
    zhTw: '退出空間',
    en: 'Exit space',
    ja: 'スペースを退出',
    ko: '공간 나가기',
  );
  String get exitSpaceButton => _resolve(
    zhCn: '退出双人空间',
    zhTw: '退出雙人空間',
    en: 'Exit couple space',
    ja: 'カップルスペースを退出',
    ko: '커플 공간 나가기',
  );
  String get exitSpaceWarningTitle => _resolve(
    zhCn: '退出双人空间',
    zhTw: '退出雙人空間',
    en: 'Exit couple space',
    ja: 'カップルスペースを退出',
    ko: '커플 공간 나가기',
  );
  String get exitSpaceWarningBody => _resolve(
    zhCn:
        '退出后，你们双方都会回到单人态。双人空间中的计划、随记、日历数据不会被删除，但双方都将无法继续查看或编辑。后续如重新组成空间，旧空间数据不会自动合并。',
    zhTw:
        '退出後，你們雙方都會回到單人態。雙人空間中的計畫、隨記、日曆資料不會被刪除，但雙方都將無法繼續檢視或編輯。後續如重新組成空間，舊空間資料不會自動合併。',
    en: 'After exiting, both of you will return to single mode. Plans, notes, and calendar data in this space will not be deleted, but neither of you will be able to view or edit them. If you form a new space later, old data will not be merged automatically.',
    ja: '退出後、お二人ともシングルモードに戻ります。このスペースのプラン、メモ、カレンダーデータは削除されませんが、閲覧・編集できなくなります。後で新しいスペースを作成しても、旧データは自動的に統合されません。',
    ko: '나가면 두 사람 모두 싱글 모드로 돌아갑니다. 이 공간의 계획, 메모, 캘린더 데이터는 삭제되지 않지만, 더 이상 볼 수 없고 편집할 수 없습니다. 나중에 새 공간을 만들어도 이전 데이터는 자동으로 병합되지 않습니다.',
  );
  String get exitSpaceConfirmTitle => _resolve(
    zhCn: '确认退出',
    zhTw: '確認退出',
    en: 'Confirm exit',
    ja: '退出を確認',
    ko: '나가기 확인',
  );
  String get exitSpaceConfirmBody => _resolve(
    zhCn: '确定要发起退出双人空间的请求吗？对方确认后，空间将关闭。',
    zhTw: '確定要發起退出雙人空間的請求嗎？對方確認後，空間將關閉。',
    en: 'Are you sure you want to request exiting the couple space? The space will close once your partner confirms.',
    ja: 'カップルスペースの退出リクエストを送信しますか？パートナーが確認すると、スペースは閉鎖されます。',
    ko: '커플 공간 나가기 요청을 보내시겠습니까? 상대방이 확인하면 공간이 닫힙니다.',
  );
  String get exitSpaceWaiting => _resolve(
    zhCn: '已发起退出请求，等待对方确认',
    zhTw: '已發起退出請求，等待對方確認',
    en: 'Exit requested. Waiting for partner to confirm.',
    ja: '退出リクエストを送信しました。パートナーの確認を待っています。',
    ko: '나가기 요청이 전송되었습니다. 상대방의 확인을 기다리는 중입니다.',
  );
  String get exitSpacePartnerRequest => _resolve(
    zhCn: '对方请求退出双人空间',
    zhTw: '對方請求退出雙人空間',
    en: 'Partner requests to exit the couple space',
    ja: 'パートナーがカップルスペースの退出をリクエストしました',
    ko: '상대방이 커플 공간 나가기를 요청했습니다',
  );
  String get exitSpaceApproveButton => _resolve(
    zhCn: '同意退出',
    zhTw: '同意退出',
    en: 'Approve exit',
    ja: '退出を承認',
    ko: '나가기 승인',
  );
  String get exitSpaceApproveConfirmTitle => _resolve(
    zhCn: '确认同意退出',
    zhTw: '確認同意退出',
    en: 'Confirm exit approval',
    ja: '退出承認の確認',
    ko: '나가기 승인 확인',
  );
  String get exitSpaceApproveConfirmBody => _resolve(
    zhCn: '同意后，双人空间将关闭，双方都将回到单人态。空间中的数据不会删除，但双方将无法继续查看或编辑。确定继续吗？',
    zhTw: '同意後，雙人空間將關閉，雙方都將回到單人態。空間中的資料不會刪除，但雙方將無法繼續檢視或編輯。確定繼續嗎？',
    en: 'Once approved, the couple space will close and both of you will return to single mode. Data will not be deleted, but neither of you can view or edit it. Continue?',
    ja: '承認後、カップルスペースは閉鎖され、お二人ともシングルモードに戻ります。データは削除されませんが、閲覧・編集できなくなります。続行しますか？',
    ko: '승인하면 커플 공간이 닫히고 두 사람 모두 싱글 모드로 돌아갑니다. 데이터는 삭제되지 않지만 볼 수 없고 편집할 수 없습니다. 계속하시겠습니까?',
  );
  String get exitSpaceSuccess => _resolve(
    zhCn: '已退出双人空间',
    zhTw: '已退出雙人空間',
    en: 'Exited the couple space',
    ja: 'カップルスペースを退出しました',
    ko: '커플 공간을 나갔습니다',
  );
  String get exitSpaceError => _resolve(
    zhCn: '操作失败，请稍后重试',
    zhTw: '操作失敗，請稍後重試',
    en: 'Operation failed. Please try again later.',
    ja: '操作に失敗しました。後でもう一度お試しください。',
    ko: '작업에 실패했습니다. 나중에 다시 시도하세요.',
  );
  String get exitSpaceStatusActive => _resolve(
    zhCn: '双人空间已开启',
    zhTw: '雙人空間已開啟',
    en: 'Couple space is active',
    ja: 'カップルスペースは有効です',
    ko: '커플 공간이 활성화되어 있습니다',
  );
  String spaceSharingWithPartner(String partnerName) => _resolve(
    zhCn: '与 $partnerName 共享中',
    zhTw: '與 $partnerName 共享中',
    en: 'Sharing with $partnerName',
    ja: '$partnerName と共有中',
    ko: '$partnerName과 공유 중',
  );
  String get exitSpaceReturnToSingleHint => _resolve(
    zhCn: '退出后双方回到单人态',
    zhTw: '退出後雙方回到單人態',
    en: 'Both return to single mode after exit',
    ja: '退出後、ふたりともシングルモードに戻ります',
    ko: '나가면 두 사람 모두 싱글 모드로 돌아갑니다',
  );
  String get sharedRulesTitle => _resolve(
    zhCn: '共享规则',
    zhTw: '共享規則',
    en: 'Shared rules',
    ja: '共有ルール',
    ko: '공유 규칙',
  );
  String get relationshipDateTitle => _resolve(
    zhCn: '关系起点',
    zhTw: '關係起點',
    en: 'Relationship date',
    ja: '交際開始日',
    ko: '교제 시작일',
  );
  String get cyclePrivacyTitle => _resolve(
    zhCn: '经期记录共享规则',
    zhTw: '經期記錄共享規則',
    en: 'Cycle sharing rule',
    ja: '生理記録の共有ルール',
    ko: '생리 기록 공유 규칙',
  );
  String get exportUnlinkTitle => _resolve(
    zhCn: '导出与解绑',
    zhTw: '匯出與解綁',
    en: 'Export and unlink',
    ja: 'エクスポートと解除',
    ko: '내보내기 및 연결 해제',
  );
  String get themeSystemLabel =>
      _resolve(zhCn: '跟随系统', zhTw: '跟隨系統', en: 'System', ja: 'システム', ko: '시스템');
  String get themeLightLabel =>
      _resolve(zhCn: '浅色', zhTw: '淺色', en: 'Light', ja: 'ライト', ko: '라이트');
  String get themeDarkLabel =>
      _resolve(zhCn: '深色', zhTw: '深色', en: 'Dark', ja: 'ダーク', ko: '다크');

  List<PlanItemCopy> get plans => isChinese
      ? const [
          PlanItemCopy(
            title: '把六月短途出门定下来',
            body: '先决定是去海边还是去山里，别拖到最后一周。',
            statusLabel: '待讨论',
            helperLabel: '还没定日期',
          ),
          PlanItemCopy(
            title: '给客厅换一盏更暖的落地灯',
            body: '想找一盏晚上看书时更舒服的灯。',
            statusLabel: '想法中',
            helperLabel: '生活计划',
          ),
          PlanItemCopy(
            title: '把七月那顿生日饭店先挑出来',
            body: '定下来以后就可以放进日历。',
            statusLabel: '准备安排',
            helperLabel: '可转入日历',
          ),
        ]
      : const [
          PlanItemCopy(
            title: 'Settle the short June getaway',
            body:
                'Pick sea or mountains before the last week sneaks up on you.',
            statusLabel: 'To discuss',
            helperLabel: 'No date yet',
          ),
          PlanItemCopy(
            title: 'Find a warmer floor lamp for the living room',
            body: 'Something that feels better when reading at night.',
            statusLabel: 'Idea',
            helperLabel: 'Home plan',
          ),
          PlanItemCopy(
            title: 'Pick the July birthday dinner place early',
            body: 'Once it is decided, it can move into calendar.',
            statusLabel: 'Ready to schedule',
            helperLabel: 'Can move to calendar',
          ),
        ];

  List<NoteItemCopy> get notes => isChinese
      ? const [
          NoteItemCopy(author: '阿澈', timeLabel: '刚刚', text: '到家啦，楼下买到了你喜欢的豆花。'),
          NoteItemCopy(
            author: '小满',
            timeLabel: '昨晚 21:18',
            text: '今天风有点大，回来的时候记得把外套拉好。',
          ),
          NoteItemCopy(
            author: '阿澈',
            timeLabel: '周日 17:40',
            text: '下次还想跟你去那家小店，汤底真的很暖。',
          ),
        ]
      : const [
          NoteItemCopy(
            author: 'Ache',
            timeLabel: 'Just now',
            text:
                'I am home. The tofu pudding place downstairs still had your favorite one.',
          ),
          NoteItemCopy(
            author: 'Xiaoman',
            timeLabel: 'Last night 9:18 PM',
            text: 'The wind was strong today. Zip your jacket on the way back.',
          ),
          NoteItemCopy(
            author: 'Ache',
            timeLabel: 'Sun 5:40 PM',
            text:
                'I still want to go back to that little place with you. The broth felt so warm.',
          ),
        ];

  String get spaceNameValue => _resolve(
    zhCn: '两个人的小屋',
    zhTw: '兩個人的小屋',
    en: 'Little Room for Two',
    ja: 'ふたりの小屋',
    ko: '두 사람의 작은 집',
  );
  String get inviteStatusValue => _resolve(
    zhCn: '邀请流程还没接真实账号，先保留结构位。',
    en: 'Invite flow is still local-only for now.',
  );
  String get sharedRulesValue => _resolve(
    zhCn: '日历和计划默认是共享的，随记默认只有作者自己能改。',
    en: 'Calendar and plans are shared by default. Notes are editable only by their author.',
  );
  String get relationshipDateValue =>
      _resolve(zhCn: '2025 年 10 月 5 日', en: 'October 5, 2025');
  String get calendarDetailsTitle =>
      _resolve(zhCn: '这一天有什么', en: 'What is on this day');
  String get calendarUpcomingTitle => _resolve(
    zhCn: '近期事项',
    zhTw: '近期事項',
    en: 'Coming up soon',
    ja: '近日の予定',
    ko: '다가오는 일정',
  );
  String get calendarRepeatYearlyLabel => _resolve(
    zhCn: '每年重复',
    zhTw: '每年重複',
    en: 'Repeats yearly',
    ja: '毎年繰り返し',
    ko: '매년 반복',
  );
  String get calendarRepeatOnceLabel => _resolve(
    zhCn: '单次安排',
    zhTw: '單次安排',
    en: 'One-time',
    ja: '一回限り',
    ko: '일회성',
  );
  String get calendarLegendTodayMarker => _resolve(
    zhCn: '今日',
    zhTw: '今日',
    en: 'Today',
    ja: '今日',
    ko: '오늘',
  );
  String get calendarLegendEntryMarker => _resolve(
    zhCn: '有记录',
    zhTw: '有記錄',
    en: 'Has entries',
    ja: '記録あり',
    ko: '기록 있음',
  );
  String get calendarLegendCycleMarker => _resolve(
    zhCn: '周期',
    zhTw: '週期',
    en: 'Cycle days',
    ja: 'サイクル',
    ko: '주기',
  );
  String get calendarTodayLabel =>
      _resolve(zhCn: '今天', zhTw: '今天', en: 'Today', ja: '今日', ko: '오늘');
  String get calendarTomorrowLabel =>
      _resolve(zhCn: '明天', zhTw: '明天', en: 'Tomorrow', ja: '明日', ko: '내일');

  String get calendarCollapseMonthLabel => _resolve(
    zhCn: '收起月历',
    zhTw: '收起月曆',
    en: 'Collapse calendar',
    ja: '月表示を閉じる',
    ko: '월 달력 접기',
  );
  String get calendarExpandMonthLabel => _resolve(
    zhCn: '展开月历',
    zhTw: '展開月曆',
    en: 'Expand calendar',
    ja: '月表示を開く',
    ko: '월 달력 펼치기',
  );

  String calendarTypeLabel(CalendarEntryType type) => switch (type) {
    CalendarEntryType.anniversary => _resolve(
      zhCn: '纪念日',
      zhTw: '紀念日',
      en: 'Anniversary',
      ja: '記念日',
      ko: '기념일',
    ),
    CalendarEntryType.datePlan => _resolve(
      zhCn: '约会',
      zhTw: '約會',
      en: 'Date',
      ja: 'デート',
      ko: '데이트',
    ),
    CalendarEntryType.reminder => _resolve(
      zhCn: '提醒',
      zhTw: '提醒',
      en: 'Reminder',
      ja: 'リマインダー',
      ko: '알림',
    ),
    CalendarEntryType.cycle => _resolve(
      zhCn: '经期',
      zhTw: '經期',
      en: 'Cycle',
      ja: '生理期間',
      ko: '생리 기간',
    ),
  };

  String calendarRepeatLabel(CalendarRepeatRule repeatRule) =>
      switch (repeatRule) {
        CalendarRepeatRule.none => calendarRepeatOnceLabel,
        CalendarRepeatRule.yearly => calendarRepeatYearlyLabel,
      };

  String calendarFilterLabel(CalendarFilter filter) => switch (filter) {
    CalendarFilter.all => _resolve(
      zhCn: '全部',
      zhTw: '全部',
      en: 'All',
      ja: 'すべて',
      ko: '전체',
    ),
    CalendarFilter.anniversary => _resolve(
      zhCn: '纪念日',
      zhTw: '紀念日',
      en: 'Anniversaries',
      ja: '記念日',
      ko: '기념일',
    ),
    CalendarFilter.datePlan => _resolve(
      zhCn: '约会',
      zhTw: '約會',
      en: 'Dates',
      ja: 'デート',
      ko: '데이트',
    ),
    CalendarFilter.reminder => _resolve(
      zhCn: '提醒',
      zhTw: '提醒',
      en: 'Reminders',
      ja: 'リマインダー',
      ko: '알림',
    ),
    CalendarFilter.cycle => _resolve(
      zhCn: '生理期',
      zhTw: '生理期',
      en: 'Cycle',
      ja: '生理期間',
      ko: '생리 기간',
    ),
  };

  // ── Calendar composer dialog ──────────────────────────────────────────

  String get fieldTypeLabel =>
      _resolve(zhCn: '类型', zhTw: '類型', en: 'Type', ja: '種類', ko: '종류');
  String get fieldTitleLabel =>
      _resolve(zhCn: '标题', zhTw: '標題', en: 'Title', ja: 'タイトル', ko: '제목');
  String get fieldDetailLabel => _resolve(
    zhCn: '补充说明',
    zhTw: '補充說明',
    en: 'Details',
    ja: '補足',
    ko: '추가 설명',
  );

  String get calendarCreateDialogTitle => _resolve(
    zhCn: '新建日历项',
    zhTw: '新建日曆項',
    en: 'Add to calendar',
    ja: 'カレンダーに追加',
    ko: '캘린더에 추가',
  );
  String get calendarTitleHint => _resolve(
    zhCn: '给这一天起个名字',
    zhTw: '給這一天起個名字',
    en: 'Name this day',
    ja: 'この日に名前をつける',
    ko: '이 날에 이름을 지어 주세요',
  );
  String get calendarDescriptionHint => _resolve(
    zhCn: '描述（可选）',
    zhTw: '描述（可選）',
    en: 'Description (optional)',
    ja: '説明（任意）',
    ko: '설명 (선택)',
  );
  String get calendarDateLabel =>
      _resolve(zhCn: '日期', zhTw: '日期', en: 'Date', ja: '日付', ko: '날짜');
  String get calendarTimeLabel =>
      _resolve(zhCn: '时间', zhTw: '時間', en: 'Time', ja: '時間', ko: '시간');
  String get calendarCreateButton =>
      _resolve(zhCn: '创建', zhTw: '建立', en: 'Create', ja: '作成', ko: '생성');
  String get calendarArrangeTogether => _resolve(
    zhCn: '安排共同',
    zhTw: '安排共同',
    en: 'Plan together',
    ja: '一緒に予定する',
    ko: '함께 일정 잡기',
  );
  String get calendarCreateReminderTooltip => _resolve(
    zhCn: '新建提醒',
    zhTw: '新增提醒',
    en: 'Add reminder',
    ja: 'リマインダーを追加',
    ko: '알림 추가',
  );
  String get calendarCreateFailedError => _resolve(
    zhCn: '创建失败，请重试',
    zhTw: '建立失敗，請重試',
    en: 'Failed to create. Please try again.',
    ja: '作成に失敗しました。もう一度お試しください。',
    ko: '생성에 실패했습니다. 다시 시도하세요.',
  );
  String get calendarTitleRequiredError => _resolve(
    zhCn: '请填写标题',
    zhTw: '請填寫標題',
    en: 'Title is required',
    ja: 'タイトルを入力してください',
    ko: '제목을 입력해 주세요',
  );
  String get calendarCreateNetworkError => _resolve(
    zhCn: '网络不太稳定，请检查网络后重试',
    zhTw: '網路不太穩定，請檢查網路後重試',
    en: 'Network issue. Check your connection and try again.',
    ja: 'ネットワークが不安定です。接続を確認して再試行してください。',
    ko: '네트워크가 불안정합니다. 연결을 확인한 뒤 다시 시도해 주세요.',
  );
  String get calendarCreateNoSpaceError => _resolve(
    zhCn: '还没有连接情侣空间，请先完成配对',
    zhTw: '尚未連接情侶空間，請先完成配對',
    en: 'No couple space yet. Complete pairing first.',
    ja: 'カップルスペースがありません。先にペアリングを完了してください。',
    ko: '커플 공간이 없습니다. 먼저 페어링을 완료해 주세요.',
  );
  String get calendarSessionExpiredError => _resolve(
    zhCn: '登录状态已过期，请重新登录',
    zhTw: '登入狀態已過期，請重新登入',
    en: 'Session expired. Please sign in again.',
    ja: 'セッションの有効期限が切れました。再度ログインしてください。',
    ko: '로그인 세션이 만료되었습니다. 다시 로그인해 주세요.',
  );
  String get cycleCreateDialogTitle => _resolve(
    zhCn: '记录经期',
    zhTw: '記錄經期',
    en: 'Record cycle',
    ja: '生理期間を記録',
    ko: '생리 기간 기록',
  );
  String get cycleEditDialogTitle => _resolve(
    zhCn: '编辑经期记录',
    zhTw: '編輯經期記錄',
    en: 'Edit cycle record',
    ja: '生理期間の記録を編集',
    ko: '생리 기간 기록 편집',
  );
  String get cycleStartDateLabel => _resolve(
    zhCn: '开始日期',
    zhTw: '開始日期',
    en: 'Start date',
    ja: '開始日',
    ko: '시작일',
  );
  String get cycleEndDateLabel => _resolve(
    zhCn: '结束日期',
    zhTw: '結束日期',
    en: 'End date',
    ja: '終了日',
    ko: '종료일',
  );
  String get cycleEndDateUnsetLabel =>
      _resolve(zhCn: '未填写', zhTw: '未填寫', en: 'Not set', ja: '未設定', ko: '미설정');
  String get cycleNoteHint => _resolve(
    zhCn: '备注（可选）',
    zhTw: '備註（可選）',
    en: 'Note (optional)',
    ja: 'メモ（任意）',
    ko: '메모 (선택)',
  );
  String get cycleSaveButton =>
      _resolve(zhCn: '保存', zhTw: '儲存', en: 'Save', ja: '保存', ko: '저장');
  String get cycleCreateFailedError => _resolve(
    zhCn: '经期记录保存失败，请重试',
    zhTw: '經期記錄儲存失敗，請重試',
    en: 'Failed to save cycle record. Please try again.',
    ja: '生理期間の記録を保存できませんでした。もう一度お試しください。',
    ko: '생리 기간 기록을 저장하지 못했습니다. 다시 시도하세요.',
  );
  String get cycleDeleteConfirmTitle => _resolve(
    zhCn: '删除这条经期记录？',
    zhTw: '刪除這條經期記錄？',
    en: 'Delete this cycle record?',
    ja: 'この生理期間の記録を削除しますか？',
    ko: '이 생리 기간 기록을 삭제하시겠습니까?',
  );
  String get cycleDeleteConfirmBody => _resolve(
    zhCn: '删除后，这条经期记录将不再显示在日历中。',
    zhTw: '刪除後，這條經期記錄將不再顯示在日曆中。',
    en: 'Once deleted, this cycle record will no longer appear in the calendar.',
    ja: '削除すると、この記録はカレンダーに表示されなくなります。',
    ko: '삭제하면 이 기록은 캘린더에 더 이상 표시되지 않습니다.',
  );
  String get cycleDeleteFailedError => _resolve(
    zhCn: '经期记录删除失败，请重试',
    zhTw: '經期記錄刪除失敗，請重試',
    en: 'Failed to delete cycle record. Please try again.',
    ja: '生理期間の記録を削除できませんでした。もう一度お試しください。',
    ko: '생리 기간 기록을 삭제하지 못했습니다. 다시 시도하세요.',
  );
  String get cycleSharedLabel => _resolve(
    zhCn: '已共享给伴侣',
    zhTw: '已共享給伴侶',
    en: 'Shared with partner',
    ja: 'パートナーと共有中',
    ko: '파트너와 공유됨',
  );
  String get cyclePrivateLabel => _resolve(
    zhCn: '仅自己可见',
    zhTw: '僅自己可見',
    en: 'Only visible to you',
    ja: '自分だけに表示',
    ko: '나에게만 표시',
  );
  String get cyclePartnerRecordLabel => _resolve(
    zhCn: '伴侣的经期记录',
    zhTw: '伴侶的經期記錄',
    en: "Partner's cycle record",
    ja: 'パートナーの生理期間記録',
    ko: '파트너의 생리 기간 기록',
  );
  String get cycleDateRangeSeparator =>
      _resolve(zhCn: '至', zhTw: '至', en: 'to', ja: '〜', ko: '~');
  String get calendarNoEventsYet => _resolve(
    zhCn: '还没有日历事件',
    zhTw: '還沒有日曆事件',
    en: 'No calendar events yet',
    ja: 'カレンダーイベントはまだありません',
    ko: '캘린더 이벤트가 아직 없습니다',
  );
  String get calendarSelectedDayEmpty => _resolve(
    zhCn: '这一天暂无安排',
    zhTw: '這一天暫無安排',
    en: 'Nothing scheduled this day',
    ja: 'この日の予定はありません',
    ko: '이 날은 예정이 없습니다',
  );
  String get calendarNoAnniversaryOnDay => _resolve(
    zhCn: '这一天没有纪念日',
    zhTw: '這一天沒有紀念日',
    en: 'No anniversary on this day',
    ja: 'この日の記念日はありません',
    ko: '이 날에는 기념일이 없습니다',
  );
  String get calendarNextAnniversaryLabel => _resolve(
    zhCn: '下一个纪念日',
    zhTw: '下一個紀念日',
    en: 'Next anniversary',
    ja: '次の記念日',
    ko: '다음 기념일',
  );
  String get calendarViewNextAnniversary =>
      _resolve(zhCn: '查看', zhTw: '查看', en: 'View', ja: '表示', ko: '보기');
  String get calendarDeleteConfirmTitle => _resolve(
    zhCn: '删除这个事件？',
    zhTw: '刪除這個事件？',
    en: 'Delete this event?',
    ja: 'このイベントを削除しますか？',
    ko: '이 이벤트를 삭제하시겠습니까?',
  );
  String get calendarDeleteConfirmBody => _resolve(
    zhCn: '删除后，这个事件将不再显示在日历中。',
    zhTw: '刪除後，這個事件將不再顯示在日曆中。',
    en: 'Once deleted, this event will no longer appear in the calendar.',
    ja: '削除すると、このイベントはカレンダーに表示されなくなります。',
    ko: '삭제하면 이 이벤트는 캘린더에 더 이상 표시되지 않습니다.',
  );
  String get calendarDeleteButton =>
      _resolve(zhCn: '删除', zhTw: '刪除', en: 'Delete', ja: '削除', ko: '삭제');
  String get calendarDeleteFailedError => _resolve(
    zhCn: '删除失败，请重试',
    zhTw: '刪除失敗，請重試',
    en: 'Failed to delete. Please try again.',
    ja: '削除に失敗しました。もう一度お試しください。',
    ko: '삭제에 실패했습니다. 다시 시도하세요.',
  );
  String createdByLabel(String name) => _resolve(
    zhCn: '由 $name 创建',
    zhTw: '由 $name 建立',
    en: 'Created by $name',
    ja: '$name が作成',
    ko: '$name 생성',
  );

  List<DateTime> calendarVisibleDaysForMonth(DateTime displayMonth) {
    final monthStart = DateTime(displayMonth.year, displayMonth.month);
    var gridStart = monthStart.subtract(Duration(days: monthStart.weekday - 1));

    if (_sameDate(gridStart, monthStart)) {
      gridStart = gridStart.subtract(const Duration(days: 7));
    }

    var visible = List<DateTime>.generate(
      42,
      (index) => gridStart.add(Duration(days: index)),
    );
    // A trailing week that belongs entirely to the next month adds no
    // information, so drop it to keep the grid five rows where possible.
    while (visible.length > 35 &&
        visible
            .sublist(visible.length - 7)
            .every((day) => day.month != monthStart.month)) {
      visible = visible.sublist(0, visible.length - 7);
    }
    return visible;
  }

  String formatCalendarMonthYear(DateTime date) {
    return switch (language) {
      AppLanguage.zhCn || AppLanguage.zhTw => '${date.year} 年 ${date.month} 月',
      AppLanguage.en => '${_englishMonthNames[date.month - 1]} ${date.year}',
      AppLanguage.ja => '${date.year}年${date.month}月',
      AppLanguage.ko => '${date.year}년 ${date.month}월',
    };
  }

  String formatCalendarDate(
    DateTime date, {
    bool includeWeekday = false,
    bool includeTime = false,
  }) {
    final buffer = StringBuffer();

    switch (language) {
      case AppLanguage.zhCn || AppLanguage.zhTw:
        buffer.write('${date.month} 月 ${date.day} 日');
      case AppLanguage.en:
        buffer.write('${_englishMonthNames[date.month - 1]} ${date.day}');
      case AppLanguage.ja:
        buffer.write('${date.month}月${date.day}日');
      case AppLanguage.ko:
        buffer.write('${date.month}월 ${date.day}일');
    }

    if (includeWeekday) {
      buffer.write(' · ${calendarWeekdayLabel(date.weekday)}');
    }

    if (includeTime) {
      buffer.write(isChinese ? ' ' : ', ');
      buffer.write(_formatTime(date));
    }

    return buffer.toString();
  }

  String calendarWeekdayLabel(int weekday) => switch (language) {
    AppLanguage.zhCn || AppLanguage.zhTw => _chineseWeekdayNames[weekday - 1],
    AppLanguage.en => _englishWeekdayNames[weekday - 1],
    AppLanguage.ja => _japaneseWeekdayNames[weekday - 1],
    AppLanguage.ko => _koreanWeekdayNames[weekday - 1],
  };

  String formatCountdownLabel(DateTime target, DateTime reference) {
    final difference = DateTime(target.year, target.month, target.day)
        .difference(DateTime(reference.year, reference.month, reference.day))
        .inDays;

    if (difference <= 0) {
      return calendarTodayLabel;
    }

    if (difference == 1) {
      return calendarTomorrowLabel;
    }

    return switch (language) {
      AppLanguage.zhCn => '$difference 天后',
      AppLanguage.zhTw => '$difference 天後',
      AppLanguage.en => 'In $difference days',
      AppLanguage.ja => '$difference日後',
      AppLanguage.ko => '$difference일 후',
    };
  }

  bool _sameDate(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  String _formatTime(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static const List<String> _englishMonthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _englishWeekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _chineseWeekdayNames = [
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  static const List<String> _japaneseWeekdayNames = [
    '月曜日',
    '火曜日',
    '水曜日',
    '木曜日',
    '金曜日',
    '土曜日',
    '日曜日',
  ];

  static const List<String> _koreanWeekdayNames = [
    '월요일',
    '화요일',
    '수요일',
    '목요일',
    '금요일',
    '토요일',
    '일요일',
  ];
}

class CalendarEntryOccurrence {
  const CalendarEntryOccurrence({
    required this.entry,
    required this.occurrence,
  });

  final CalendarEntryData entry;
  final DateTime occurrence;

  bool get showsTime => occurrence.hour != 0 || occurrence.minute != 0;
}

class PlanItemCopy {
  const PlanItemCopy({
    required this.title,
    required this.body,
    required this.statusLabel,
    required this.helperLabel,
  });

  final String title;
  final String body;
  final String statusLabel;
  final String helperLabel;
}

class NoteItemCopy {
  const NoteItemCopy({
    required this.author,
    required this.timeLabel,
    required this.text,
    this.imagePaths = const [],
  });

  final String author;
  final String timeLabel;
  final String text;
  final List<String> imagePaths;
}

enum CalendarEntryType { anniversary, datePlan, reminder, cycle }

enum CalendarRepeatRule { none, yearly }

enum CalendarFilter { all, anniversary, datePlan, reminder, cycle }

class CalendarEntryData {
  const CalendarEntryData({
    required this.id,
    required this.type,
    required this.title,
    required this.description,
    required this.startsAt,
    required this.repeatRule,
  });

  final String id;
  final CalendarEntryType type;
  final String title;
  final String description;
  final DateTime startsAt;
  final CalendarRepeatRule repeatRule;

  bool occursOn(DateTime day) {
    if (repeatRule == CalendarRepeatRule.yearly) {
      return day.month == startsAt.month && day.day == startsAt.day;
    }

    return day.year == startsAt.year &&
        day.month == startsAt.month &&
        day.day == startsAt.day;
  }

  DateTime? nextOccurrenceFrom(DateTime reference) {
    if (repeatRule == CalendarRepeatRule.none) {
      return startsAt.isBefore(reference) ? null : startsAt;
    }

    final referenceDate = DateTime(
      reference.year,
      reference.month,
      reference.day,
    );
    final thisYear = DateTime(
      reference.year,
      startsAt.month,
      startsAt.day,
      startsAt.hour,
      startsAt.minute,
    );

    if (!thisYear.isBefore(referenceDate)) {
      return thisYear;
    }

    return DateTime(
      reference.year + 1,
      startsAt.month,
      startsAt.day,
      startsAt.hour,
      startsAt.minute,
    );
  }
}
