import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/core/utils/validators.dart';
import 'package:borrowsafe/shared/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, FakeAuthRepository auth) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(auth),
        child: const BorrowSafeApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('validators', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('abc'), isNotNull);
      expect(Validators.email('a@ks.ac.kr'), isNull);
    });
    test('password needs 8+ characters', () {
      expect(Validators.password('short'), isNotNull);
      expect(Validators.password('longenough'), isNull);
    });
    test('student number', () {
      expect(Validators.studentNumber('12'), isNotNull);
      expect(Validators.studentNumber('2023 1234'), isNotNull);
      expect(Validators.studentNumber('20231234'), isNull);
    });
  });

  testWidgets('login validates the form before calling the server', (
    tester,
  ) async {
    final auth = FakeAuthRepository(profile: testProfile());
    await pumpApp(tester, auth);

    await tester.tap(find.text('Log in'));
    await tester.pump();
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(auth.signInCalls, isEmpty);
  });

  testWidgets('wrong password shows a friendly error', (tester) async {
    final auth = FakeAuthRepository(profile: testProfile())
      ..signInError = invalidCredentials;
    await pumpApp(tester, auth);

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'minjun@borrowsafe.demo',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'wrong-password',
    );
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "We couldn't log you in. Please check your email and password.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('successful login opens Home; logout returns to login', (
    tester,
  ) async {
    final auth = FakeAuthRepository(profile: testProfile());
    await pumpApp(tester, auth);

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'minjun@borrowsafe.demo',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'BorrowSafe123!',
    );
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('My Page'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Log out'), 200);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets(
    'sign up checks matching passwords, then creates an unverified account',
    (tester) async {
      final auth = FakeAuthRepository();
      await pumpApp(tester, auth);
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('signup-name')), 'Jiwoo Han');
      await tester.enterText(
        find.byKey(const Key('signup-email')),
        'jiwoo@ks.ac.kr',
      );
      await tester.enterText(
        find.byKey(const Key('signup-password')),
        'password123',
      );
      await tester.enterText(
        find.byKey(const Key('signup-confirm')),
        'different123',
      );
      await tester.ensureVisible(find.byKey(const Key('signup-submit')));
      await tester.tap(find.byKey(const Key('signup-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('signup-confirm')),
        'password123',
      );
      await tester.tap(find.byKey(const Key('signup-submit')));
      await tester.pumpAndSettle();

      // Kyungsung was pre-selected; the new account lands on Home, unverified.
      expect(auth.profile?.verificationStatus, VerificationStatus.unverified);
      expect(
        find.text('Verify your student status to borrow and lend.'),
        findsOneWidget,
      );
    },
  );
}
