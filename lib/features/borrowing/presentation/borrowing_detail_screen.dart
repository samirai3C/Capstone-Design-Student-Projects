import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/borrowing.dart';
import '../../auth/providers/auth_providers.dart';
import '../../chat/providers/chat_providers.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../reviews/presentation/review_widgets.dart';
import '../../reviews/providers/reviews_providers.dart';
import '../providers/borrowing_providers.dart';
import 'widgets/borrowing_widgets.dart';

class BorrowingDetailScreen extends ConsumerWidget {
  const BorrowingDetailScreen({super.key, required this.borrowingId});

  final String borrowingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(borrowingDetailProvider(borrowingId));
    final userId = ref.watch(currentUserIdProvider).value ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Borrowing details')),
      body: data.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(borrowingDetailProvider(borrowingId)),
        ),
        data: (b) => b == null
            ? const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Borrowing not found',
              )
            : RefreshIndicator(
                onRefresh: () =>
                    ref.refresh(borrowingDetailProvider(borrowingId).future),
                child: _DetailBody(b: b, userId: userId),
              ),
      ),
      bottomNavigationBar: switch (data) {
        AsyncData(value: final b?) => _ActionBar(b: b, userId: userId),
        _ => null,
      },
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.b, required this.userId});

  final Borrowing b;
  final String userId;

  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    try {
      final id = await ref.read(chatRepositoryProvider).openForBorrowing(b.id);
      if (context.mounted) context.push('/chats/$id');
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lender = b.isLender(userId);
    final other = b.otherParty(userId);
    final today = kstToday();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        // Item + progress
        _Card(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              InkWell(
                onTap: () => context.push('/items/${b.item.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox.square(
                          dimension: 72,
                          child: ItemImage(
                            path: b.item.coverPath,
                            categorySlug: b.item.categorySlug,
                            iconSize: 24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StatusChip(borrowing: b),
                            const SizedBox(height: 6),
                            Text(
                              b.item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16.5,
                              ),
                            ),
                            Text(
                              lender ? 'You are lending' : 'You are borrowing',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              _Timeline(b: b),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (b.isOverdue(today))
          _Notice(
            color: AppColors.danger,
            icon: Icons.warning_amber_rounded,
            text:
                'Return date was ${formatShortDate(b.endDate)}. '
                '${lender ? 'Contact the borrower.' : 'Please return the item as soon as possible.'}',
          ),
        // Other student
        _Card(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            onTap: () => context.push('/users/${other.id}'),
            leading: UserAvatar(name: other.fullName, url: other.avatarUrl),
            title: Row(
              children: [
                Flexible(
                  child: Text(other.fullName, overflow: TextOverflow.ellipsis),
                ),
                if (other.isVerified) ...[
                  const SizedBox(width: 4),
                  const VerifiedBadge(compact: true),
                ],
              ],
            ),
            subtitle: Text(lender ? 'Borrower' : 'Lender'),
            trailing: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => _openChat(context, ref),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: const Text('Chat'),
            ),
          ),
        ),

        // Summary
        _Section(
          title: 'Details',
          children: [
            _Row(
              'Dates',
              '${formatDateRange(b.startDate, b.endDate)} (${b.days} ${b.days == 1 ? 'day' : 'days'})',
            ),
            _Row('Return by', DateFormat('EEE, MMM d').format(b.endDate)),
            _Row(
              'Borrowing fee',
              b.isFree
                  ? 'FREE'
                  : '${formatWon(b.pricePerDay)} × ${b.days} = ${formatWon(b.feeTotal)}',
            ),
            _Row(
              'Refundable deposit',
              b.hasDeposit ? formatWon(b.depositAmount) : 'None',
            ),
            _Row('Total at pickup', formatWon(b.totalDue), bold: true),
            if (!b.isFree)
              _Row('Payment method', _paymentLabel(b.paymentMethodDb)),
          ],
        ),
        if (b.message != null)
          _Section(
            title: 'Message',
            children: [
              Text(
                '“${b.message}”',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ],
          ),

        // Confirmations
        if (b.status != BorrowingStatus.pending &&
            b.status != BorrowingStatus.declined)
          _Section(
            title: 'Confirmations',
            subtitle: 'Both students confirm each step. BorrowSafe never handles money.',
            children: [for (final s in b.steps) _StepTile(step: s)],
          ),
        if (b.status == BorrowingStatus.completed)
          _ReviewsSection(b: b, userId: userId),
        if (b.status != BorrowingStatus.pending)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              child: TextButton.icon(
                key: const Key('report-borrowing'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                ),
                onPressed: () => context.push(
                  Uri(
                    path: '/report',
                    queryParameters: {
                      'borrowing': b.id,
                      'item': b.item.id,
                      'user': other.id,
                      'about': '${b.item.title} · ${other.fullName}',
                    },
                  ).toString(),
                ),
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Report a problem'),
              ),
            ),
          ),
      ],
    );
  }

  static String _paymentLabel(String db) => switch (db) {
    'bank_transfer' => 'Direct bank transfer',
    'cash' => 'Cash',
    'free' => 'Free',
    _ => 'Pay at handover',
  };
}

