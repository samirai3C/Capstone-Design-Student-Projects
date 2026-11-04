import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../../chat/providers/chat_providers.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../verification/presentation/verification_banner.dart';
import '../data/lost_found_repository.dart';
import '../providers/lost_found_providers.dart';
import 'lost_found_widgets.dart';

class LostFoundDetailScreen extends ConsumerWidget {
  const LostFoundDetailScreen({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final post = ref.watch(lostFoundPostProvider(postId));
    return post.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          error: e,
          onRetry: () => ref.invalidate(lostFoundPostProvider(postId)),
        ),
      ),
      data: (p) => p == null
          ? Scaffold(
              appBar: AppBar(),
              body: const EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Post not found',
                message: 'It may have been closed or removed.',
              ),
            )
          : _PostView(post: p),
    );
  }
}

class _PostView extends ConsumerWidget {
  const _PostView({required this.post});

  final LostFoundPost post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider).value;
    final isAdmin = ref.watch(currentProfileProvider).value?.isAdmin ?? false;
    final mine = post.authorId == me;
    final found = post.kind == LostFoundKind.found;

    return Scaffold(
      appBar: AppBar(
        title: Text(found ? 'Found item' : 'Lost item'),
        actions: [
          if (!mine)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'report') {
                  context.push(
                    Uri(
                      path: '/report',
                      queryParameters: {
                        'lostFound': post.id,
                        'user': post.authorId,
                        'about': 'Lost & Found: ${post.title}',
                      },
                    ).toString(),
                  );
                } else if (v == 'remove') {
                  _changeStatus(context, ref, post.id, LostFoundStatus.removed);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'report',
                  child: Text('Report post'),
                ),
                if (isAdmin && post.status != LostFoundStatus.removed)
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove post (admin)'),
                  ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => refreshLostFound(ref, postId: post.id),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: LostFoundPhoto(
                path: post.imagePath,
                category: post.category,
                iconSize: 90,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      KindBadge(kind: post.kind),
                      const SizedBox(width: 8),
                      Text(
                        post.category.label,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (!post.isOpen) PostStatusChip(status: post.status),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    post.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 14),
                  _Fact(
                    icon: Icons.location_on_outlined,
                    label: found ? 'Found at' : 'Lost at',
                    value: post.location,
                  ),
                  _Fact(
                    icon: Icons.event_outlined,
                    label: 'Date',
                    value: formatShortDate(post.happenedOn),
                  ),
                  if (post.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      post.description,
                      style: const TextStyle(fontSize: 15, height: 1.45),
                    ),
                  ],
                  const SizedBox(height: 16),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push('/users/${post.authorId}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          UserAvatar(
                            name: post.authorName,
                            url: post.authorAvatar,
                            radius: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              mine
                                  ? 'Posted by you · ${timeAgo(post.createdAt)}'
                                  : 'Posted by ${post.authorName} · ${timeAgo(post.createdAt)}',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (mine)
                    _AuthorSection(post: post)
                  else
                    _VisitorSection(post: post),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _changeStatus(
  BuildContext context,
  WidgetRef ref,
  String postId,
  LostFoundStatus status,
) async {
  final (title, message, action) = switch (status) {
    LostFoundStatus.resolved => (
      'Mark as returned?',
      'The post closes and waiting claims are answered automatically.',
      'Mark returned',
    ),
    LostFoundStatus.removed => (
      'Remove this post?',
      'The author is notified. This cannot be undone.',
      'Remove',
    ),
    _ => (
      'Close this post?',
      'It will no longer appear in Lost & Found.',
      'Close post',
    ),
  };
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await ref.read(lostFoundRepositoryProvider).setStatus(postId, status);
    refreshLostFound(ref, postId: postId);
    if (context.mounted) {
      showSnack(
        context,
        status == LostFoundStatus.resolved
            ? 'Great, glad it found its way home!'
            : status == LostFoundStatus.removed
            ? 'Post removed.'
            : 'Post closed.',
      );
    }
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e));
  }
}

