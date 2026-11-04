import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/lost_found_repository.dart';

final lostFoundRepositoryProvider = Provider<LostFoundRepository>(
  (ref) => LostFoundRepository(ref.watch(supabaseClientProvider)),
);

/// Filters on the Lost & Found tab.
class LostFoundFilters {
  const LostFoundFilters({
    this.kind = LostFoundKind.lost,
    this.category,
    this.query = '',
  });

  final LostFoundKind kind;
  final LostFoundCategory? category;
  final String query;

  LostFoundFilters copyWith({
    LostFoundKind? kind,
    LostFoundCategory? Function()? category,
    String? query,
  }) => LostFoundFilters(
    kind: kind ?? this.kind,
    category: category != null ? category() : this.category,
    query: query ?? this.query,
  );
}

class LostFoundFiltersNotifier extends Notifier<LostFoundFilters> {
  @override
  LostFoundFilters build() => const LostFoundFilters();

  void update(LostFoundFilters Function(LostFoundFilters) change) =>
      state = change(state);
}

final lostFoundFiltersProvider =
    NotifierProvider<LostFoundFiltersNotifier, LostFoundFilters>(
      LostFoundFiltersNotifier.new,
    );

final lostFoundFeedProvider = FutureProvider<List<LostFoundPost>>((ref) {
  ref.watch(currentUserIdProvider);
  final f = ref.watch(lostFoundFiltersProvider);
  return ref
      .watch(lostFoundRepositoryProvider)
      .fetchOpen(kind: f.kind, category: f.category, query: f.query);
});

final lostFoundPostProvider = FutureProvider.family<LostFoundPost?, String>(
  (ref, id) => ref.watch(lostFoundRepositoryProvider).fetchPost(id),
);

final lostFoundClaimsProvider =
    FutureProvider.family<List<LostFoundClaim>, String>(
      (ref, postId) =>
          ref.watch(lostFoundRepositoryProvider).fetchClaims(postId),
    );

final lostFoundSecretProvider = FutureProvider.family<String?, String>(
  (ref, postId) => ref.watch(lostFoundRepositoryProvider).fetchSecret(postId),
);

final myLostFoundPostsProvider = FutureProvider<List<LostFoundPost>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(lostFoundRepositoryProvider).fetchMine(userId);
});

final myLostFoundClaimsProvider = FutureProvider<List<LostFoundClaim>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(lostFoundRepositoryProvider).fetchMyClaims(userId);
});

/// Call after any change so every Lost & Found list shows fresh data.
void refreshLostFound(WidgetRef ref, {String? postId}) {
  ref.invalidate(lostFoundFeedProvider);
  ref.invalidate(myLostFoundPostsProvider);
  ref.invalidate(myLostFoundClaimsProvider);
  if (postId != null) {
    ref.invalidate(lostFoundPostProvider(postId));
    ref.invalidate(lostFoundClaimsProvider(postId));
  }
}
