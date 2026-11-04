// End-to-end test of the real app against the LOCAL Supabase stack.
// Runs on the iOS simulator, the Android emulator (and any device):
//
//   tool/e2e.sh <device-id>        (resets demo data first)
//
// Flow: log in as Student B -> browse -> search -> item details ->
// borrow request with calendar dates -> chat message -> My Borrowing
// -> log out.
import 'package:borrowsafe/core/utils/formatters.dart';
import 'package:borrowsafe/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps frames until [finder] matches (real network calls take time).
  Future<void> pumpUntil(
    WidgetTester tester,
    Finder finder, {
    int seconds = 20,
  }) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (finder.evaluate().isNotEmpty) return;
    }
    throw TestFailure('Timed out waiting for $finder');
  }

  Future<void> tapAndWait(
    WidgetTester tester,
    Finder finder,
    Finder waitFor,
  ) async {
    await pumpUntil(tester, finder);
    await tester.ensureVisible(finder.first);
    await tester.tap(finder.first);
    await pumpUntil(tester, waitFor);
  }

  testWidgets('student borrows an item, chats with the lender and logs out', (
    tester,
  ) async {
    await app.main();
    // Start from the login screen even if a previous session was left on the device.
    final loginButton = find.text('Log in');
    final navBar = find.byType(NavigationBar);
    final startDeadline = DateTime.now().add(const Duration(seconds: 30));
    while (loginButton.evaluate().isEmpty &&
        navBar.evaluate().isEmpty &&
        DateTime.now().isBefore(startDeadline)) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    if (loginButton.evaluate().isEmpty && navBar.evaluate().isNotEmpty) {
      await tapAndWait(tester, find.text('My Page'), find.text('My Borrowing'));
      await tester.dragUntilVisible(
        find.text('Log out'),
        find.byType(ListView).first,
        const Offset(0, -300),
      );
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Log out'));
    }
    await pumpUntil(tester, loginButton);

    // Log in
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'seoyeon@borrowsafe.demo',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'BorrowSafe123!',
    );
    await tapAndWait(
      tester,
      find.text('Log in'),
      find.text('Recently available'),
    );
    await pumpUntil(tester, find.text('Canon EOS 200D Camera'));

    // Explore search (opened from the Home search bar)
    await tapAndWait(
      tester,
      find.text('What would you like to borrow?'),
      find.byKey(const Key('explore-search')),
    );
    await tester.enterText(find.byKey(const Key('explore-search')), 'camera');
    await pumpUntil(tester, find.text('1 item'));

    // Item details -> request form
    await tapAndWait(
      tester,
      find.text('Canon EOS 200D Camera'),
      find.byKey(const Key('request-to-borrow')),
    );
    await tapAndWait(
      tester,
      find.byKey(const Key('request-to-borrow')),
      find.textContaining('Choose your dates'),
    );

    // Pick 3 free days after the seeded reservation (+3..+6 days).
    final today = kstToday();
    final start = today.add(const Duration(days: 8));
    final end = today.add(const Duration(days: 10));
    if (start.month != today.month) {
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
    }
    Finder dayCell(DateTime d) =>
        d.day < 15 ? find.text('${d.day}').first : find.text('${d.day}').last;
    await tester.ensureVisible(dayCell(start));
    await tester.pumpAndSettle();
    await tester.tap(dayCell(start));
    await tester.pumpAndSettle();
    if (end.month != start.month) {
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
    }
    await tester.tap(dayCell(end));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Total due at pickup'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    expect(
      find.textContaining('3 days'),
      findsOneWidget,
      reason: 'range not selected',
    );
    expect(
      find.text('₩35,000'),
      findsOneWidget,
    ); // ₩5,000 x 3 days + ₩20,000 deposit

    await tester.enterText(
      find.byKey(const Key('request-message')),
      'Requesting from the e2e test',
    );
    await tapAndWait(
      tester,
      find.byKey(const Key('send-request')),
      find.text('Request sent!'),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.pageBack(); // item details -> Explore
    await tester.pumpAndSettle();
    await tester.pageBack(); // Explore -> Home
    await tester.pumpAndSettle();

    // Lost & Found: Seoyeon found AirPods; Minjun's claim waits for her.
    await tapAndWait(
      tester,
      find.text('Lost & Found'),
      find.text('Student ID card (Minjun Kim)'),
    );
    await tapAndWait(
      tester,
      find.text('Found').first,
      find.text('Black AirPods Pro case'),
    );
    await tapAndWait(
      tester,
      find.text('Black AirPods Pro case'),
      find.textContaining(
        'Small X-shaped scratch on the lid',
        findRichText: true,
      ),
    );
    await tester.dragUntilVisible(
      find.widgetWithText(FilledButton, 'Accept'),
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    await tapAndWait(
      tester,
      find.widgetWithText(FilledButton, 'Accept'),
      find.byKey(const Key('chat-input')),
    );
    expect(find.text('Your post'), findsOneWidget);
    await tester.pageBack(); // chat -> post
    await tester.pumpAndSettle();
    await tester.pageBack(); // post -> Lost & Found
    await tester.pumpAndSettle();

    // Chat with the lender
    await tapAndWait(
      tester,
      find.text('Chats'),
      find.textContaining('Canon EOS 200D Camera'),
    );
    await tapAndWait(
      tester,
      find.textContaining('Canon EOS 200D Camera'),
      find.byKey(const Key('chat-input')),
    );
    final message =
        'Hello from the e2e test ${DateTime.now().millisecondsSinceEpoch}';
    await tester.enterText(find.byKey(const Key('chat-input')), message);
    await tester.pump();
    await tapAndWait(
      tester,
      find.byTooltip('Send'),
      find.text(message),
    ); // arrives via Realtime
    await tester.pageBack();
    await tester.pumpAndSettle();

    // The request appears in My Borrowing -> Pending
    await tapAndWait(tester, find.text('My Page'), find.text('My Borrowing'));
    await tapAndWait(
      tester,
      find.text('My Borrowing'),
      find.textContaining('Pending'),
    );
    await pumpUntil(tester, find.text('Canon EOS 200D Camera'));
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Log out
    await tester.dragUntilVisible(
      find.text('Log out'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Log out'));
    await pumpUntil(tester, find.text('Log in'));
  });
}
