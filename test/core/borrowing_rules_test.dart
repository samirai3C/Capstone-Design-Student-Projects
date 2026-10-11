import 'package:borrowsafe/core/utils/formatters.dart';
import 'package:borrowsafe/shared/models/borrowing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  const lender = 'owner-1';
  const borrower = 'user-1';

  test('pending: lender accepts/declines, borrower can cancel', () {
    final b = testBorrowing();
    expect(b.actionsFor(lender), [
      BorrowingAction.accept,
      BorrowingAction.decline,
    ]);
    expect(b.actionsFor(borrower), [BorrowingAction.cancel]);
    expect(b.needsActionFrom(lender), isTrue);
    expect(b.needsActionFrom(borrower), isFalse);
  });

  test(
    'approved paid borrowing with deposit: payment, deposit, handover, cancel',
    () {
      final b = testBorrowing(status: BorrowingStatus.approved);
      expect(b.actionsFor(borrower), [
        BorrowingAction.confirmPayment,
        BorrowingAction.confirmDeposit,
        BorrowingAction.confirmHandover,
        BorrowingAction.cancel,
      ]);
    },
  );

  test('free borrowing without deposit only needs handover', () {
    final b = testBorrowing(
      status: BorrowingStatus.approved,
      pricePerDay: 0,
      deposit: 0,
    );
    expect(b.actionsFor(lender), [
      BorrowingAction.confirmHandover,
      BorrowingAction.cancel,
    ]);
    expect(b.steps.map((s) => s.title), ['Item handover', 'Item return']);
  });

  test(
    'cannot cancel once anyone confirmed the handover; confirmed side waits',
    () {
      final b = testBorrowing(
        status: BorrowingStatus.approved,
        pricePerDay: 0,
        deposit: 0,
        lenderHandoverAt: DateTime.now(),
      );
      expect(b.actionsFor(lender), isEmpty);
      expect(b.actionsFor(borrower), [BorrowingAction.confirmHandover]);
    },
  );

  test('borrowed: return; returned: deposit return', () {
    final borrowed = testBorrowing(
      status: BorrowingStatus.borrowed,
      pricePerDay: 0,
      deposit: 0,
    );
    expect(borrowed.actionsFor(borrower), [BorrowingAction.confirmReturn]);
    final returned = testBorrowing(
      status: BorrowingStatus.returned,
      pricePerDay: 0,
    );
    expect(returned.actionsFor(lender), [BorrowingAction.confirmDepositReturn]);
    expect(
      testBorrowing(status: BorrowingStatus.completed).actionsFor(lender),
      isEmpty,
    );
  });

  test('checklist covers fee, deposit, handover, return, deposit return', () {
    final b = testBorrowing(status: BorrowingStatus.approved);
    expect(b.steps.map((s) => s.title), [
      'Borrowing fee ₩15,000',
      'Deposit ₩20,000 at pickup',
      'Item handover',
      'Item return',
      'Deposit returned',
    ]);
    expect(b.totalDue, 35000);
  });

  test('overdue only when borrowed past the return date', () {
    final today = kstToday();
    final late = testBorrowing(
      status: BorrowingStatus.borrowed,
      end: today.subtract(const Duration(days: 1)),
    );
    expect(late.isOverdue(today), isTrue);
    expect(
      testBorrowing(status: BorrowingStatus.borrowed).isOverdue(today),
      isFalse,
    );
  });
}
