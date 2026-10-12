import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../../explore/presentation/explore_screen.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../listings/providers/items_providers.dart';
import '../../verification/presentation/verification_banner.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final university = ref.watch(currentProfileProvider).value?.universityName;
    final feed = ref.watch(homeFeedProvider);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        actions: const [NotificationBell(), SizedBox(width: 8)],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('BorrowSafe'),
            if (university != null)
              Text(
                university,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(homeFeedProvider.future),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: _SearchBarButton(
                  onTap: () {
                    ref.read(exploreFocusRequestProvider.notifier).request();
                    context.go('/explore');
                  },
                ),
              ),
            ),
            const SliverToBoxAdapter(child: _CategoryChips()),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: VerificationBanner(),
              ),
            ),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  'Recently available',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            ...feed.when(
              loading: () => [
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: LoadingView(),
                ),
              ],
              error: (e, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(homeFeedProvider),
                  ),
                ),
              ],
              data: (items) => items.isEmpty
                  ? [
                      const SliverToBoxAdapter(
                        child: EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'No items here yet',
                          message:
                              'Be the first to lend something to your campus!',
                        ),
                      ),
                    ]
                  : [
                      SliverList.separated(
                        itemCount: items.length,
                        itemBuilder: (_, i) => ItemTile(item: items[i]),
                        separatorBuilder: (_, _) =>
                            const Divider(indent: 16, endIndent: 16),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchBarButton extends StatelessWidget {
  const _SearchBarButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceGrey,
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: AppColors.textSecondary),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'What would you like to borrow?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChips extends ConsumerWidget {
  const _CategoryChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final selected = ref.watch(homeCategoryProvider);
    final notifier = ref.read(homeCategoryProvider.notifier);

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: selected == null,
            onSelected: (_) => notifier.select(null),
          ),
          for (final c in categories) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(c.name),
              selected: selected == c.id,
              onSelected: (_) =>
                  notifier.select(selected == c.id ? null : c.id),
            ),
          ],
        ],
      ),
    );
  }
}
