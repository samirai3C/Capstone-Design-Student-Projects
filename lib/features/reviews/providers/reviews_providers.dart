import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../data/reviews_repository.dart';

final reviewsRepositoryProvider = Provider<ReviewsRepository>(
  (ref) => ReviewsRepository(ref.watch(supabaseClientProvider)),
);

final reviewsForUserProvider = FutureProvider.family<List<Review>, String>(
  (ref, userId) => ref.watch(reviewsRepositoryProvider).forUser(userId),
);

final borrowingReviewsProvider = FutureProvider.family<List<Review>, String>(
  (ref, borrowingId) =>
      ref.watch(reviewsRepositoryProvider).forBorrowing(borrowingId),
);
