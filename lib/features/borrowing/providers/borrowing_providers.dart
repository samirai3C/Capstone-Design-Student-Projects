import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/borrowing.dart';
import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../../listings/providers/items_providers.dart';
import '../data/borrowings_repository.dart';

final borrowingsRepositoryProvider = Provider<BorrowingsRepository>(
  (ref) => BorrowingsRepository(ref.watch(supabaseClientProvider)),
);

final myBorrowingsProvider = FutureProvider<List<Borrowing>>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref
      .watch(borrowingsRepositoryProvider)
      .fetchMine(userId, asLender: false);
});

final myLendingsProvider = FutureProvider<List<Borrowing>>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref
      .watch(borrowingsRepositoryProvider)
      .fetchMine(userId, asLender: true);
});

final borrowingDetailProvider = FutureProvider.family<Borrowing?, String>(
  (ref, id) => ref.watch(borrowingsRepositoryProvider).fetch(id),
);

/// Number of incoming requests waiting for the lender (badge on My Page).
final pendingRequestCountProvider = Provider<int>((ref) {
  final list = ref.watch(myLendingsProvider).value ?? const [];
  return list.where((b) => b.status == BorrowingStatus.pending).length;
});

/// Keeps borrowing screens live: while the app runs, any change to one of
/// the user's borrowings (by the other student) refreshes the lists.
final borrowingLiveUpdatesProvider = Provider<void>((ref) {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return;
  final repo = ref.watch(borrowingsRepositoryProvider);
  final stop = repo.watch(userId, () {
    ref.invalidate(myBorrowingsProvider);
    ref.invalidate(myLendingsProvider);
    ref.invalidate(borrowingDetailProvider);
    // Reserved dates may have changed.
    ref.invalidate(itemDetailProvider);
    ref.invalidate(homeFeedProvider);
  });
  ref.onDispose(stop);
});
