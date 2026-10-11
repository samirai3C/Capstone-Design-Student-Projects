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

    return Scaffold(
      appBar: AppBar(title: const Text('My Page')),
      body: profile.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
        data: (p) => p == null
            ? const LoadingView()
            : RefreshIndicator(
                onRefresh: () => ref.refresh(currentProfileProvider.future),
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    _ProfileHeader(profile: p),
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: VerificationBanner(),
                    ),
                    const SizedBox(height: 8),
                    ListTile(
                      leading: const Icon(Icons.shopping_bag_outlined),
                      title: const Text('My Borrowing'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/my/borrowing'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.handshake_outlined),
                      title: const Text('My Lending'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (ref.watch(pendingRequestCountProvider) > 0)
                            Badge(
                              label: Text(
                                '${ref.watch(pendingRequestCountProvider)} new',
                              ),
                            ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      onTap: () => context.push('/my/lending'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.outbox_outlined),
                      title: const Text('My Requests'),
                      subtitle: const Text('Requests waiting for a lender'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/my/borrowing?tab=0'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: const Text('My Listings'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/my/listings'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.favorite_border_rounded),
                      title: const Text('Favorites'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/my/favorites'),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.shield_outlined),
                      title: const Text('Student verification'),
                      subtitle: Text(_statusLabel(p)),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/verify'),
                    ),
                    if (p.isAdmin) ...[
                      const Divider(),
                      const _SectionLabel('ADMIN'),
                      ListTile(
                        leading: const Icon(Icons.how_to_reg_outlined),
                        title: const Text('Verification requests'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/admin/verifications'),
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
