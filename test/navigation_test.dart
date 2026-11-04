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
      for (final label in [
        'Home',
        'Lost & Found',
        'Lend',
        'Chats',
        'My Page',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Explore'), findsNothing);

      // The Home search bar opens Explore on top, with a back button.
      await tester.tap(find.text('What would you like to borrow?'));
      await tester.pumpAndSettle();
      expect(find.text('Explore'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.text('Lost & Found'));
      await tester.pumpAndSettle();
      expect(find.text('No lost items posted'), findsOneWidget);

      await tester.tap(find.text('Chats'));
      await tester.pumpAndSettle();
      expect(find.text('No conversations yet'), findsOneWidget);

      await tester.tap(find.text('My Page'));
      await tester.pumpAndSettle();
      expect(find.text('Minjun Kim'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Recently available'), findsOneWidget);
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
    // The listing form must not open (Home's empty state also says "Lend an item").
    expect(find.byKey(const Key('listing-submit')), findsNothing);

    await tester.tap(find.text('Verify now'));
    await tester.pumpAndSettle();
    expect(find.text('Student verification'), findsOneWidget);
    expect(find.text('Submit for review'), findsOneWidget);
  });

  testWidgets(
    'unverified student: Home empty-state "Lend an item" is also gated',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        FakeAuthRepository(
          userId: 'user-1',
          profile: testProfile(status: VerificationStatus.unverified),
        ),
      );
      expect(find.text('No items here yet'), findsOneWidget);
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Lend an item'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Lend an item'));
      await tester.pumpAndSettle();
      expect(find.text('Verified students only'), findsOneWidget);
      expect(find.byKey(const Key('listing-submit')), findsNothing);
    },
  );
}