/// Opens the chat about [postId] with [otherUserId] (or the only one).
Future<void> _openChat(
  BuildContext context,
  WidgetRef ref,
  String postId, {
  String? otherUserId,
}) async {
  try {
    final chats = await ref.read(chatRepositoryProvider).fetchConversations();
    final chat = chats
        .where(
          (c) =>
              c.lostFoundPostId == postId &&
              (otherUserId == null || c.otherUserId == otherUserId),
        )
        .firstOrNull;
    if (!context.mounted) return;
    if (chat == null) {
      showSnack(context, 'Chat not found.');
    } else {
      context.push('/chats/${chat.id}');
    }
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e));
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primaryInk),
        const SizedBox(width: 8),
        Text(
          '$label  ',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Someone else's post: "This is mine" / "I found this", or my claim status.
// ---------------------------------------------------------------------------
class _VisitorSection extends ConsumerWidget {
  const _VisitorSection({required this.post});

  final LostFoundPost post;

  Future<void> _respond(BuildContext context, WidgetRef ref) async {
    if (!await ensureVerified(context, ref) || !context.mounted) return;
    final found = post.kind == LostFoundKind.found;
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RespondSheet(found: found),
    );
    if (message == null || !context.mounted) return;
    try {
      final chatId = await ref
          .read(lostFoundRepositoryProvider)
          .respond(post.id, message);
      refreshLostFound(ref, postId: post.id);
      ref.invalidate(conversationsProvider);
      if (!context.mounted) return;
      if (chatId != null) {
        showSnack(context, 'Message sent. You can keep chatting here.');
        context.push('/chats/$chatId');
      } else {
        showSnack(
          context,
          'Claim sent. The finder will check your description.',
        );
      }
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final claims = ref.watch(lostFoundClaimsProvider(post.id));
    final me = ref.watch(currentUserIdProvider).value;
    final myClaim = claims.value?.where((c) => c.claimantId == me).firstOrNull;
    final found = post.kind == LostFoundKind.found;

    if (claims.isLoading && !claims.hasValue) return const LoadingView();

    if (myClaim != null) {
      final accepted = myClaim.status == ClaimStatus.accepted;
      return _Panel(
        icon: accepted
            ? Icons.check_circle_outline_rounded
            : myClaim.status == ClaimStatus.rejected
            ? Icons.cancel_outlined
            : Icons.hourglass_top_rounded,
        title: found ? 'Your claim: ${myClaim.status.label}' : 'You replied',
        message: myClaim.message,
        action: accepted
            ? FilledButton.icon(
                key: const Key('lf-open-chat'),
                onPressed: () => _openChat(context, ref, post.id),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: Text(found ? 'Chat with the finder' : 'Open chat'),
              )
            : null,
      );
    }

    if (!post.isOpen) {
      return const _Panel(
        icon: Icons.lock_outline_rounded,
        title: 'This post is closed',
        message: 'It no longer accepts claims or replies.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const Key('lf-respond'),
          onPressed: () => _respond(context, ref),
          icon: Icon(
            found
                ? Icons.back_hand_outlined
                : Icons.volunteer_activism_outlined,
          ),
          label: Text(found ? 'This is mine' : 'I found this'),
        ),
        const SizedBox(height: 8),
        Text(
          found
              ? 'Describe the item so the finder can check it is really yours. '
                    'If they accept, a chat opens to arrange the handover.'
              : 'Send a message to the owner. A chat opens so you can arrange the handover.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _RespondSheet extends StatefulWidget {
  const _RespondSheet({required this.found});

  final bool found;

  @override
  State<_RespondSheet> createState() => _RespondSheetState();
}

class _RespondSheetState extends State<_RespondSheet> {
  final _formKey = GlobalKey<FormState>();
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.found ? 'Prove it is yours' : 'Tell the owner',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            widget.found
                ? 'Describe something only the owner would know: colour, '
                      'stickers, what is inside, the lock screen…'
                : 'Where did you see or find it? Where is it now?',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('lf-respond-message'),
            controller: _message,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: widget.found
                  ? 'e.g. It has a cat sticker inside and my student ID'
                  : 'e.g. I found it in room 204, it\'s at the library desk now',
              counterText: '',
            ),
            validator: (v) => (v?.trim().length ?? 0) < 5
                ? 'Please write at least 5 characters'
                : null,
          ),
          const SizedBox(height: 14),
          FilledButton(
            key: const Key('lf-respond-send'),
            onPressed: () {
              if (_formKey.currentState!.validate()) {
                Navigator.pop(context, _message.text.trim());
              }
            },
            child: Text(widget.found ? 'Send claim' : 'Send message'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// My own post: hidden detail, claims / replies, close actions.
// ---------------------------------------------------------------------------
class _AuthorSection extends ConsumerWidget {
  const _AuthorSection({required this.post});

  final LostFoundPost post;

  Future<void> _answer(
    BuildContext context,
    WidgetRef ref,
    LostFoundClaim claim, {
    required bool accept,
  }) async {
    try {
      final chatId = await ref
          .read(lostFoundRepositoryProvider)
          .answerClaim(claim.id, accept: accept);
      refreshLostFound(ref, postId: post.id);
      ref.invalidate(conversationsProvider);
      if (!context.mounted) return;
      if (chatId != null) {
        showSnack(context, 'Claim accepted. Arrange the handover in the chat.');
        context.push('/chats/$chatId');
      } else {
        showSnack(context, 'Claim rejected.');
      }
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = post.kind == LostFoundKind.found;
    final claims = ref.watch(lostFoundClaimsProvider(post.id));
    final secret = found
        ? ref.watch(lostFoundSecretProvider(post.id)).value
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (secret != null)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  color: AppColors.primaryInk,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Hidden detail (only you see this)\n',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        TextSpan(
                          text: secret,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Text(
          found ? 'Claims' : 'Replies',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        claims.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(lostFoundClaimsProvider(post.id)),
          ),
          data: (list) => list.isEmpty
              ? Text(
                  found
                      ? 'No claims yet. You will get a notification when the owner claims it.'
                      : 'No replies yet. You will get a notification when someone finds it.',
                  style: const TextStyle(color: AppColors.textSecondary),
                )
              : Column(
                  children: [
                    for (final c in list)
                      _ClaimCard(
                        claim: c,
                        canAnswer: found && post.isOpen,
                        onAccept: () => _answer(context, ref, c, accept: true),
                        onReject: () => _answer(context, ref, c, accept: false),
                        onChat: () => _openChat(
                          context,
                          ref,
                          post.id,
                          otherUserId: c.claimantId,
                        ),
                      ),
                  ],
                ),
        ),
        if (post.isOpen) ...[
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('lf-mark-returned'),
            onPressed: () =>
                _changeStatus(context, ref, post.id, LostFoundStatus.resolved),
            icon: const Icon(Icons.task_alt_rounded),
            label: Text(found ? 'Returned to the owner' : 'I got it back'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('lf-close'),
            onPressed: () =>
                _changeStatus(context, ref, post.id, LostFoundStatus.closed),
            child: const Text('Close post'),
          ),
          const SizedBox(height: 8),
          const Text(
            'Open posts close automatically after 30 days.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _ClaimCard extends StatelessWidget {
  const _ClaimCard({
    required this.claim,
    required this.canAnswer,
    required this.onAccept,
    required this.onReject,
    required this.onChat,
  });

  final LostFoundClaim claim;
  final bool canAnswer;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final pending = claim.status == ClaimStatus.pending;
    final accepted = claim.status == ClaimStatus.accepted;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                name: claim.claimantName,
                url: claim.claimantAvatar,
                radius: 16,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  claim.claimantName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                pending ? timeAgo(claim.createdAt) : claim.status.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: accepted
                      ? AppColors.success
                      : pending
                      ? AppColors.textSecondary
                      : AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(claim.message, style: const TextStyle(height: 1.4)),
          if (pending && canAnswer) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('lf-reject-${claim.id}'),
                    onPressed: onReject,
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: Key('lf-accept-${claim.id}'),
                    onPressed: onAccept,
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
          if (accepted) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onChat,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Open chat'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surfaceGrey,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.primaryInk),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(message, style: const TextStyle(color: AppColors.textSecondary)),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}
