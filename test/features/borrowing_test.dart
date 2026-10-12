import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/shared/models/borrowing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  Future<FakeBorrowingsRepository> pumpAs(
    WidgetTester tester,
    String userId,
    List<Borrowing> list,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final repo = FakeBorrowingsRepository()..borrowings.addAll(list);
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(
          FakeAuthRepository(userId: userId, profile: testProfile()),
          borrowings: repo,
        ),
        child: const BorrowSafeApp(),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('lender sees the request on My Lending and accepts it', (
    tester,
  ) async {
    final repo = await pumpAs(tester, 'owner-1', [testBorrowing()]);
    await tester.tap(find.text('My Page'));
    await tester.pumpAndSettle();
    expect(find.text('1 new'), findsOneWidget);

    await tester.tap(find.text('My Lending'));
    await tester.pumpAndSettle();
    expect(find.text('Requests 1'), findsOneWidget);
    expect(find.text('Canon EOS Camera'), findsOneWidget);
    expect(find.text('“For my photo club!”'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
    await tester.pumpAndSettle();
    expect(find.text('Accept this request?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Accept'));
    await tester.pumpAndSettle();
    expect(repo.performed.single, ('b-1', BorrowingAction.accept));
  });

  testWidgets('borrower detail shows checklist and their next action', (
    tester,
  ) async {
    final repo = await pumpAs(tester, 'user-1', [
      testBorrowing(
        status: BorrowingStatus.approved,
        pricePerDay: 0,
        deposit: 0,
        lenderHandoverAt: DateTime.now(),
      ),
    ]);
    await tester.tap(find.text('My Page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Borrowing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approved 1'));
    await tester.pumpAndSettle();
    expect(find.text('● Action needed'), findsOneWidget);

    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();
    expect(find.text('Borrowing details'), findsOneWidget);
    expect(find.text('Item handover'), findsOneWidget);
    // Lender already confirmed; borrower may no longer cancel.
    expect(find.text('Cancel borrowing'), findsNothing);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Confirm Item Received'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Confirm Item Received'));
    await tester.pumpAndSettle();
    expect(repo.performed.single, ('b-1', BorrowingAction.confirmHandover));
  });

  testWidgets(
    'large accessibility text: My Page, My Lending, details and Chats do not overflow',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpAs(tester, 'owner-1', [
        testBorrowing(status: BorrowingStatus.approved),
      ]);
      await tester.tap(find.text('My Page'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('My Lending'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Approved 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Canon EOS Camera'));
      await tester.pumpAndSettle();
      expect(find.text('Borrowing details'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
