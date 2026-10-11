import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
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
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(indent: 80),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final unread = c.unreadCount > 0;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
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
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '· ${c.itemTitle}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        c.lastMessage ?? 'No messages yet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: unread
                              ? AppColors.navy
                              : AppColors.textSecondary,
                          fontWeight: unread
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            timeAgo(c.lastMessageAt),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (unread)
                            Badge(
                              label: Text('${c.unreadCount}'),
                              backgroundColor: AppColors.primary,
                            )
                          else
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SizedBox.square(
                                dimension: 28,
                                child: ItemImage(
                                  path: c.itemImagePath,
                                  categorySlug: '',
                                  iconSize: 14,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
