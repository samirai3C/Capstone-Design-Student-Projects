import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/borrowing.dart';
import '../../auth/providers/auth_providers.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../providers/borrowing_providers.dart';
import 'widgets/borrowing_widgets.dart';

typedef _Tab = ({String label, bool Function(Borrowing) include});

/// Shared tabbed list for My Borrowing and My Lending.
class _BorrowingTabsScreen extends ConsumerWidget {
  const _BorrowingTabsScreen({
    required this.title,
    required this.provider,
    required this.tabs,
    required this.emptyText,
    this.initialTab = 0,
    this.cardFooter,
  });

  final String title;
  final FutureProvider<List<Borrowing>> provider;
  final List<_Tab> tabs;
  final String emptyText;
  final int initialTab;
  final Widget? Function(Borrowing)? cardFooter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider).value ?? '';
    final data = ref.watch(provider);
    final all = data.value ?? const <Borrowing>[];

    return DefaultTabController(
      length: tabs.length,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            dividerHeight: 0,
            labelColor: AppColors.onPrimary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorSize: TabBarIndicatorSize.tab,
            // Selected tab: pastel-orange pill with navy text (8.0:1).
            indicator: const ShapeDecoration(
              color: AppColors.primary,
              shape: StadiumBorder(),
            ),
            tabs: [
              for (final t in tabs)
                Tab(
                  child: Builder(
                    builder: (_) {
                      final n = all.where(t.include).length;
                      return Text(n == 0 ? t.label : '${t.label} $n');
                    },
                  ),
                ),
            ],
          ),
        ),
        body: data.when(
          loading: () => const LoadingView(),
          error: (e, _) =>
              ErrorView(error: e, onRetry: () => ref.invalidate(provider)),
          data: (list) => TabBarView(
            children: [
              for (final t in tabs)
                RefreshIndicator(
                  onRefresh: () => ref.refresh(provider.future),
                  child: Builder(
                    builder: (_) {
                      final items = list.where(t.include).toList();
                      if (items.isEmpty) {
                        return ListView(
                          children: [
                            EmptyState(
                              icon: Icons.inbox_rounded,
                              title: 'Nothing here yet',
                              message: emptyText,
                            ),
                          ],
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => BorrowingCard(
                          borrowing: items[i],
                          userId: userId,
                          footer: cardFooter?.call(items[i]),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _is(Borrowing b, Set<BorrowingStatus> s) => s.contains(b.status);

class MyBorrowingScreen extends StatelessWidget {
  const MyBorrowingScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) => _BorrowingTabsScreen(
    title: 'My Borrowing',
    provider: myBorrowingsProvider,
    initialTab: initialTab,
    emptyText: 'Items you request to borrow will appear here.',
    tabs: [
      (label: 'Pending', include: (b) => _is(b, {BorrowingStatus.pending})),
      (label: 'Approved', include: (b) => _is(b, {BorrowingStatus.approved})),
      (label: 'Borrowed', include: (b) => _is(b, {BorrowingStatus.borrowed})),
      (label: 'Returned', include: (b) => _is(b, {BorrowingStatus.returned})),
      (
        label: 'Completed',
        include: (b) => _is(b, {
          BorrowingStatus.completed,
          BorrowingStatus.declined,
          BorrowingStatus.cancelled,
        }),
      ),
    ],
  );
}

class MyLendingScreen extends StatelessWidget {
  const MyLendingScreen({super.key});

  @override
  Widget build(BuildContext context) => _BorrowingTabsScreen(
    title: 'My Lending',
    provider: myLendingsProvider,
    emptyText: 'Requests for your items will appear here.',
    cardFooter: (b) => b.status == BorrowingStatus.pending
        ? _RequestFooter(borrowing: b)
        : null,
    tabs: [
      (label: 'Requests', include: (b) => _is(b, {BorrowingStatus.pending})),
      (label: 'Approved', include: (b) => _is(b, {BorrowingStatus.approved})),
      (
        label: 'Currently Lent',
        include: (b) =>
            _is(b, {BorrowingStatus.borrowed, BorrowingStatus.returned}),
      ),
      (
        label: 'Completed',
        include: (b) => _is(b, {
          BorrowingStatus.completed,
          BorrowingStatus.declined,
          BorrowingStatus.cancelled,
        }),
      ),
    ],
  );
}

/// Incoming request details with Accept / Decline right on the card.
class _RequestFooter extends ConsumerWidget {
  const _RequestFooter({required this.borrowing});

  final Borrowing borrowing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = borrowing;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceGrey,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    UserAvatar(
                      name: b.borrower.fullName,
                      url: b.borrower.avatarUrl,
                      radius: 14,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        b.borrower.fullName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (b.borrower.isVerified) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(compact: true),
                    ],
                    const Spacer(),
                    const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: AppColors.warning,
                    ),
                    Text(
                      b.borrower.ratingCount == 0
                          ? 'New'
                          : b.borrower.ratingAvg.toStringAsFixed(1),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Fee ${b.isFree ? 'FREE' : formatWon(b.feeTotal)}'
                  '${b.hasDeposit ? ' · Deposit ${formatWon(b.depositAmount)}' : ''}',
                  style: const TextStyle(fontSize: 13),
                ),
                if (b.message != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '“${b.message}”',
                    style: const TextStyle(
                      fontStyle: FontStyle.italic,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: () => runBorrowingAction(
                    context,
                    ref,
                    b,
                    BorrowingAction.decline,
                    true,
                  ),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: () => runBorrowingAction(
                    context,
                    ref,
                    b,
                    BorrowingAction.accept,
                    true,
                  ),
                  child: const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
