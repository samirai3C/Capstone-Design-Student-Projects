import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../data/borrowings_repository.dart';

final borrowingsRepositoryProvider = Provider<BorrowingsRepository>(
  (ref) => BorrowingsRepository(ref.watch(supabaseClientProvider)),
);
