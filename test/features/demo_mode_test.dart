import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/app/theme.dart';
import 'package:borrowsafe/core/config/env.dart';
import 'package:borrowsafe/features/auth/presentation/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  test('demo mode is off unless ENABLE_DEMO_MODE=true is passed', () {
    expect(Env.demoMode, isFalse);
  });

  testWidgets('normal app: login has no demo accounts or credentials', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(FakeAuthRepository()),
        child: const BorrowSafeApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
    for (final t in ['Student A', 'Student B', 'Student C', 'Admin']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    expect(find.textContaining('DEMO'), findsNothing);
    expect(find.textContaining('borrowsafe.demo'), findsNothing);
    expect(find.textContaining('BorrowSafe123!'), findsNothing);
  });

  testWidgets('demo mode: chips fill in a demo account', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(FakeAuthRepository()),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LoginScreen(showDemoAccounts: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DEMO MODE · demo accounts'), findsOneWidget);
    await tester.ensureVisible(find.text('Student B'));
    await tester.tap(find.text('Student B'));
    await tester.pump();
    final email = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('login-email')),
        matching: find.byType(TextField),
      ),
    );
    expect(email.controller!.text, 'seoyeon@borrowsafe.demo');
  });
}
