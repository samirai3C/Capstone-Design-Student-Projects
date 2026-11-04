import 'package:supabase_flutter/supabase_flutter.dart';

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.itemTitle,
    required this.otherUserId,
    required this.otherUserName,
    required this.lastMessageAt,
    required this.unreadCount,
    this.itemId,
    this.lostFoundPostId,
    this.lostFoundImagePath,
    this.itemImagePath,
    this.otherUserAvatar,
    this.lastMessage,
  });

  final String id;

  /// Exactly one of [itemId] (a listing) and [lostFoundPostId] is set.
  final String? itemId;
  final String? lostFoundPostId;
  final String? lostFoundImagePath;
  final String itemTitle;
  final String? itemImagePath;
  final String otherUserId;
  final String otherUserName;
  final String? otherUserAvatar;
  final String? lastMessage;
  final DateTime lastMessageAt;
  final int unreadCount;

  factory ConversationSummary.fromJson(Map<String, dynamic> j) =>
      ConversationSummary(
        id: j['id'] as String,
        itemId: j['item_id'] as String?,
        lostFoundPostId: j['lost_found_post_id'] as String?,
        lostFoundImagePath: j['lost_found_image_path'] as String?,
        itemTitle: j['item_title'] as String,
        itemImagePath: j['item_image_path'] as String?,
        otherUserId: j['other_user_id'] as String,
        otherUserName: j['other_user_name'] as String,
        otherUserAvatar: j['other_user_avatar'] as String?,
        lastMessage: j['last_message'] as String?,
        lastMessageAt: DateTime.parse(j['last_message_at'] as String).toLocal(),
        unreadCount: j['unread_count'] as int,
      );
}

class ConversationDetails {
  const ConversationDetails({
    required this.id,
    required this.itemTitle,
    required this.otherUserName,
    required this.otherUserVerified,
    required this.iAmLender,
    this.itemId,
    this.lostFoundPostId,
    this.lostFoundImagePath,
    this.itemImagePath,
    this.otherUserAvatar,
  });

  final String id;

  /// Exactly one of [itemId] (a listing) and [lostFoundPostId] is set.
  final String? itemId;
  final String? lostFoundPostId;
  final String? lostFoundImagePath;
  final String itemTitle;
  final String? itemImagePath;
  final String otherUserName;
  final String? otherUserAvatar;
  final bool otherUserVerified;
  final bool iAmLender;

  factory ConversationDetails.fromJson(Map<String, dynamic> j) =>
      ConversationDetails(
        id: j['id'] as String,
        itemId: j['item_id'] as String?,
        lostFoundPostId: j['lost_found_post_id'] as String?,
        lostFoundImagePath: j['lost_found_image_path'] as String?,
        itemTitle: j['item_title'] as String,
        itemImagePath: j['item_image_path'] as String?,
        otherUserName: j['other_user_name'] as String,
        otherUserAvatar: j['other_user_avatar'] as String?,
        otherUserVerified: j['other_user_verified'] as bool,
        iAmLender: j['i_am_lender'] as bool,
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.readAt,
  });

  final String id;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    senderId: j['sender_id'] as String,
    body: j['body'] as String,
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    readAt: j['read_at'] == null
        ? null
        : DateTime.parse(j['read_at'] as String).toLocal(),
  );
}

class ChatRepository {
  ChatRepository(this._client);

  final SupabaseClient _client;

  Future<List<ConversationSummary>> fetchConversations() async {
    final rows = await _client.rpc('my_conversations') as List;
    return rows
        .map((r) => ConversationSummary.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<ConversationDetails?> fetchDetails(String conversationId) async {
    final rows = await _client.rpc(
      'conversation_details',
      params: {'p_conversation_id': conversationId},
    ) as List;
    return rows.isEmpty
        ? null
        : ConversationDetails.fromJson(rows.first as Map<String, dynamic>);
  }

  /// Opens (or creates) the chat with an item's owner.
  Future<String> openForItem(String itemId) async => await _client.rpc(
    'get_or_create_conversation',
    params: {'p_item_id': itemId},
  ) as String;

  /// Opens (or creates) the chat between a borrowing's borrower and lender.
  Future<String> openForBorrowing(String borrowingId) async =>
      await _client.rpc(
        'conversation_for_borrowing',
        params: {'p_borrowing_id': borrowingId},
      ) as String;

  /// Live list of messages in a conversation (Supabase Realtime + RLS).
  Stream<List<ChatMessage>> messages(String conversationId) => _client
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conversationId)
      .order('created_at', ascending: true)
      .map((rows) => rows.map(ChatMessage.fromJson).toList());

  Future<void> send({
    required String conversationId,
    required String senderId,
    required String body,
  }) => _client.from('messages').insert({
    'conversation_id': conversationId,
    'sender_id': senderId,
    'body': body.trim(),
  });

  Future<void> markRead(String conversationId) => _client.rpc(
    'mark_conversation_read',
    params: {'p_conversation_id': conversationId},
  );

  /// Calls [onMessage] for every new message the user can see; returns a
  /// function that stops watching.
  void Function() watchIncoming(String userId, void Function() onMessage) {
    final channel = _client
        .channel('messages-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (_) => onMessage(),
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }
}