class _ActionBar extends ConsumerWidget {
  const _ActionBar({required this.b, required this.userId});

  final Borrowing b;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lender = b.isLender(userId);
    final actions = b.actionsFor(userId);
    if (b.status == BorrowingStatus.completed) {
      final reviews = ref.watch(borrowingReviewsProvider(b.id)).value;
      final reviewed = reviews?.any((r) => r.reviewerId == userId) ?? true;
      if (reviewed) return const SizedBox.shrink();
      return _BarFrame(
        child: FilledButton.icon(
          key: const Key('leave-review'),
          onPressed: () => showWriteReviewSheet(context, ref, b),
          icon: const Icon(Icons.star_rounded),
          label: Text('Review ${b.otherParty(userId).fullName}'),
        ),
      );
    }
    if (actions.isEmpty) return const SizedBox.shrink();

    final main = actions
        .where(
          (a) => a != BorrowingAction.cancel && a != BorrowingAction.decline,
        )
        .toList();
    final secondary = actions
        .where(
          (a) => a == BorrowingAction.cancel || a == BorrowingAction.decline,
        )
        .toList();

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (main.isNotEmpty)
                FilledButton(
                  onPressed: () =>
                      runBorrowingAction(context, ref, b, main.first, lender),
                  child: Text(actionText(main.first, b, lender).label),
                ),
              // Remaining confirmations side by side to keep the bar compact.
              if (main.length > 1) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final (i, a) in main.skip(1).indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                          ),
                          onPressed: () =>
                              runBorrowingAction(context, ref, b, a, lender),
                          // Wraps to two lines instead of shrinking the text.
                          child: Text(
                            actionText(a, b, lender).label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, height: 1.2),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              for (final a in secondary)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  onPressed: () =>
                      runBorrowingAction(context, ref, b, a, lender),
                  child: Text(actionText(a, b, lender).label),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarFrame extends StatelessWidget {
  const _BarFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: child,
      ),
    ),
  );
}

class _ReviewsSection extends ConsumerWidget {
  const _ReviewsSection({required this.b, required this.userId});

  final Borrowing b;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(borrowingReviewsProvider(b.id)).value ?? const [];
    return _Section(
      title: 'Reviews',
      children: reviews.isEmpty
          ? [
              const Text(
                'No reviews yet. Share how it went!',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ]
          : [
              for (final r in reviews)
                ReviewTile(
                  review: r,
                  label: r.reviewerId == userId
                      ? 'Your review'
                      : r.reviewerName,
                ),
            ],
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.b});

  final Borrowing b;

  @override
  Widget build(BuildContext context) {
    DateTime? both(DateTime? x, DateTime? y) =>
        (x == null || y == null) ? null : (x.isAfter(y) ? x : y);

    final List<(String, DateTime?)> steps = switch (b.status) {
      BorrowingStatus.declined => [
        ('Requested', b.createdAt),
        ('Declined', b.declinedAt),
      ],
      BorrowingStatus.cancelled => [
        ('Requested', b.createdAt),
        ('Cancelled', b.cancelledAt),
      ],
      _ => [
        ('Requested', b.createdAt),
        ('Accepted', b.approvedAt),
        ('Borrowed', both(b.lenderHandoverAt, b.borrowerHandoverAt)),
        ('Returned', both(b.lenderReturnAt, b.borrowerReturnAt)),
        ('Completed', b.completedAt),
      ],
    };

    Color colorFor(String label, DateTime? at) => at == null
        ? AppColors.border
        : (label == 'Declined' || label == 'Cancelled')
        ? AppColors.textSecondary
        : AppColors.primaryInk;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (label, at)) in steps.indexed)
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      // Connector lines on both sides of the step icon.
                      Expanded(
                        child: Container(
                          height: 2,
                          color: i == 0
                              ? Colors.transparent
                              : colorFor(label, at),
                        ),
                      ),
                      Icon(
                        at != null
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 22,
                        color: colorFor(label, at),
                      ),
                      Expanded(
                        child: Container(
                          height: 2,
                          color: i == steps.length - 1
                              ? Colors.transparent
                              : colorFor(steps[i + 1].$1, steps[i + 1].$2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    at == null ? '' : DateFormat('MMM d').format(at),
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step});

  final ConfirmationStep step;

  @override
  Widget build(BuildContext context) {
    Widget side(String label, DateTime? at) => Expanded(
      child: Row(
        children: [
          Icon(
            at != null ? Icons.check_circle_rounded : Icons.schedule_rounded,
            size: 16,
            color: at != null ? AppColors.success : AppColors.textSecondary,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              at != null
                  ? '$label ${DateFormat('MMM d').format(at)}'
                  : '$label?',
              style: TextStyle(
                fontSize: 12,
                color: at != null ? AppColors.text : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(step.title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Row(
            children: [
              side(step.borrowerLabel, step.borrowerAt),
              side(step.lenderLabel, step.lenderAt),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.subtitle});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

/// White rounded card used for each block of the details screen.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  // Material (not a decorated box) so ListTile ripples stay visible.
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: const BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.color, required this.icon, required this.text});

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
