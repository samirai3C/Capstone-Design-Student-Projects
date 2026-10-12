import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/profile.dart';
import '../../auth/providers/auth_providers.dart';
import '../../borrowing/providers/borrowing_providers.dart';
import '../../verification/presentation/verification_banner.dart';

class MyPageScreen extends ConsumerWidget {
  const MyPageScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final newRequests = ref.watch(pendingRequestCountProvider);

    Widget item(
      IconData icon,
      String title,
      String route, {
      String? subtitle,
      Widget? badge,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [?badge, const Icon(Icons.chevron_right_rounded)],
      ),
      onTap: () => context.push(route),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Page'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: profile.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
        data: (p) => p == null
            ? const LoadingView()
            : RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(myLendingsProvider);
                  ref.invalidate(currentProfileProvider);
                  await ref.read(currentProfileProvider.future);
                },
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    InkWell(
                      onTap: () => context.push('/users/${p.id}'),
                      child: _ProfileHeader(profile: p),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: VerificationBanner(),
                    ),
                    const _SectionLabel('ACTIVITY'),
                    item(
                      Icons.shopping_bag_outlined,
                      'My Borrowing',
                      '/my/borrowing',
                    ),
                    item(
                      Icons.handshake_outlined,
                      'My Lending',
                      '/my/lending',
                      badge: newRequests > 0
                          ? Badge(label: Text('$newRequests new'))
                          : null,
                    ),
                    item(
                      Icons.inventory_2_outlined,
                      'My Listings',
                      '/my/listings',
                    ),
                    item(
                      Icons.outbox_outlined,
                      'My Requests',
                      '/my/borrowing?tab=0',
                      subtitle: 'Requests waiting for a lender',
                    ),
                    item(
                      Icons.favorite_border_rounded,
                      'Favorites',
                      '/my/favorites',
                    ),
                    item(
                      Icons.star_outline_rounded,
                      'Reviews',
                      '/users/${p.id}',
                    ),
                    const Divider(),
                    const _SectionLabel('ACCOUNT'),
                    item(
                      Icons.person_outline_rounded,
                      'Edit Profile',
                      '/my/edit',
                    ),
                    item(
                      Icons.shield_outlined,
                      'Student verification',
                      '/verify',
                      subtitle: _statusLabel(p),
                    ),
                    item(Icons.settings_outlined, 'Settings', '/settings'),
                    item(
                      Icons.help_outline_rounded,
                      'Help / Report Problem',
                      '/help',
                    ),
                    if (p.isAdmin) ...[
                      const Divider(),
                      const _SectionLabel('ADMIN'),
                      item(
                        Icons.admin_panel_settings_outlined,
                        'Admin tools',
                        '/admin',
                      ),
                      item(
                        Icons.how_to_reg_outlined,
                        'Verification requests',
                        '/admin/verifications',
                      ),
                    ],
                    const Divider(),
                    ListTile(
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: AppColors.danger,
                      ),
                      title: const Text(
                        'Log out',
                        style: TextStyle(color: AppColors.danger),
                      ),
                      onTap: () => _logout(context, ref),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  static String _statusLabel(Profile p) => switch (p.verificationStatus) {
    VerificationStatus.verified => 'Verified',
    VerificationStatus.pending => 'Under review',
    VerificationStatus.rejected => 'Not approved – submit again',
    VerificationStatus.unverified => 'Not verified',
  };
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          UserAvatar(
            name: profile.fullName,
            url: profile.avatarUrl,
            radius: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.fullName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  profile.universityName ?? 'No university selected',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    if (profile.verificationStatus ==
                        VerificationStatus.verified) ...[
                      const VerifiedBadge(),
                      const SizedBox(width: 12),
                    ],
                    const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      profile.ratingCount == 0
                          ? 'No reviews yet'
                          : '${profile.ratingAvg.toStringAsFixed(1)} (${profile.ratingCount})',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        letterSpacing: 0.6,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    ),
  );
}
