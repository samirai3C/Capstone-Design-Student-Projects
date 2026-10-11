import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/constants/campus.dart';
import '../../../../core/errors/friendly_error.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../shared/models/item.dart';
import '../../providers/items_providers.dart';

/// An item photo from storage, or a tinted category icon when the listing
/// has no photo (or the image fails to load).
class ItemImage extends ConsumerWidget {
  const ItemImage({
    super.key,
    required this.path,
    required this.categorySlug,
    this.iconSize = 36,
  });

  final String? path;
  final String categorySlug;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placeholder = ColoredBox(
      color: AppColors.surfaceGrey,
      child: Center(
        child: Icon(
          iconForCategory(categorySlug),
          size: iconSize,
          color: AppColors.primary.withValues(alpha: 0.6),
        ),
      ),
    );
    if (path == null) return placeholder;
    return CachedNetworkImage(
      imageUrl: ref.watch(itemsRepositoryProvider).publicUrl(path!),
      fit: BoxFit.cover,
      placeholder: (_, _) => const ColoredBox(color: AppColors.surfaceGrey),
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

/// "₩5,000 / day" or a green FREE label.
class PriceLabel extends StatelessWidget {
  const PriceLabel({super.key, required this.pricePerDay, this.large = false});

  final int pricePerDay;
  final bool large;

  @override
  Widget build(BuildContext context) {
    if (pricePerDay == 0) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: large ? 10 : 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.free.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'FREE',
          style: TextStyle(
            color: AppColors.free,
            fontWeight: FontWeight.w800,
            fontSize: large ? 16 : 13,
          ),
        ),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: formatWon(pricePerDay),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: large ? 20 : 15,
              color: AppColors.navy,
            ),
          ),
          TextSpan(
            text: ' / day',
            style: TextStyle(
              fontSize: large ? 14 : 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class FavoriteButton extends ConsumerWidget {
  const FavoriteButton({super.key, required this.itemId, this.size = 22});

  final String itemId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved =
        ref.watch(favoriteIdsProvider).value?.contains(itemId) ?? false;
    return IconButton(
      tooltip: saved ? 'Remove from favorites' : 'Save to favorites',
      visualDensity: VisualDensity.compact,
      icon: Icon(
        saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: size,
        color: saved ? AppColors.danger : AppColors.textSecondary,
      ),
      onPressed: () async {
        try {
          await ref.read(favoriteIdsProvider.notifier).toggle(itemId);
        } catch (e) {
          if (context.mounted) showSnack(context, friendlyError(e));
        }
      },
    );
  }
}

/// Listing row used in Home, Explore, Favorites and My Listings.
class ItemTile extends StatelessWidget {
  const ItemTile({
    super.key,
    required this.item,
    this.showFavorite = true,
    this.trailingStatus,
  });

  final Item item;
  final bool showFavorite;
  final String? trailingStatus;

  @override
  Widget build(BuildContext context) {
    final today = kstToday();
    final availability = item.availabilityLabel(today);
    final availableNow = availability == 'Available today';

    return InkWell(
      onTap: () => context.push('/items/${item.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: 112,
                child: ItemImage(
                  path: item.coverPath,
                  categorySlug: item.category.slug,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.pickupArea} · ${timeAgo(item.createdAt)}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  PriceLabel(pricePerDay: item.pricePerDay),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        availableNow
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 14,
                        color: availableNow
                            ? AppColors.success
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          trailingStatus ?? availability,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: availableNow
                                ? AppColors.success
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (showFavorite) FavoriteButton(itemId: item.id),
          ],
        ),
      ),
    );
  }
}

/// Friendly empty state for lists.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 52,
            color: AppColors.textSecondary.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
