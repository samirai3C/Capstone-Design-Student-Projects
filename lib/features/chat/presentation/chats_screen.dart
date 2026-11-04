import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../lost_found/data/lost_found_repository.dart';
import '../../lost_found/presentation/lost_found_widgets.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../providers/chat_providers.dart';

class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      body: conversations.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(conversationsProvider),
        ),
        data: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(conversationsProvider.future),
          child: list.isEmpty
              ? ListView(
                  children: const [
                    EmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'No conversations yet',
                      message:
                          'Tap "Chat" on an item to ask the lender a question.',
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final unread = c.unreadCount > 0;
                    // Unread conversations get a pale-orange card, bold text
                    // and a count badge (not colour alone).
                    return Material(
                      color: unread ? AppColors.primaryTint : AppColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                        side: BorderSide(
                          color: unread ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        onTap: () => context.push('/chats/${c.id}'),
                        leading: UserAvatar(
                          name: c.otherUserName,
                          url: c.otherUserAvatar,
                          radius: 24,
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                c.otherUserName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: unread
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.lastMessage ?? 'No messages yet',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: unread
                                    ? AppColors.text
                                    : AppColors.textSecondary,
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            Text(
                              '${c.itemTitle} · ${timeAgo(c.lastMessageAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        trailing: unread
                            ? Badge(
                                label: Text('${c.unreadCount}'),
                                backgroundColor: AppColors.primaryInk,
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox.square(
                                  dimension: 34,
                                  child: c.lostFoundPostId != null
                                      ? LostFoundPhoto(
                                          path: c.lostFoundImagePath,
                                          category: LostFoundCategory.other,
                                          iconSize: 16,
                                        )
                                      : ItemImage(
                                          path: c.itemImagePath,
                                          categorySlug: '',
                                          iconSize: 16,
                                        ),
                                ),
                              ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
