import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/item.dart';
import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/explore_filters.dart';
import '../data/items_repository.dart';

final itemsRepositoryProvider = Provider<ItemsRepository>(
  (ref) => ItemsRepository(ref.watch(supabaseClientProvider)),
);

final categoriesProvider = FutureProvider<List<Category>>(
  (ref) => ref.watch(itemsRepositoryProvider).fetchCategories(),
);

// ---------- Home ----------

/// Category chip selected on Home (null = All).
class HomeCategory extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? categoryId) => state = categoryId;
}

final homeCategoryProvider = NotifierProvider<HomeCategory, String?>(
  HomeCategory.new,
);

final homeFeedProvider = FutureProvider<List<Item>>((ref) {
  ref.watch(currentUserIdProvider); // reload after switching accounts
  return ref
      .watch(itemsRepositoryProvider)
      .fetchFeed(categoryId: ref.watch(homeCategoryProvider));
});

// ---------- Explore ----------

class ExploreFiltersNotifier extends Notifier<ExploreFilters> {
  @override
  ExploreFilters build() => const ExploreFilters();

  void update(ExploreFilters Function(ExploreFilters f) change) =>
      state = change(state);

  void reset() => state = ExploreFilters(query: state.query, sort: state.sort);
}

final exploreFiltersProvider =
    NotifierProvider<ExploreFiltersNotifier, ExploreFilters>(
      ExploreFiltersNotifier.new,
    );

final exploreResultsProvider = FutureProvider<List<Item>>((ref) {
  ref.watch(currentUserIdProvider);
  return ref
      .watch(itemsRepositoryProvider)
      .search(ref.watch(exploreFiltersProvider));
});

// ---------- Item details & my listings ----------

final itemDetailProvider = FutureProvider.family<Item?, String>(
  (ref, id) => ref.watch(itemsRepositoryProvider).fetchItem(id),
);

final myListingsProvider = FutureProvider<List<Item>>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(itemsRepositoryProvider).fetchMyListings(userId);
});

/// Refresh every list that shows items (after creating/editing/deleting).
void invalidateItemLists(WidgetRef ref) {
  ref.invalidate(homeFeedProvider);
  ref.invalidate(exploreResultsProvider);
  ref.invalidate(myListingsProvider);
  ref.invalidate(itemDetailProvider);
  ref.invalidate(favoriteItemsProvider);
}

// ---------- Favorites ----------

/// Ids of the user's saved items. Toggling updates the UI immediately and
/// rolls back if the server call fails.
class FavoriteIds extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final userId = ref.watch(currentUserIdProvider).value;
    if (userId == null) return {};
    return ref.watch(itemsRepositoryProvider).fetchFavoriteIds(userId);
  }

  Future<void> toggle(String itemId) async {
    final userId = ref.read(currentUserIdProvider).value;
    if (userId == null) return;
    final before = state.value ?? {};
    final makeFavorite = !before.contains(itemId);
    state = AsyncData(
      makeFavorite ? {...before, itemId} : ({...before}..remove(itemId)),
    );
    try {
      await ref
          .read(itemsRepositoryProvider)
          .setFavorite(userId, itemId, makeFavorite);
      ref.invalidate(favoriteItemsProvider);
    } catch (e) {
      state = AsyncData(before);
      rethrow;
    }
  }
}

final favoriteIdsProvider = AsyncNotifierProvider<FavoriteIds, Set<String>>(
  FavoriteIds.new,
);

final favoriteItemsProvider = FutureProvider<List<Item>>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(itemsRepositoryProvider).fetchFavoriteItems(userId);
});
