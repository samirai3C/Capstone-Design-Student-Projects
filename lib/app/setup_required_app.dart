import 'package:flutter/material.dart';

import 'theme.dart';

/// Shown when the app was started without Supabase keys, so the problem
/// is obvious instead of the app crashing.
class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BorrowSafe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.settings_suggest_outlined, size: 48),
                const SizedBox(height: 16),
                Text(
                  'Supabase is not configured',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  '1. Copy env.example.json to env.json\n'
                  '2. Fill in your Supabase URL and publishable key\n'
                  '3. Run: flutter run --dart-define-from-file=env.json',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
