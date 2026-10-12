import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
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
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 340,
            pinned: true,
            backgroundColor: Colors.white,
            leading: const _CircleBack(),
            actions: [
              if (!isOwner)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: FavoriteButton(itemId: item.id),
                ),
              if (!isOwner)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(Icons.more_vert_rounded),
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
              if (isOwner)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: PopupMenuButton<String>(
                    tooltip: 'Manage listing',
                    icon: const Icon(Icons.more_vert_rounded),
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
            ],
            flexibleSpace: FlexibleSpaceBar(background: _Gallery(item: item)),
          ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.owner != null)
                  InkWell(
                    onTap: () => context.push('/users/${item.owner!.id}'),
                    child: _LenderCard(owner: item.owner!),
                  ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.status == ItemStatus.paused)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Paused – hidden from other students',
                          ),
                        ),
                      Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${item.category.name} · ${timeAgo(item.createdAt)}',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 14),
                      PriceLabel(pricePerDay: item.pricePerDay, large: true),
                      if (item.description.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          item.description,
                          style: const TextStyle(fontSize: 15, height: 1.5),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _DetailsSection(item: item),
                if (upcomingBookings.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Already reserved',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final b in upcomingBookings)
                              Chip(
                                avatar: const Icon(
                                  Icons.event_busy_rounded,
                                  size: 16,
                                ),
                                label: Text(formatDateRange(b.start, b.end)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 120),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _BottomBar(item: item, isOwner: isOwner),
    );
  }
}

class _CircleBack extends StatelessWidget {
  const _CircleBack();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(6),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: BackButton(onPressed: () => context.pop()),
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
        iconSize: 96,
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
            bottom: 12,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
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
      ],
    );
  }
}

class _LenderCard extends StatelessWidget {
  const _LenderCard({required this.owner});

  final OwnerSummary owner;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          UserAvatar(name: owner.fullName, url: owner.avatarUrl, radius: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        owner.fullName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (owner.isVerified) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(compact: true),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (owner.isVerified) 'Verified student',
                    ?owner.universityName,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  Text(
                    owner.ratingCount == 0
                        ? 'New'
                        : owner.ratingAvg.toStringAsFixed(1),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (owner.ratingCount > 0)
                    Text(
                      ' (${owner.ratingCount})',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                ],
              ),
              Text(
                '${owner.completedCount} completed',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailsSection extends StatelessWidget {
  const _DetailsSection({required this.item});

  final Item item;

  @override
  Widget build(BuildContext context) {
    final rows = <(IconData, String, String)>[
      (Icons.verified_outlined, 'Condition', item.condition.label),
      (
        Icons.savings_outlined,
        'Security deposit',
        item.depositAmount == 0
            ? 'No deposit'
            : '${formatWon(item.depositAmount)} (refundable)',
      ),
      (Icons.place_outlined, 'Pickup area', item.pickupArea),
      (
        Icons.event_available_outlined,
        'Available',
        formatDateRange(item.availableFrom, item.availableUntil),
      ),
      (
        Icons.timelapse_rounded,
        'Max borrowing',
        '${item.maxDays} ${item.maxDays == 1 ? 'day' : 'days'}',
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

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceGrey,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Column(
        children: [
          for (final (icon, label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar({required this.item, required this.isOwner});

  final Item item;
  final bool isOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: isOwner
              ? OutlinedButton.icon(
                  onPressed: () => context.push('/items/${item.id}/edit'),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit your listing'),
                )
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PriceLabel(pricePerDay: item.pricePerDay),
                          if (item.depositAmount > 0)
                            Text(
                              '+ ${formatWon(item.depositAmount)} deposit',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton.outlined(
                      key: const Key('chat-with-lender'),
                      tooltip: 'Chat with lender',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(52, 52),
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
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 170,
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
