import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/app/router.dart';
import 'package:borrowsafe/core/deep_links/auth_links.dart';
import 'package:borrowsafe/core/errors/friendly_error.dart';
import 'package:borrowsafe/features/auth/data/auth_repository.dart';
import 'package:borrowsafe/features/auth/presentation/auth_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/fakes.dart';

void main() {
  setUp(ResendCooldown.reset);

  group('friendly auth errors (no raw Supabase text)', () {
    String m(String message, {String? code, String? status}) =>
        friendlyAuthError(
          AuthException(message, code: code, statusCode: status),
        );

    test('wrong password', () {
      expect(
        m('Invalid login credentials', code: 'invalid_credentials'),
        "We couldn't log you in. Please check your email and password.",
      );
    });
    test('email not confirmed', () {
      expect(
        m('Email not confirmed', code: 'email_not_confirmed'),
        'Please verify your email before logging in.',
      );
    });
    test('duplicate email', () {
      expect(
        m('User already registered', code: 'user_already_exists'),
        'An account already exists with this email.',
      );
    });
    test('rate limit', () {
      expect(
        m(
          'email rate limit exceeded',
          code: 'over_email_send_rate_limit',
          status: '429',
        ),
        'Too many emails were sent. Please wait a minute and try again.',
      );
    });
    test('expired link', () {
      expect(
        m('Email link is invalid or has expired', code: 'otp_expired'),
        'This link has expired or was already used. Please request a new one.',
      );
    });
    test('unknown errors never leak technical text', () {
      final msg = m(
        'AuthApiException(message: internal db error xyz, statusCode: 500)',
      );
      expect(msg, isNot(contains('AuthApiException')));
      expect(
        msg,
        'Something went wrong with your account request. Please try again.',
      );
    });
  });

  group('email link → route', () {
    test('verification link with PKCE code', () {
      expect(
        routeForAuthLink(Uri.parse('borrowsafe://auth-callback?code=abc')),
        '/auth-callback?code=abc',
      );
    });
    test('expired link with error in the fragment', () {
      final route = routeForAuthLink(
        Uri.parse(
          'borrowsafe://auth-callback#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired',
        ),
      );
      expect(route, startsWith('/auth-callback?'));
      expect(Uri.parse(route!).queryParameters['error_code'], 'otp_expired');
    });
    test('exact shape Supabase sends for a used link (trailing slash, query + fragment)', () {
      final route = routeForAuthLink(
        Uri.parse(
          'borrowsafe://auth-callback/?error=access_denied&error_code=otp_expired'
          '&error_description=Email+link+is+invalid+or+has+expired'
          '#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired',
        ),
      );
      expect(Uri.parse(route!).path, '/auth-callback');
      expect(Uri.parse(route).queryParameters['error_code'], 'otp_expired');
    });
    test('password reset link', () {
      expect(
        routeForAuthLink(Uri.parse('borrowsafe://reset-password?code=r1')),
        '/reset-password?code=r1',
      );
    });
    test('other links are ignored', () {
      expect(
        routeForAuthLink(Uri.parse('https://example.com/auth-callback')),
        isNull,
      );
      expect(
        routeForAuthLink(Uri.parse('borrowsafe://something-else')),
        isNull,
      );
    });
    test('redirect URLs used in emails', () {
      expect(AuthLinks.emailVerified, 'borrowsafe://auth-callback');
      expect(AuthLinks.resetPassword, 'borrowsafe://reset-password');
    });
  });

  Future<FakeAuthRepository> pumpApp(
    WidgetTester tester, {
    FakeAuthRepository? auth,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final a = auth ?? FakeAuthRepository();
    await tester.pumpWidget(
      ProviderScope(overrides: fakeOverrides(a), child: const BorrowSafeApp()),
    );
    await tester.pumpAndSettle();
    return a;
  }

  void go(WidgetTester tester, String location) {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(BorrowSafeApp)),
    );
    container.read(routerProvider).go(location);
  }

  testWidgets(
    'after sign-up a large "Check your email" dialog appears, then Login',
    (tester) async {
      final auth = await pumpApp(
        tester,
        auth: FakeAuthRepository()..signUpResult = SignUpResult.confirmEmail,
      );
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('signup-name')), 'Hana Choi');
      await tester.enterText(
        find.byKey(const Key('signup-email')),
        'hana@ks.ac.kr',
      );
      await tester.enterText(
        find.byKey(const Key('signup-password')),
        'password123',
      );
      await tester.enterText(
        find.byKey(const Key('signup-confirm')),
        'password123',
      );
      await tester.ensureVisible(find.byKey(const Key('signup-submit')));
      await tester.tap(find.byKey(const Key('signup-submit')));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Check your email'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('check-email-address'))).data,
        'hana@ks.ac.kr',
      );
      expect(
        find.text('Open the email and confirm your account before logging in.'),
        findsOneWidget,
      );
      // Resend is on cooldown right after the sign-up email was sent.
      expect(find.textContaining('Resend email in'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('resend-email')))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('go-to-login')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(
        find.text('Forgot password?'),
        findsOneWidget,
      ); // on the login screen
      expect(auth.resendCalls, isEmpty);
    },
  );

  testWidgets('sign-up with an existing email shows a clear message', (
    tester,
  ) async {
    await pumpApp(
      tester,
      auth: FakeAuthRepository()..signUpResult = SignUpResult.alreadyRegistered,
    );
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('signup-name')), 'Hana Choi');
    await tester.enterText(
      find.byKey(const Key('signup-email')),
      'hana@ks.ac.kr',
    );
    await tester.enterText(
      find.byKey(const Key('signup-password')),
      'password123',
    );
    await tester.enterText(
      find.byKey(const Key('signup-confirm')),
      'password123',
    );
    await tester.ensureVisible(find.byKey(const Key('signup-submit')));
    await tester.tap(find.byKey(const Key('signup-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('An account already exists with this email.'),
      findsOneWidget,
    );
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('login before verifying shows "Email not verified" with resend', (
    tester,
  ) async {
    final auth = await pumpApp(
      tester,
      auth: FakeAuthRepository()
        ..signInError = const EmailNotConfirmedException('hana@ks.ac.kr'),
    );
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'hana@ks.ac.kr',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'password123',
    );
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Email not verified'), findsOneWidget);
    expect(
      find.text('Please verify your email before logging in.'),
      findsWidgets,
    );
    await tester.tap(find.byKey(const Key('resend-email')));
    await tester.pumpAndSettle();
    expect(auth.resendCalls, ['hana@ks.ac.kr']);
    expect(find.textContaining('Email sent again'), findsOneWidget);
    // Cooldown prevents spamming.
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('resend-email')))
          .onPressed,
      isNull,
    );
    final later = DateTime.now().add(const Duration(seconds: 61));
    ResendCooldown.now = () => later;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('resend-email')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('forgot password sends a reset link', (tester) async {
    final auth = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('forgot-password')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('forgot-email')),
      'hana@ks.ac.kr',
    );
    await tester.tap(find.byKey(const Key('send-reset')));
    await tester.pumpAndSettle();
    expect(auth.resetEmails, ['hana@ks.ac.kr']);
    expect(
      find.textContaining('we sent a link to reset your password'),
      findsOneWidget,
    );
  });

  testWidgets(
    'verification link opens "Email verified" and then Login with a notice',
    (tester) async {
      await pumpApp(tester);
      go(tester, '/auth-callback?code=abc');
      await tester.pumpAndSettle();
      expect(find.text('Email verified'), findsOneWidget);
      expect(
        find.text('Email verified successfully. You can now log in.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('verified-go-to-login')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('login-notice')), findsOneWidget);
      expect(
        find.text('Email verified successfully. You can now log in.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('expired verification link explains what to do (no crash)', (
    tester,
  ) async {
    await pumpApp(tester);
    go(tester, '/auth-callback?error=access_denied&error_code=otp_expired');
    await tester.pumpAndSettle();
    expect(find.text('Link not valid'), findsOneWidget);
    expect(
      find.text(
        'This link has expired or was already used. Please request a new one.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('password reset link → new password → back to login', (
    tester,
  ) async {
    final auth = await pumpApp(
      tester,
      auth: FakeAuthRepository(profile: testProfile()),
    );
    go(tester, '/reset-password?code=r1');
    await tester.pumpAndSettle();
    expect(auth.exchangedCodes, ['r1']);
    expect(find.text('Set a new password'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('new-password')),
      'newpassword1',
    );
    await tester.enterText(
      find.byKey(const Key('new-password-confirm')),
      'newpassword1',
    );
    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();
    expect(auth.updatedPasswords, ['newpassword1']);
    expect(
      find.text('Password updated. Log in with your new password.'),
      findsOneWidget,
    );
  });

  testWidgets('reset link opened on another device shows a clear message', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..exchangeError = const AuthException('invalid flow state');
    await pumpApp(tester, auth: auth);
    go(tester, '/reset-password?code=r1');
    await tester.pumpAndSettle();
    expect(find.text('Link not valid'), findsOneWidget);
    expect(find.textContaining('different device'), findsOneWidget);
  });

  group('device-independent password reset (token hash)', () {
    Future<void> fill(WidgetTester tester, String pw) async {
      await tester.enterText(find.byKey(const Key('new-password')), pw);
      await tester.enterText(find.byKey(const Key('new-password-confirm')), pw);
      await tester.tap(find.text('Save new password'));
      await tester.pumpAndSettle();
    }

    testWidgets('opening the link does not use the token; saving does', (
      tester,
    ) async {
      final auth = await pumpApp(tester);
      go(tester, '/reset-password?token_hash=th-1&type=recovery');
      await tester.pumpAndSettle();
      expect(find.text('Set a new password'), findsWidgets);
      // A link preview or scanner that only opens the page uses nothing.
      expect(auth.verifiedTokenHashes, isEmpty);

      await fill(tester, 'newpassword1');
      expect(auth.verifiedTokenHashes, ['th-1']);
      expect(auth.updatedPasswords, ['newpassword1']);
      expect(
        find.text('Password updated. Log in with your new password.'),
        findsOneWidget,
      );
    });

    testWidgets('expired or already-used link explains and offers a new link', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..verifyError = const AuthException(
          'Email link is invalid or has expired',
          code: 'otp_expired',
          statusCode: '403',
        );
      await pumpApp(tester, auth: auth);
      go(tester, '/reset-password?token_hash=old&type=recovery');
      await tester.pumpAndSettle();
      await fill(tester, 'newpassword1');

      expect(find.text('Link not valid'), findsOneWidget);
      expect(
        find.textContaining('only the newest reset email'),
        findsOneWidget,
      );
      expect(auth.updatedPasswords, isEmpty);

      await tester.tap(find.byKey(const Key('request-new-link')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('forgot-email')),
        'hana@ks.ac.kr',
      );
      await tester.tap(find.byKey(const Key('send-reset')));
      await tester.pumpAndSettle();
      expect(auth.resetEmails, ['hana@ks.ac.kr']);
    });

    testWidgets('incomplete link is rejected without calling Supabase', (
      tester,
    ) async {
      final auth = await pumpApp(tester);
      go(tester, '/reset-password?token_hash=&type=recovery');
      await tester.pumpAndSettle();
      expect(find.text('Link not valid'), findsOneWidget);
      expect(find.textContaining('incomplete'), findsOneWidget);
      expect(auth.verifiedTokenHashes, isEmpty);
    });

    testWidgets('opening a second link in the same tab starts fresh', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..verifyError = const AuthException('expired', code: 'otp_expired');
      await pumpApp(tester, auth: auth);
      go(tester, '/reset-password?token_hash=old&type=recovery');
      await tester.pumpAndSettle();
      await fill(tester, 'newpassword1');
      expect(find.text('Link not valid'), findsOneWidget);

      auth.verifyError = null;
      go(tester, '/reset-password?token_hash=new&type=recovery');
      await tester.pumpAndSettle();
      await fill(tester, 'newpassword1');
      expect(auth.verifiedTokenHashes, ['new']);
      expect(auth.updatedPasswords, ['newpassword1']);
    });

    test('mobile deep link with a token hash maps to the reset screen', () {
      final route = routeForAuthLink(
        Uri.parse('borrowsafe://reset-password?token_hash=abc&type=recovery'),
      );
      expect(Uri.parse(route!).path, '/reset-password');
      expect(Uri.parse(route).queryParameters['token_hash'], 'abc');
    });
  });
}
