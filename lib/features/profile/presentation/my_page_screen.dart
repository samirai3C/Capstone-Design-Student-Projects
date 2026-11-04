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

    _MenuItem item(
      IconData icon,
      String title,
      String route, {
      String? subtitle,
      int badge = 0,
    }) => _MenuItem(
      icon: icon,
      title: title,
      subtitle: subtitle,
      badge: badge,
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
          const SizedBox(width: 4),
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
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    _ProfileHeader(
                      profile: p,
                      onTap: () => context.push('/users/${p.id}'),
                    ),
                    const SizedBox(height: 12),
                    const VerificationBanner(),
                    const _SectionLabel('ACTIVITY'),
                    CardGroup(
                      children: [
                        item(
                          Icons.shopping_bag_outlined,
                          'My Borrowing',
                          '/my/borrowing',
                        ),
                        item(
                          Icons.handshake_outlined,
                          'My Lending',
                          '/my/lending',
                          badge: newRequests,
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
                          Icons.travel_explore_rounded,
                          'My Lost & Found',
                          '/lost-found/mine',
                          subtitle: 'Your posts and claims',
                        ),
                        item(
                          Icons.star_outline_rounded,
                          'Reviews',
                          '/users/${p.id}',
                        ),
                      ],
                    ),
                    const _SectionLabel('ACCOUNT'),
                    CardGroup(
                      children: [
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
                      ],
                    ),
                    if (p.isAdmin) ...[
                      const _SectionLabel('ADMIN'),
                      CardGroup(
                        children: [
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
                      ),
                    ],
                    const SizedBox(height: 20),
                    CardGroup(
                      children: [
                        _MenuItem(
                          icon: Icons.logout_rounded,
                          title: 'Log out',
                          danger: true,
                          onTap: () => _logout(context, ref),
                        ),
                      ],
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
  const _ProfileHeader({required this.profile, required this.onTap});

  final Profile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final verified = profile.verificationStatus == VerificationStatus.verified;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  UserAvatar(
                    name: profile.fullName,
                    url: profile.avatarUrl,
                    radius: 34,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        if (verified) const VerifiedBadge(),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.school_outlined,
                              size: 15,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                profile.universityName ??
                                    'No university selected',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Stat(
                    value: profile.ratingCount == 0
                        ? '–'
                        : profile.ratingAvg.toStringAsFixed(1),
                    label: 'Rating',
                    icon: Icons.star_rounded,
                  ),
                  const SizedBox(width: 10),
                  _Stat(
                    value: '${profile.ratingCount}',
                    label: 'Reviews',
                    icon: Icons.rate_review_outlined,
                  ),
                  const SizedBox(width: 10),
                  _Stat(
                    value: '${profile.completedCount}',
                    label: 'Completed',
                    icon: Icons.task_alt_rounded,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.icon});

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppColors.primaryInk),
              const SizedBox(width: 4),
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// White rounded card holding a group of menu rows.
class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.badge = 0,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final int badge;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.navy;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: IconTile(icon, danger: danger),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, color: color),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
      trailing: danger
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge > 0) Badge(label: Text('$badge new')),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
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
    padding: const EdgeInsets.fromLTRB(6, 22, 6, 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
      ),
    ),
  );
}
