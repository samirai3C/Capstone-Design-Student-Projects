import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/reports_repository.dart';

final reportsRepositoryProvider = Provider<ReportsRepository>(
  (ref) => ReportsRepository(ref.watch(supabaseClientProvider)),
);

final myReportsProvider = FutureProvider<List<Report>>((ref) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(reportsRepositoryProvider).mine(userId);
});

final adminReportsProvider = FutureProvider<List<Report>>(
  (ref) => ref.watch(reportsRepositoryProvider).all(),
);
