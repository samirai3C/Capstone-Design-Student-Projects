import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/setup_required_app.dart';
import 'core/config/env.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    runApp(const SetupRequiredApp());
    return;
  }

  await initializeDateFormatting('en');
  await Supabase.initialize(
    url: Env.resolvedSupabaseUrl(),
    publishableKey: Env.supabasePublishableKey,
  );

  runApp(const ProviderScope(child: BorrowSafeApp()));
}
