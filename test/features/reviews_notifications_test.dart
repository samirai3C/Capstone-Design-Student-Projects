import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/features/notifications/data/notifications_repository.dart';
import 'package:borrowsafe/shared/models/borrowing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    FakeNotificationsRepository? notifications,
    FakeReviewsRepository? reviews,
    FakeBorrowingsRepository? borrowings,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(
          FakeAuthRepository(userId: 'user-1', profile: testProfile()),
          notifications: notifications,
          reviews: reviews,
          borrowings: borrowings,
        ),
        child: const BorrowSafeApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'bell shows unread count; tapping a notification opens its target and marks it read',
    (tester) async {
      final notifications = FakeNotificationsRepository()
        ..items.addAll([
          AppNotification(
            id: 'n1',
            type: 'request_accepted',
            title: 'Request accepted!',
            body: 'Your request for Canon EOS Camera was accepted.',
            isRead: false,
            createdAt: DateTime.now(),
            borrowingId: 'b-1',
          ),
          AppNotification(
            id: 'n2',
            type: 'new_review',
            title: 'New review',
            body: 'Seoyeon gave you 5 stars.',
            isRead: true,
            createdAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ]);
      final borrowings = FakeBorrowingsRepository()
        ..borrowings.add(testBorrowing(status: BorrowingStatus.approved));
      await pump(tester, notifications: notifications, borrowings: borrowings);

      expect(find.byTooltip('Notifications (1 unread)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notification-bell')));
      await tester.pumpAndSettle();
      expect(find.text('Request accepted!'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);

      await tester.tap(find.text('Request accepted!'));
      await tester.pumpAndSettle();
      expect(notifications.readIds, ['n1']);
      expect(find.text('Borrowing details'), findsOneWidget);
    },
  );

  testWidgets('after completion the borrower can leave a review once', (
    tester,
  ) async {
    final reviews = FakeReviewsRepository();
    final borrowings = FakeBorrowingsRepository()
      ..borrowings.add(testBorrowing(status: BorrowingStatus.completed));
    await pump(tester, reviews: reviews, borrowings: borrowings);

    await tester.tap(find.text('My Page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Borrowing'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Completed 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Completed 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('leave-review')));
    await tester.pumpAndSettle();
    expect(find.text('Tap a star to rate'), findsOneWidget);
    await tester.tap(find.byKey(const Key('star-5')));
    await tester.enterText(
      find.byKey(const Key('review-comment')),
      'Great lender!',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('review-submit')));
    await tester.pumpAndSettle();

    expect(reviews.created.single.rating, 5);
    expect(reviews.created.single.revieweeId, 'owner-1');
    await tester.scrollUntilVisible(find.text('Your review'), 200);
    expect(find.text('Your review'), findsOneWidget);
    expect(find.byKey(const Key('leave-review')), findsNothing);
  });

  testWidgets('report form validates type and description', (tester) async {
    final borrowings = FakeBorrowingsRepository()
      ..borrowings.add(testBorrowing(status: BorrowingStatus.borrowed));
    await pump(tester, borrowings: borrowings);
    await tester.tap(find.text('My Page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Borrowing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrowed 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('report-borrowing')),
      200,
    );
    await tester.tap(find.byKey(const Key('report-borrowing')));
    await tester.pumpAndSettle();
    expect(find.textContaining('About: Canon EOS Camera'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a problem type'), findsWidgets);
    expect(find.text('Please describe the problem'), findsOneWidget);
  });
}
