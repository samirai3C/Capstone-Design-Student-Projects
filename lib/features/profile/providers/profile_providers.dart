import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/item.dart';
import '../../../shared/providers/supabase_provider.dart';
import '../data/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(supabaseClientProvider)),
);

final publicProfileProvider = FutureProvider.family<OwnerSummary?, String>(
  (ref, userId) => ref.watch(profileRepositoryProvider).fetchPublic(userId),
);

final userListingsProvider = FutureProvider.family<List<Item>, String>(
  (ref, userId) => ref.watch(profileRepositoryProvider).activeListings(userId),
);
