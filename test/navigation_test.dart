import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/shared/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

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

  testWidgets('logged-out users are sent to the login screen', (tester) async {
    await pumpApp(tester, FakeAuthRepository());
    expect(find.text('Log in'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets(
    'bottom navigation shows all five destinations and every tab opens',
    (tester) async {
      await pumpApp(
        tester,
        FakeAuthRepository(userId: 'user-1', profile: testProfile()),
      );
      for (final label in ['Home', 'Explore', 'Lend', 'Chats', 'My Page']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      expect(find.text('Search and filter items'), findsOneWidget);

      await tester.tap(find.text('Chats'));
      await tester.pumpAndSettle();
      expect(find.text('Your conversations'), findsOneWidget);

      await tester.tap(find.text('My Page'));
      await tester.pumpAndSettle();
      expect(find.text('Minjun Kim'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Recently available items'), findsOneWidget);
    },
  );

  testWidgets(
    'verified student: Lend opens a full-screen form that can be closed',
    (tester) async {
      await pumpApp(
        tester,
        FakeAuthRepository(userId: 'user-1', profile: testProfile()),
      );

      await tester.tap(find.text('Lend'));
      await tester.pumpAndSettle();
      expect(find.text('Lend an item'), findsWidgets);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );

  testWidgets('unverified student: Lend explains verification instead', (
    tester,
  ) async {
    await pumpApp(
      tester,
      FakeAuthRepository(
        userId: 'user-1',
        profile: testProfile(status: VerificationStatus.unverified),
      ),
    );
    // Home shows the verification banner.
    expect(
      find.text('Verify your student status to borrow and lend.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Lend'));
    await tester.pumpAndSettle();
    expect(find.text('Verified students only'), findsOneWidget);
    expect(find.text('Lend an item'), findsNothing);

    await tester.tap(find.text('Verify now'));
    await tester.pumpAndSettle();
    expect(find.text('Student verification'), findsOneWidget);
    expect(find.text('Submit for review'), findsOneWidget);
  });
}
