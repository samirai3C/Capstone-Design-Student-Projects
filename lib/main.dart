import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/setup_required_app.dart';
import 'core/config/env.dart';
import 'core/network/timeout_client.dart';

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
    // Safety net for auth and file uploads.
    httpClient: TimeoutClient(),
    // Database reads: give up on a stalled attempt after 8 s and retry at
    // most twice, so a dead connection shows "No connection" within ~25 s
    // (the defaults could keep a spinner up for 1–2 minutes).
    // Email links are handled by BorrowSafe itself (see core/deep_links),
    // so Supabase should not try to log in from incoming links.
    authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    postgrestOptions: const PostgrestClientOptions(
      requestTimeout: Duration(seconds: 8),
      retryCount: 2,
    ),
  );

  runApp(const ProviderScope(retry: _retry, child: BorrowSafeApp()));
}

/// Riverpod retries failed loads up to 10 times by default, which kept a
/// spinner on screen for minutes when offline. Retry once for brief
/// glitches; after a timeout show the error (with a Retry button) at once.
Duration? _retry(int retryCount, Object error) {
  if (retryCount >= 1 || error is TimeoutException) return null;
  return const Duration(milliseconds: 500);
}
