import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/constants/campus.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../../explore/presentation/explore_screen.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../listings/providers/items_providers.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../verification/presentation/verification_banner.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _openSearch(BuildContext context, WidgetRef ref) {
    ref.read(exploreFocusRequestProvider.notifier).request();
    context.push('/explore');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    final firstName = profile?.fullName.trim().split(RegExp(r'\s+')).first;
    final feed = ref.watch(homeFeedProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(homeFeedProvider.future),
          child: CustomScrollView(
            slivers: [
              // ---------- Greeting header ----------
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              firstName == null ? 'Hi there' : 'Hi, $firstName',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 16,
                                  color: AppColors.primaryInk,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    profile?.universityName ?? 'Your campus',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                          boxShadow: AppTheme.softShadow,
                        ),
                        child: const NotificationBell(),
                      ),
                    ],
                  ),
                ),
              ),
              // ---------- Search ----------
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: _SearchBarButton(
                    onTap: () => _openSearch(context, ref),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: _CategoryChips()),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: VerificationBanner(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          'Recently available',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (feed.value?.isNotEmpty ?? false)
                        Text(
                          '${feed.value!.length} ${feed.value!.length == 1 ? 'item' : 'items'}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                    ],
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
                        SliverToBoxAdapter(
                          child: EmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: 'No items here yet',
                            message: 'Be the first to lend something to your campus!',
                            action: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(200, 52),
                              ),
                              // Same verification check as the Lend tab.
                              onPressed: () async {
                                if (await ensureVerified(context, ref) &&
                                    context.mounted) {
                                  context.push('/lend');
                                }
                              },
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Lend an item'),
                            ),
                          ),
                        ),
                      ]
                    : [ItemGrid(items: items)],
              ),
            ],
          ),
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
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: 'Search items',
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onTap,
                child: Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search_rounded, color: AppColors.navy),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'What would you like to borrow?',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Opens Explore, where all filters live.
        Material(
          color: AppColors.primary,
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: 'Search and filters',
            onPressed: onTap,
            iconSize: 24,
            padding: const EdgeInsets.all(14),
            icon: const Icon(Icons.tune_rounded, color: AppColors.onPrimary),
          ),
        ),
      ],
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

    Widget chip({
      required String label,
      required IconData icon,
      required bool isSelected,
      required VoidCallback onTap,
    }) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: Icon(
          icon,
          size: 18,
          color: isSelected ? AppColors.onPrimary : AppColors.navy,
        ),
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => onTap(),
      ),
    );

    return SizedBox(
      height: 60,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
        children: [
          chip(
            label: 'All',
            icon: Icons.apps_rounded,
            isSelected: selected == null,
            onTap: () => notifier.select(null),
          ),
          for (final c in categories)
            chip(
              label: c.name,
              icon: iconForCategory(c.slug),
              isSelected: selected == c.id,
              onTap: () => notifier.select(selected == c.id ? null : c.id),
            ),
        ],
      ),
    );
  }
}
