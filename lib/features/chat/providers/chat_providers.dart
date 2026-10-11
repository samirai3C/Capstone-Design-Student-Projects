import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.watch(supabaseClientProvider)),
);

final conversationsProvider = FutureProvider<List<ConversationSummary>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return const [];
  return ref.watch(chatRepositoryProvider).fetchConversations();
});

/// Total unread messages, shown as a badge on the Chats tab.
final unreadMessagesProvider = Provider<int>(
  (ref) => (ref.watch(conversationsProvider).value ?? const []).fold(
    0,
    (sum, c) => sum + c.unreadCount,
  ),
);

final conversationDetailsProvider =
    FutureProvider.family<ConversationDetails?, String>(
      (ref, id) => ref.watch(chatRepositoryProvider).fetchDetails(id),
    );

final messagesProvider = StreamProvider.family<List<ChatMessage>, String>(
  (ref, id) => ref.watch(chatRepositoryProvider).messages(id),
);

/// Refreshes the conversation list whenever a new message arrives.
final chatLiveUpdatesProvider = Provider<void>((ref) {
  final userId = ref.watch(currentUserIdProvider).value;
  if (userId == null) return;
  final repo = ref.watch(chatRepositoryProvider);
  final stop = repo.watchIncoming(
    userId,
    () => ref.invalidate(conversationsProvider),
  );
  ref.onDispose(stop);
});
