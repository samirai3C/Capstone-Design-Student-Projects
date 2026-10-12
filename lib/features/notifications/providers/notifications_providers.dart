import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../../verification/providers/verification_providers.dart';
import '../data/notifications_repository.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(supabaseClientProvider)),
);

final notificationsProvider = FutureProvider<List<AppNotification>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(notificationsRepositoryProvider).fetch(userId);
});

final unreadNotificationsProvider = Provider<int>(
  (ref) => (ref.watch(notificationsProvider).value ?? const [])
      .where((n) => !n.isRead)
      .length,
);

/// Refreshes notifications live. Verification results also refresh the
/// profile so the "verified" state appears immediately.
final notificationsLiveProvider = Provider<void>((ref) {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return;
  final stop = ref.watch(notificationsRepositoryProvider).watch(userId, (n) {
    ref.invalidate(notificationsProvider);
    if (n.type.startsWith('verification')) {
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myVerificationProvider);
    }
  });
  ref.onDispose(stop);
});
