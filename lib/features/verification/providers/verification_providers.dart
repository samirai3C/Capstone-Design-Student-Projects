import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/verification_repository.dart';

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => VerificationRepository(ref.watch(supabaseClientProvider)),
);

/// The current user's most recent verification request (if any).
final myVerificationProvider = FutureProvider<VerificationRecord?>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return null;
  return ref.watch(verificationRepositoryProvider).latestForUser(userId);
});

final pendingVerificationsProvider = FutureProvider<List<VerificationRecord>>(
  (ref) => ref.watch(verificationRepositoryProvider).pendingRequests(),
);
