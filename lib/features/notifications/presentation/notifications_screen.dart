import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../data/notifications_repository.dart';
import '../providers/notifications_providers.dart';

/// Bell icon with unread count, used in app bars.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider);
    return IconButton(
      key: const Key('notification-bell'),
      tooltip: unread == 0 ? 'Notifications' : 'Notifications ($unread unread)',
      onPressed: () => context.push('/notifications'),
      icon: Badge(
        isLabelVisible: unread > 0,
        // The count is part of the tooltip; hide the bare number from screen readers.
        label: ExcludeSemantics(child: Text(unread > 99 ? '99+' : '$unread')),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static IconData _icon(String type) => switch (type) {
    'borrow_request' => Icons.inbox_rounded,
    'request_accepted' => Icons.check_circle_outline_rounded,
    'request_declined' || 'borrowing_cancelled' => Icons.cancel_outlined,
    'new_message' => Icons.chat_bubble_outline_rounded,
    'return_due_tomorrow' || 'return_due_today' => Icons.alarm_rounded,
    'item_overdue' => Icons.warning_amber_rounded,
    'handover_confirmation_needed' ||
    'item_borrowed' => Icons.handshake_outlined,
    'return_confirmation_needed' => Icons.assignment_return_outlined,
    'deposit_confirmation_needed' ||
    'payment_confirmation_needed' => Icons.payments_outlined,
    'review_available' || 'new_review' => Icons.star_outline_rounded,
    'verification_approved' => Icons.verified_outlined,
    'verification_rejected' => Icons.gpp_bad_outlined,
    'report_update' => Icons.support_agent_rounded,
    _ => Icons.notifications_none_rounded,
  };

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    AppNotification n,
  ) async {
    if (!n.isRead) {
      try {
        await ref.read(notificationsRepositoryProvider).markRead(n.id);
        ref.invalidate(notificationsProvider);
      } catch (_) {}
    }
    final route = n.route;
    if (route != null && context.mounted) context.push(route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () async {
                try {
                  await ref
                      .read(notificationsRepositoryProvider)
                      .markAllRead(ref.read(currentUserIdProvider).value!);
                  ref.invalidate(notificationsProvider);
                } catch (e) {
                  if (context.mounted) showSnack(context, friendlyError(e));
                }
              },
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: list.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(notificationsProvider),
        ),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.refresh(notificationsProvider.future),
          child: items.isEmpty
              ? ListView(
                  children: const [
                    EmptyState(
                      icon: Icons.notifications_none_rounded,
                      title: 'No notifications yet',
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final n = items[i];
                    // Unread: pale-orange card, bold title and a dot.
                    return Material(
                      color: n.isRead
                          ? AppColors.surface
                          : AppColors.primaryTint,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                        side: BorderSide(
                          color: n.isRead
                              ? AppColors.border
                              : AppColors.primary,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                        onTap: () => _open(context, ref, n),
                        leading: CircleAvatar(
                          backgroundColor: n.isRead
                              ? AppColors.primaryTint
                              : AppColors.surface,
                          child: Icon(
                            _icon(n.type),
                            color: AppColors.primaryInk,
                            size: 22,
                          ),
                        ),
                        title: Text(
                          n.title,
                          style: TextStyle(
                            fontWeight: n.isRead
                                ? FontWeight.w500
                                : FontWeight.w800,
                          ),
                        ),
                        subtitle: Text('${n.body}\n${timeAgo(n.createdAt)}'),
                        isThreeLine: true,
                        trailing: n.isRead
                            ? null
                            : const Icon(
                                Icons.circle,
                                size: 10,
                                color: AppColors.primaryInk,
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
