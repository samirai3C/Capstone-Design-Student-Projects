import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../../lost_found/data/lost_found_repository.dart';
import '../../lost_found/presentation/lost_found_widgets.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../data/chat_repository.dart';
import '../providers/chat_providers.dart';

class ChatRoomScreen extends ConsumerStatefulWidget {
  const ChatRoomScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _input = TextEditingController();
  bool _sending = false;
  int _lastSeenCount = -1;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _markRead() async {
    try {
      await ref.read(chatRepositoryProvider).markRead(widget.conversationId);
      ref.invalidate(conversationsProvider);
    } catch (_) {
      // Not critical: unread counts will refresh next time.
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(chatRepositoryProvider)
          .send(
            conversationId: widget.conversationId,
            senderId: ref.read(currentUserIdProvider).value!,
            body: text,
          );
      _input.clear();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = ref
        .watch(conversationDetailsProvider(widget.conversationId))
        .value;
    final messages = ref.watch(messagesProvider(widget.conversationId));
    final myId = ref.watch(currentUserIdProvider).value;

    // Mark as read whenever new messages arrive while the room is open.
    final count = messages.value?.length ?? -1;
    if (count != _lastSeenCount && count >= 0) {
      _lastSeenCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: details == null
            ? const Text('Chat')
            : Row(
                children: [
                  Flexible(
                    child: Text(
                      details.otherUserName,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (details.otherUserVerified) ...[
                    const SizedBox(width: 4),
                    const VerifiedBadge(compact: true),
                  ],
                ],
              ),
      ),
      body: Column(
        children: [
          if (details != null) _ItemHeader(details: details),
          const Divider(),
          Expanded(
            child: messages.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () =>
                    ref.invalidate(messagesProvider(widget.conversationId)),
              ),
              data: (list) => list.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Say hello! Ask about the item or arrange where to meet on campus.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true, // newest at the bottom, keyboard-friendly
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final m = list[list.length - 1 - i];
                        final prev = list.length - 2 - i >= 0
                            ? list[list.length - 2 - i]
                            : null;
                        final showDay =
                            prev == null ||
                            !DateUtils.isSameDay(prev.createdAt, m.createdAt);
                        return Column(
                          children: [
                            if (showDay) _DayDivider(date: m.createdAt),
                            _Bubble(message: m, mine: m.senderId == myId),
                          ],
                        );
                      },
                    ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('chat-input'),
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: _input.text.trim().isEmpty || _sending
                        ? null
                        : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemHeader extends StatelessWidget {
  const _ItemHeader({required this.details});

  final ConversationDetails details;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push(
      details.lostFoundPostId != null
          ? '/lost-found/${details.lostFoundPostId}'
          : '/items/${details.itemId}',
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(
              dimension: 40,
              child: details.lostFoundPostId != null
                  ? LostFoundPhoto(
                      path: details.lostFoundImagePath,
                      category: LostFoundCategory.other,
                      iconSize: 18,
                    )
                  : ItemImage(
                      path: details.itemImagePath,
                      categorySlug: '',
                      iconSize: 18,
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              details.itemTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            details.lostFoundPostId != null
                ? (details.iAmLender ? 'Your post' : 'View post')
                : (details.iAmLender ? 'Your item' : 'View item'),
            style: const TextStyle(color: AppColors.primaryInk, fontSize: 13),
          ),
        ],
      ),
    ),
  );
}

class _DayDivider extends StatelessWidget {
  const _DayDivider({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      DateFormat('EEEE, MMM d').format(date),
      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final time = Text(
      DateFormat('HH:mm').format(message.createdAt),
      style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (mine) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (message.readAt != null)
                  const Text(
                    'Read',
                    style: TextStyle(fontSize: 10, color: AppColors.primaryInk),
                  ),
                time,
              ],
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.72,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: mine ? AppColors.primary : AppColors.surface,
                border: mine ? null : Border.all(color: AppColors.border),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(mine ? 20 : 6),
                  bottomRight: Radius.circular(mine ? 6 : 20),
                ),
              ),
              child: Text(
                message.body,
                style: TextStyle(
                  color: mine ? AppColors.onPrimary : AppColors.text,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
          ),
          if (!mine) ...[const SizedBox(width: 4), time],
        ],
      ),
    );
  }
}
