import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/common.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../reviews/presentation/review_widgets.dart';
import '../../reviews/providers/reviews_providers.dart';
import '../providers/profile_providers.dart';

/// A student's public profile: rating, completed borrowings, their
/// listings and the reviews others left them.
class PublicProfileScreen extends ConsumerWidget {
  const PublicProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(publicProfileProvider(userId));
    final reviews = ref.watch(reviewsForUserProvider(userId));
    final listings = ref.watch(userListingsProvider(userId));

    Future<void> refresh() async {
      ref.invalidate(publicProfileProvider(userId));
      ref.invalidate(reviewsForUserProvider(userId));
      ref.invalidate(userListingsProvider(userId));
      await ref.read(publicProfileProvider(userId).future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: profile.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e, onRetry: refresh),
        data: (p) => p == null
            ? const EmptyState(
                icon: Icons.person_off_outlined,
                title: 'Student not found',
              )
            : RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  children: [
                    const SizedBox(height: 16),
                    Center(
                      child: UserAvatar(
                        name: p.fullName,
                        url: p.avatarUrl,
                        radius: 40,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          p.fullName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (p.isVerified) ...[
                          const SizedBox(width: 6),
                          const VerifiedBadge(compact: true),
                        ],
                      ],
                    ),
                    Text(
                      [
                        if (p.isVerified) 'Verified student',
                        ?p.universityName,
                      ].join(' · '),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          _Stat(
                            value: p.ratingCount == 0
                                ? '–'
                                : p.ratingAvg.toStringAsFixed(1),
                            label: 'Average rating',
                            icon: Icons.star_rounded,
                          ),
                          const SizedBox(width: 10),
                          _Stat(
                            value: '${p.ratingCount}',
                            label: 'Reviews',
                            icon: Icons.rate_review_outlined,
                          ),
                          const SizedBox(width: 10),
                          _Stat(
                            value: '${p.completedCount}',
                            label: 'Completed',
                            icon: Icons.task_alt_rounded,
                          ),
                        ],
                      ),
                    ),
                    const _Header('Listings'),
                    ...listings.when(
                      loading: () => [
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: LinearProgressIndicator(),
                        ),
                      ],
                      error: (e, _) => [const SizedBox.shrink()],
                      data: (list) => list.isEmpty
                          ? [const _Muted('No active listings.')]
                          : [for (final i in list) ItemTile(item: i)],
                    ),
                    const _Header('Reviews'),
                    ...reviews.when(
                      loading: () => [
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: LinearProgressIndicator(),
                        ),
                      ],
                      error: (e, _) => [_Muted('Could not load reviews.')],
                      data: (list) => list.isEmpty
                          ? [const _Muted('No reviews yet.')]
                          : [
                              for (final r in list)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: ReviewTile(review: r),
                                ),
                            ],
                    ),
                    const SizedBox(height: 32),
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
        color: AppColors.surfaceGrey,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppColors.warning),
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

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Text(text, style: const TextStyle(color: AppColors.textSecondary)),
  );
}
