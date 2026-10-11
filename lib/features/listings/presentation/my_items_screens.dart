import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/common.dart';
import '../../../shared/models/item.dart';
import '../providers/items_providers.dart';
import 'widgets/item_widgets.dart';

/// A simple list of items backed by a provider (My Listings, Favorites).
class _ItemListScreen extends ConsumerWidget {
  const _ItemListScreen({
    required this.title,
    required this.provider,
    required this.empty,
    this.isOwnList = false,
  });

  final String title;
  final FutureProvider<List<Item>> provider;
  final Widget empty;
  final bool isOwnList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: items.when(
        loading: () => const LoadingView(),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(provider)),
        data: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(provider.future),
          child: list.isEmpty
              ? ListView(children: [empty])
              : ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) =>
                      const Divider(indent: 16, endIndent: 16),
                  itemBuilder: (_, i) => ItemTile(
                    item: list[i],
                    showFavorite: !isOwnList,
                    trailingStatus:
                        isOwnList && list[i].status == ItemStatus.paused
                        ? 'Paused (hidden)'
                        : null,
                  ),
                ),
        ),
      ),
    );
  }
}

class MyListingsScreen extends StatelessWidget {
  const MyListingsScreen({super.key});

  @override
  Widget build(BuildContext context) => _ItemListScreen(
    title: 'My Listings',
    provider: myListingsProvider,
    isOwnList: true,
    empty: EmptyState(
      icon: Icons.inventory_2_outlined,
      title: 'You have not listed anything yet',
      message: 'Lend something you are not using and help a classmate.',
      action: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
        onPressed: () => context.push('/lend'),
        child: const Text('Lend an item'),
      ),
    ),
  );
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) => _ItemListScreen(
    title: 'Favorites',
    provider: favoriteItemsProvider,
    empty: const EmptyState(
      icon: Icons.favorite_border_rounded,
      title: 'No favorites yet',
      message: 'Tap the heart on an item to save it here.',
    ),
  );
}
