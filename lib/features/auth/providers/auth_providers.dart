import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/profile.dart';
import '../../../shared/models/university.dart';
import '../../../shared/providers/supabase_provider.dart';
import '../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(supabaseClientProvider)),
);

/// The logged-in user's id, updated live on login/logout. Null = logged out.
final currentUserIdProvider = StreamProvider<String?>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.currentUserId;
  yield* repo.userIdChanges.distinct();
});

/// The logged-in user's profile. Call `ref.invalidate(currentProfileProvider)`
/// after anything that changes it.
final currentProfileProvider = FutureProvider<Profile?>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return null;
  return ref.watch(authRepositoryProvider).fetchProfile(userId);
});

final universitiesProvider = FutureProvider<List<University>>(
  (ref) => ref.watch(authRepositoryProvider).fetchUniversities(),
);
