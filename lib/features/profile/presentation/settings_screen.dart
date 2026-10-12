import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/config/env.dart';
import '../providers/profile_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.read(profileRepositoryProvider).currentEmail;
    final local = Uri.tryParse(Env.supabaseUrl)?.scheme == 'http';
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.mail_outline_rounded),
            title: const Text('Account'),
            subtitle: Text(email ?? '–'),
          ),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Edit profile'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/my/edit'),
          ),
          const ListTile(
            leading: Icon(Icons.notifications_none_rounded),
            title: Text('Notifications'),
            subtitle: Text(
              'In-app notifications are always on. Push notifications are planned for a later version.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('Privacy'),
            subtitle: Text(
              'Your student ID and verification photo are visible only to administrators. '
              'BorrowSafe never stores payment or bank details.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('About BorrowSafe'),
            subtitle: Text(
              'Version 1.0.0 (capstone)'
              "${local ? ' · local development server' : ''}"
              "${Env.demoMode ? ' · demo mode' : ''}",
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Borrow what you need. Lend what you have. Share within your campus.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
