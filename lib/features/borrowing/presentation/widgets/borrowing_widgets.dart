import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/errors/friendly_error.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../shared/models/borrowing.dart';
import '../../../listings/presentation/widgets/item_widgets.dart';
import '../../../listings/providers/items_providers.dart';
import '../../providers/borrowing_providers.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.borrowing});

  final Borrowing borrowing;

  @override
  Widget build(BuildContext context) {
    final overdue = borrowing.isOverdue(kstToday());
    // (label, icon, background, foreground) – every pair is WCAG AA.
    final (label, icon, bg, fg) = overdue
        ? ('Overdue', Icons.error_rounded, AppColors.danger, Colors.white)
        : switch (borrowing.status) {
            BorrowingStatus.pending => (
              'Pending',
              Icons.hourglass_top_rounded,
              AppColors.primaryTint,
              AppColors.primaryInk,
            ),
            BorrowingStatus.approved => (
              'Approved',
              Icons.check_circle_rounded,
              AppColors.primary,
              AppColors.onPrimary,
            ),
            BorrowingStatus.borrowed => (
              'Borrowed',
              Icons.swap_horiz_rounded,
              AppColors.navy,
              Colors.white,
            ),
            BorrowingStatus.returned => (
              'Returned',
              Icons.assignment_return_rounded,
              AppColors.successTint,
              AppColors.success,
            ),
            BorrowingStatus.completed => (
              'Completed',
              Icons.done_all_rounded,
              AppColors.successTint,
              AppColors.success,
            ),
            BorrowingStatus.declined => (
              'Declined',
              Icons.block_rounded,
              AppColors.surfaceGrey,
              AppColors.textSecondary,
            ),
            BorrowingStatus.cancelled => (
              'Cancelled',
              Icons.cancel_rounded,
              AppColors.surfaceGrey,
              AppColors.textSecondary,
            ),
          };
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Card for My Borrowing / My Lending lists.
class BorrowingCard extends StatelessWidget {
  const BorrowingCard({
    super.key,
    required this.borrowing,
    required this.userId,
    this.footer,
  });

  final Borrowing borrowing;
  final String userId;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final b = borrowing;
    final lender = b.isLender(userId);
    final other = b.otherParty(userId);
    final needsAction = b.needsActionFrom(userId);

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/borrowings/${b.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox.square(
                      dimension: 84,
                      child: ItemImage(
                        path: b.item.coverPath,
                        categorySlug: b.item.categorySlug,
                        iconSize: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 4,
                          children: [
                            StatusChip(borrowing: b),
                            if (needsAction) ...[
                              const SizedBox(width: 6),
                              const Text(
                                '● Action needed',
                                style: TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          b.item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatDateRange(b.startDate, b.endDate)} · ${b.days} ${b.days == 1 ? 'day' : 'days'}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Text(
                          '${lender ? 'Borrower' : 'Lender'}: ${other.fullName}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    b.isFree ? 'FREE' : formatWon(b.feeTotal),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: b.isFree ? AppColors.free : AppColors.primaryInk,
                    ),
                  ),
                ],
              ),
              ?footer,
            ],
          ),
        ),
      ),
    );
  }
}

/// Wording for each action, depending on whether the user is the lender.
({String label, String title, String body, bool destructive}) actionText(
  BorrowingAction action,
  Borrowing b,
  bool lender,
) {
  final fee = formatWon(b.feeTotal);
  final deposit = formatWon(b.depositAmount);
  return switch (action) {
    BorrowingAction.accept => (
      label: 'Accept',
      title: 'Accept this request?',
      body:
          '${formatDateRange(b.startDate, b.endDate)} will be reserved for ${b.borrower.fullName}. '
          'Other overlapping requests will be declined automatically.',
      destructive: false,
    ),
    BorrowingAction.decline => (
      label: 'Decline',
      title: 'Decline this request?',
      body: '${b.borrower.fullName} will be notified.',
      destructive: true,
    ),
    BorrowingAction.cancel => (
      label: b.status == BorrowingStatus.pending
          ? 'Cancel request'
          : 'Cancel borrowing',
      title: 'Cancel?',
      body: 'The other student will be notified and the dates will be freed.',
      destructive: true,
    ),
    BorrowingAction.confirmHandover => (
      label: lender ? 'Confirm Item Given' : 'Confirm Item Received',
      title: lender ? 'Did you give the item?' : 'Did you receive the item?',
      body: 'When both of you confirm, the status becomes Borrowed.',
      destructive: false,
    ),
    BorrowingAction.confirmPayment => (
      label: lender ? 'I received the $fee fee' : 'I paid the $fee fee',
      title: lender ? 'Payment received?' : 'Payment made?',
      body:
          'Payment happens directly between you (${_method(b.paymentMethodDb)}). '
          'BorrowSafe only records the confirmation.',
      destructive: false,
    ),
    BorrowingAction.confirmDeposit => (
      label: lender
          ? 'I received the $deposit deposit'
          : 'I paid the $deposit deposit',
      title: 'Confirm deposit',
      body: 'The refundable deposit is given directly to the lender at pickup.',
      destructive: false,
    ),
    BorrowingAction.confirmReturn => (
      label: lender ? 'Confirm Item Returned' : 'Return Item',
      title: lender ? 'Did you get the item back?' : 'Did you return the item?',
      body: lender
          ? 'Check the item is in the same condition before confirming.'
          : 'The lender will be asked to confirm they received it.',
      destructive: false,
    ),
    BorrowingAction.confirmDepositReturn => (
      label: lender
          ? 'I returned the $deposit deposit'
          : 'I received my deposit back',
      title: 'Confirm deposit return',
      body: 'When both of you confirm, the borrowing is completed.',
      destructive: false,
    ),
  };
}

String _method(String db) => switch (db) {
  'bank_transfer' => 'bank transfer',
  'cash' => 'cash',
  'free' => 'free',
  _ => 'pay at handover',
};

/// Asks for confirmation, runs the action, refreshes lists and shows the result.
Future<void> runBorrowingAction(
  BuildContext context,
  WidgetRef ref,
  Borrowing b,
  BorrowingAction action,
  bool lender,
) async {
  final t = actionText(action, b, lender);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.title),
      content: Text(t.body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: t.destructive
              ? TextButton.styleFrom(foregroundColor: AppColors.danger)
              : null,
          child: Text(t.label),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await ref.read(borrowingsRepositoryProvider).perform(b.id, action);
    ref.invalidate(myBorrowingsProvider);
    ref.invalidate(myLendingsProvider);
    ref.invalidate(borrowingDetailProvider(b.id));
    ref.invalidate(itemDetailProvider(b.item.id));
    if (context.mounted) showSnack(context, 'Done.');
  } catch (e) {
    // Example: "These dates were already reserved by another approved request."
    if (context.mounted) showSnack(context, friendlyError(e));
    ref.invalidate(borrowingDetailProvider(b.id));
    ref.invalidate(myLendingsProvider);
  }
}
