import 'package:supabase_flutter/supabase_flutter.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.borrowingId,
    this.itemId,
    this.conversationId,
    this.lostFoundPostId,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;
  final String? borrowingId;
  final String? itemId;
  final String? conversationId;
  final String? lostFoundPostId;

  /// Where tapping the notification should go.
  String? get route {
    if (type.startsWith('verification')) return '/verify';
    if (conversationId != null) return '/chats/$conversationId';
    if (lostFoundPostId != null) return '/lost-found/$lostFoundPostId';
    if (borrowingId != null) return '/borrowings/$borrowingId';
    if (itemId != null) return '/items/$itemId';
    return null;
  }

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: j['id'] as String,
    type: j['type'] as String,
    title: j['title'] as String,
    body: j['body'] as String? ?? '',
    isRead: j['is_read'] as bool,
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    borrowingId: j['borrowing_id'] as String?,
    itemId: j['item_id'] as String?,
    conversationId: j['conversation_id'] as String?,
    lostFoundPostId: j['lost_found_post_id'] as String?,
  );
}

class NotificationsRepository {
  NotificationsRepository(this._client);

  final SupabaseClient _client;

  Future<List<AppNotification>> fetch(String userId) async {
    final rows = await _client
        .from('notifications')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(AppNotification.fromJson).toList();
  }

  Future<void> markRead(String id) =>
      _client.from('notifications').update({'is_read': true}).eq('id', id);

  Future<void> markAllRead(String userId) => _client
      .from('notifications')
      .update({'is_read': true})
      .eq('user_id', userId)
      .eq('is_read', false);

  /// Calls [onNew] with each new notification; returns a stop function.
  void Function() watch(String userId, void Function(AppNotification) onNew) {
    final channel = _client
        .channel('notifications-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (p) => onNew(AppNotification.fromJson(p.newRecord)),
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }
}
