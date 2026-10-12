import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/constants/campus.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/item.dart';
import '../../auth/providers/auth_providers.dart';
import '../../chat/providers/chat_providers.dart';
import '../../verification/presentation/verification_banner.dart';
import '../providers/items_providers.dart';
import 'widgets/item_widgets.dart';

class ItemDetailScreen extends ConsumerWidget {
  const ItemDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(itemDetailProvider(itemId));
    final myId = ref.watch(currentUserIdProvider).value;

    return item.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          error: e,
          onRetry: () => ref.invalidate(itemDetailProvider(itemId)),
        ),
      ),
      data: (item) => item == null || (item.status == ItemStatus.removed)
          ? Scaffold(
              appBar: AppBar(),
              body: const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'This item is no longer available',
              ),
            )
          : _ItemDetailView(item: item, isOwner: item.ownerId == myId),
    );
  }
}

class _ItemDetailView extends ConsumerWidget {
  const _ItemDetailView({required this.item, required this.isOwner});

  final Item item;
  final bool isOwner;

  Future<void> _onOwnerAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final repo = ref.read(itemsRepositoryProvider);
    try {
      switch (action) {
        case 'edit':
          await context.push('/items/${item.id}/edit');
          return;
        case 'pause':
          await repo.setStatus(item.id, ItemStatus.paused);
          if (context.mounted) {
            showSnack(
              context,
              'Listing paused. It is hidden from other students.',
            );
          }
        case 'activate':
          await repo.setStatus(item.id, ItemStatus.active);
          if (context.mounted) showSnack(context, 'Listing is visible again.');
        case 'delete':
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Delete this listing?'),
              content: const Text(
                'Students will no longer see it. This cannot be undone.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  child: const Text('Delete'),
                ),
              ],
            ),
          );
          if (ok != true) return;
          await repo.deleteItem(item.id);
          invalidateItemLists(ref);
          if (context.mounted) {
            showSnack(context, 'Listing deleted.');
            context.pop();
          }
          return;
      }
      invalidateItemLists(ref);
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = kstToday();
    final upcomingBookings = item.booked
        .where((b) => !b.end.isBefore(today))
        .toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 380,
            pinned: true,
            backgroundColor: AppColors.surface,
            leading: const _CircleBack(),
            actions: [
              if (!isOwner) ...[
                FavoriteButton(itemId: item.id, onPhoto: true),
                const SizedBox(width: 8),
                _CircleAction(
                  child: PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: AppColors.navy,
                    ),
                    onSelected: (_) => context.push(
                      Uri(
                        path: '/report',
                        queryParameters: {
                          'item': item.id,
                          'user': item.ownerId,
                          'about': item.title,
                        },
                      ).toString(),
                    ),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'report',
                        child: Text('Report listing'),
                      ),
                    ],
                  ),
                ),
              ],
              if (isOwner)
                _CircleAction(
                  child: PopupMenuButton<String>(
                    tooltip: 'Manage listing',
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: AppColors.navy,
                    ),
                    onSelected: (a) => _onOwnerAction(context, ref, a),
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit listing'),
                      ),
                      if (item.status == ItemStatus.active)
                        const PopupMenuItem(
                          value: 'pause',
                          child: Text('Pause listing'),
                        )
                      else
                        const PopupMenuItem(
                          value: 'activate',
                          child: Text('Show listing again'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Delete listing',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(background: _Gallery(item: item)),
            // Rounded white sheet edge overlapping the photo.
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(24),
              child: Container(
                height: 24,
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.status == ItemStatus.paused)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Paused – hidden from other students',
                        style: TextStyle(
                          color: AppColors.primaryInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _Pill(
                        icon: iconForCategory(item.category.slug),
                        text: item.category.name,
                      ),
                      Text(
                        timeAgo(item.createdAt),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      PriceLabel(pricePerDay: item.pricePerDay, large: true),
                      if (item.depositAmount > 0)
                        Text(
                          '+ ${formatWon(item.depositAmount)} refundable deposit',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _DetailsSection(item: item),
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      'About this item',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.description,
                      style: const TextStyle(fontSize: 15, height: 1.6),
                    ),
                  ],
                  if (upcomingBookings.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Already reserved',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final b in upcomingBookings)
                          _Pill(
                            icon: Icons.event_busy_rounded,
                            text: formatDateRange(b.start, b.end),
                            muted: true,
                          ),
                      ],
                    ),
                  ],
                  if (item.owner != null) ...[
                    const SizedBox(height: 24),
                    Text(
                      isOwner ? 'Your listing' : 'Lender',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    _LenderCard(
                      owner: item.owner!,
                      onTap: () => context.push('/users/${item.owner!.id}'),
                    ),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _BottomBar(item: item, isOwner: isOwner),
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      boxShadow: AppTheme.softShadow,
    ),
    child: child,
  );
}

