import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../data/lost_found_repository.dart';
import '../providers/lost_found_providers.dart';

/// A post's photo, or its category icon when it has none.
class LostFoundPhoto extends ConsumerWidget {
  const LostFoundPhoto({
    super.key,
    required this.path,
    required this.category,
    this.iconSize = 32,
  });

  final String? path;
  final LostFoundCategory category;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) => StoragePhoto(
    url: path == null
        ? null
        : ref.watch(lostFoundRepositoryProvider).publicUrl(path!),
    icon: category.icon,
    iconSize: iconSize,
  );
}

/// "LOST" (orange) or "FOUND" (green) pill.
class KindBadge extends StatelessWidget {
  const KindBadge({super.key, required this.kind});

  final LostFoundKind kind;

  @override
  Widget build(BuildContext context) {
    final lost = kind == LostFoundKind.lost;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: lost ? AppColors.primaryTint : AppColors.successTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        kind.label.toUpperCase(),
        style: TextStyle(
          color: lost ? AppColors.primaryInk : AppColors.success,
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Small grey status pill for closed posts ("Returned", "Closed").
class PostStatusChip extends StatelessWidget {
  const PostStatusChip({super.key, required this.status});

  final LostFoundStatus status;

  @override
  Widget build(BuildContext context) {
    final returned = status == LostFoundStatus.resolved;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: returned ? AppColors.successTint : AppColors.surfaceGrey,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: returned ? AppColors.success : AppColors.textSecondary,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// Row card used in the Lost & Found lists.
class LostFoundPostCard extends StatelessWidget {
  const LostFoundPostCard({
    super.key,
    required this.post,
    this.showStatus = false,
  });

  final LostFoundPost post;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final when = post.kind == LostFoundKind.lost ? 'Lost' : 'Found';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/lost-found/${post.id}'),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox.square(
                    dimension: 96,
                    child: LostFoundPhoto(
                      path: post.imagePath,
                      category: post.category,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            KindBadge(kind: post.kind),
                            const SizedBox(width: 6),
                            if (showStatus && !post.isOpen)
                              PostStatusChip(status: post.status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          post.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _InfoLine(
                          icon: Icons.location_on_outlined,
                          text: post.location,
                        ),
                        const SizedBox(height: 2),
                        _InfoLine(
                          icon: Icons.event_outlined,
                          text:
                              '$when ${formatShortDate(post.happenedOn)} · posted ${timeAgo(post.createdAt)}',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 14, color: AppColors.textSecondary),
      const SizedBox(width: 4),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );
}
