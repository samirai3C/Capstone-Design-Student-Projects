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
  Widget build(BuildContext context, WidgetRef ref) => StoragePhoto(
    url: path == null
        ? null
        : ref.watch(itemsRepositoryProvider).publicUrl(path!),
    icon: iconForCategory(categorySlug),
    iconSize: iconSize,
  );

  /// See [StoragePhoto.decodeWidthFor].
  @visibleForTesting
  static int? decodeWidthFor(BoxConstraints constraints, double pixelRatio) =>
      StoragePhoto.decodeWidthFor(constraints, pixelRatio);
}

/// A photo from a public storage URL, or a tinted [icon] when there is no
/// photo (or it fails to load).
class StoragePhoto extends StatelessWidget {
  const StoragePhoto({
    super.key,
    required this.url,
    required this.icon,
    this.iconSize = 36,
  });

  final String? url;
  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: AppColors.surfaceGrey,
      child: Center(
        child: Icon(
          icon,
          size: iconSize,
          color: AppColors.primaryInk.withValues(alpha: 0.45),
        ),
      ),
    );
    if (url == null) return placeholder;
    return LayoutBuilder(
      builder: (context, constraints) => CachedNetworkImage(
        imageUrl: url!,
        fit: BoxFit.cover,
        // Decode at display size, not the full 1600 px upload: full-size
        // photos in every card exhaust graphics memory, and then all
        // photos on screen go blank at once.
        memCacheWidth: decodeWidthFor(
          constraints,
          MediaQuery.devicePixelRatioOf(context),
        ),
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (_, _) => const ColoredBox(color: AppColors.surfaceGrey),
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }

  /// Pixel width to decode a photo at so it still covers a box of
  /// [constraints] sharply. Rounded up to 100 px so similar boxes share one
  /// cache entry; null (no resize) when the box is as big as the upload.
  @visibleForTesting
  static int? decodeWidthFor(BoxConstraints constraints, double pixelRatio) {
    final w = constraints.hasBoundedWidth ? constraints.maxWidth : 0.0;
    final h = constraints.hasBoundedHeight ? constraints.maxHeight : 0.0;
    final side = w > h ? w : h;
    if (side <= 0) return null;
    // 1.25x headroom so landscape photos still cover square boxes.
    final px = (side * pixelRatio * 1.25 / 100).ceil() * 100;
    return px >= maxUploadWidth ? null : px;
  }

  /// Listing photos are resized to this width when picked.
  static const maxUploadWidth = 1600;
}

/// "₩5,000 / day" in orange, or a green FREE label.
class PriceLabel extends StatelessWidget {
  const PriceLabel({super.key, required this.pricePerDay, this.large = false});

  final int pricePerDay;
  final bool large;

  @override
  Widget build(BuildContext context) {
    if (pricePerDay == 0) return FreeBadge(large: large);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: formatWon(pricePerDay),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: large ? 22 : 15,
              color: AppColors.primaryInk,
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

class FreeBadge extends StatelessWidget {
  const FreeBadge({super.key, this.large = false});

  final bool large;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: large ? 12 : 9,
      vertical: large ? 4 : 3,
    ),
    decoration: BoxDecoration(
      color: AppColors.successTint,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      'FREE',
      style: TextStyle(
        color: AppColors.success,
        fontWeight: FontWeight.w800,
        fontSize: large ? 15 : 12,
        letterSpacing: 0.4,
      ),
    ),
  );
}

/// Heart toggle. [onPhoto] draws a white circle so it stays visible on images.
class FavoriteButton extends ConsumerWidget {
  const FavoriteButton({
    super.key,
    required this.itemId,
    this.size = 22,
    this.onPhoto = false,
  });

  final String itemId;
  final double size;
  final bool onPhoto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved =
        ref.watch(favoriteIdsProvider).value?.contains(itemId) ?? false;
    final button = IconButton(
      tooltip: saved ? 'Remove from favorites' : 'Save to favorites',
      visualDensity: VisualDensity.compact,
      icon: Icon(
        saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: size,
        color: saved
            ? AppColors.danger
            : (onPhoto ? AppColors.navy : AppColors.textSecondary),
      ),
      onPressed: () async {
        try {
          await ref.read(favoriteIdsProvider.notifier).toggle(itemId);
        } catch (e) {
          if (context.mounted) showSnack(context, friendlyError(e));
        }
      },
    );
    if (!onPhoto) return button;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: AppTheme.softShadow,
      ),
      child: button,
    );
  }
}

class _AvailabilityLine extends StatelessWidget {
  const _AvailabilityLine({required this.text, required this.available});

  final String text;
  final bool available;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: available ? AppColors.success : AppColors.textSecondary,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: available ? AppColors.success : AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );
}

/// Large-photo card for the Home and Explore grids.
class ItemCard extends StatelessWidget {
  const ItemCard({super.key, required this.item});

  final Item item;

  @override
  Widget build(BuildContext context) {
    final availability = item.availabilityLabel(kstToday());
    return Semantics(
      button: true,
      label:
          '${item.title}, ${item.isFree ? 'free' : '${formatWon(item.pricePerDay)} per day'}, $availability',
      excludeSemantics: false,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/items/${item.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The photo takes all space the text leaves, so cards never overflow.
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: ItemImage(
                          path: item.coverPath,
                          categorySlug: item.category.slug,
                          iconSize: 44,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: FavoriteButton(
                        itemId: item.id,
                        size: 20,
                        onPhoto: true,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    PriceLabel(pricePerDay: item.pricePerDay),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            item.pickupArea,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _AvailabilityLine(
                      text: availability,
                      available: availability == 'Available today',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Responsive grid of [ItemCard]s (2 columns on phones, more on wide screens).
class ItemGrid extends StatelessWidget {
  const ItemGrid({super.key, required this.items});

  final List<Item> items;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = width >= 900 ? 4 : (width >= 600 ? 3 : 2);
        // Card height = image (≈ width) + text block; scale with text size.
        final cardWidth = (width - 32 - (columns - 1) * 12) / columns;
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final height = cardWidth * 1.08 + 136 * textScale;
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: height,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, i) => ItemCard(item: items[i]),
              childCount: items.length,
            ),
          ),
        );
      },
    );
  }
}

/// Listing row used in Favorites and My Listings.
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
    final availability = trailingStatus ?? item.availabilityLabel(kstToday());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/items/${item.id}'),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox.square(
                    dimension: 108,
                    child: ItemImage(
                      path: item.coverPath,
                      categorySlug: item.category.slug,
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
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.pickupArea} · ${timeAgo(item.createdAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        PriceLabel(pricePerDay: item.pricePerDay),
                        const SizedBox(height: 8),
                        _AvailabilityLine(
                          text: availability,
                          available: availability == 'Available today',
                        ),
                      ],
                    ),
                  ),
                ),
                if (showFavorite) FavoriteButton(itemId: item.id),
              ],
            ),
          ),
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
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(
              color: AppColors.primaryTint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 44, color: AppColors.primaryInk),
          ),
          const SizedBox(height: 18),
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
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}