class _CircleBack extends StatelessWidget {
  const _CircleBack();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(6),
    child: _CircleAction(
      child: BackButton(color: AppColors.navy, onPressed: () => context.pop()),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, this.muted = false});

  final IconData icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: muted ? AppColors.surfaceGrey : AppColors.primaryTint,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 16,
          color: muted ? AppColors.textSecondary : AppColors.primaryInk,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: muted ? AppColors.text : AppColors.primaryInk,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.item});

  final Item item;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final paths = widget.item.imagePaths;
    if (paths.isEmpty) {
      return ItemImage(
        path: null,
        categorySlug: widget.item.category.slug,
        iconSize: 110,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: paths.length,
          onPageChanged: (p) => setState(() => _page = p),
          itemBuilder: (_, i) => ItemImage(
            path: paths[i],
            categorySlug: widget.item.category.slug,
          ),
        ),
        if (paths.length > 1)
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < paths.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == _page ? Colors.white : Colors.white70,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LenderCard extends StatelessWidget {
  const _LenderCard({required this.owner, required this.onTap});

  final OwnerSummary owner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              UserAvatar(
                name: owner.fullName,
                url: owner.avatarUrl,
                radius: 26,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      owner.fullName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (owner.isVerified) const VerifiedBadge(),
                    if (owner.universityName != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        owner.universityName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    // Rating sits under the name so narrow screens never overflow.
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 18,
                          color: AppColors.primaryInk,
                        ),
                        Text(
                          owner.ratingCount == 0
                              ? 'New'
                              : '${owner.ratingAvg.toStringAsFixed(1)} (${owner.ratingCount})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '· ${owner.completedCount} completed',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Key facts as icon tiles (2 per row), then optional clothing details.
class _DetailsSection extends StatelessWidget {
  const _DetailsSection({required this.item});

  final Item item;

  @override
  Widget build(BuildContext context) {
    final tiles = <(IconData, String, String)>[
      (Icons.verified_outlined, 'Condition', item.condition.label),
      (
        Icons.savings_outlined,
        'Deposit',
        item.depositAmount == 0 ? 'None' : formatWon(item.depositAmount),
      ),
      (Icons.location_on_outlined, 'Pickup', item.pickupArea),
      (
        Icons.timelapse_rounded,
        'Max borrowing',
        '${item.maxDays} ${item.maxDays == 1 ? 'day' : 'days'}',
      ),
    ];
    final extra = <(IconData, String, String)>[
      (
        Icons.event_available_outlined,
        'Available',
        formatDateRange(item.availableFrom, item.availableUntil),
      ),
      if (item.clothingSize != null)
        (Icons.straighten_rounded, 'Size', item.clothingSize!),
      if (item.clothingBrand != null)
        (Icons.sell_outlined, 'Brand', item.clothingBrand!),
      if (item.clothingMaterial != null)
        (Icons.texture_rounded, 'Material', item.clothingMaterial!),
      if (item.clothingFit != null)
        (Icons.accessibility_new_rounded, 'Fit', item.clothingFit!),
      if (item.clothingCleaningStatus != null)
        (
          Icons.local_laundry_service_outlined,
          'Cleaning',
          item.clothingCleaningStatus!,
        ),
    ];

    Widget tile((IconData, String, String) t) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.primaryTint,
              shape: BoxShape.circle,
            ),
            child: Icon(t.$1, size: 20, color: AppColors.primaryInk),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.$2,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  t.$3,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        // One tile per row when large text would otherwise split words.
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final half = (c.maxWidth - 10) / 2;
        final w = half >= 150 * scale ? half : c.maxWidth;
        return Column(
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in tiles) SizedBox(width: w, child: tile(t)),
              ],
            ),
            const SizedBox(height: 10),
            for (final t in extra) ...[tile(t), const SizedBox(height: 10)],
          ],
        );
      },
    );
  }
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar({required this.item, required this.isOwner});

  final Item item;
  final bool isOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: AppTheme.softShadow,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: isOwner
              ? OutlinedButton.icon(
                  onPressed: () => context.push('/items/${item.id}/edit'),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit your listing'),
                )
              : Row(
                  children: [
                    IconButton.outlined(
                      key: const Key('chat-with-lender'),
                      tooltip: 'Chat with lender',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(56, 56),
                        side: const BorderSide(
                          color: AppColors.border,
                          width: 1.2,
                        ),
                      ),
                      onPressed: () async {
                        if (!await ensureVerified(context, ref) ||
                            !context.mounted) {
                          return;
                        }
                        try {
                          final id = await ref
                              .read(chatRepositoryProvider)
                              .openForItem(item.id);
                          if (context.mounted) context.push('/chats/$id');
                        } catch (e) {
                          if (context.mounted) {
                            showSnack(context, friendlyError(e));
                          }
                        }
                      },
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: const Key('request-to-borrow'),
                        onPressed: item.status != ItemStatus.active
                            ? null
                            : () async {
                                if (await ensureVerified(context, ref) &&
                                    context.mounted) {
                                  context.push('/items/${item.id}/request');
                                }
                              },
                        child: const Text('Request to Borrow'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
