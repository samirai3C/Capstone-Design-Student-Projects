import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/formatters.dart';

enum LostFoundKind {
  lost('Lost'),
  found('Found');

  const LostFoundKind(this.label);
  final String label;
}

enum LostFoundStatus {
  open('Open'),
  resolved('Returned'),
  closed('Closed'),
  removed('Removed');

  const LostFoundStatus(this.label);
  final String label;
}

enum ClaimStatus {
  pending('Waiting for the finder'),
  accepted('Accepted'),
  rejected('Not accepted');

  const ClaimStatus(this.label);
  final String label;
}

/// Lost & Found categories (matches the check in migration 011).
enum LostFoundCategory {
  idCard('id_card', 'ID card', Icons.badge_outlined),
  keys('keys', 'Keys', Icons.key_rounded),
  wallet('wallet', 'Wallet', Icons.account_balance_wallet_outlined),
  phone('phone', 'Phone', Icons.smartphone_rounded),
  electronics('electronics', 'Electronics', Icons.headphones_rounded),
  bag('bag', 'Bag', Icons.backpack_outlined),
  books('books', 'Books & notes', Icons.menu_book_rounded),
  clothing('clothing', 'Clothing', Icons.checkroom_rounded),
  other('other', 'Other', Icons.category_outlined);

  const LostFoundCategory(this.db, this.label, this.icon);
  final String db;
  final String label;
  final IconData icon;

  static LostFoundCategory fromDb(String v) =>
      values.firstWhere((c) => c.db == v, orElse: () => other);
}

class LostFoundPost {
  const LostFoundPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.kind,
    required this.category,
    required this.title,
    required this.description,
    required this.location,
    required this.happenedOn,
    required this.status,
    required this.createdAt,
    this.authorAvatar,
    this.imagePath,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String? authorAvatar;
  final LostFoundKind kind;
  final LostFoundCategory category;
  final String title;
  final String description;
  final String location;
  final DateTime happenedOn;
  final String? imagePath;
  final LostFoundStatus status;
  final DateTime createdAt;

  bool get isOpen => status == LostFoundStatus.open;

  static const select =
      'id, author_id, kind, category, title, description, location, '
      'happened_on, image_path, status, created_at, '
      'author:profiles!author_id(full_name, avatar_url)';

  factory LostFoundPost.fromJson(Map<String, dynamic> j) {
    final author = j['author'] as Map<String, dynamic>?;
    return LostFoundPost(
      id: j['id'] as String,
      authorId: j['author_id'] as String,
      authorName: author?['full_name'] as String? ?? 'Student',
      authorAvatar: author?['avatar_url'] as String?,
      kind: LostFoundKind.values.byName(j['kind'] as String),
      category: LostFoundCategory.fromDb(j['category'] as String),
      title: j['title'] as String,
      description: j['description'] as String? ?? '',
      location: j['location'] as String,
      happenedOn: parseDbDate(j['happened_on'] as String),
      imagePath: j['image_path'] as String?,
      status: LostFoundStatus.values.byName(j['status'] as String),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    );
  }
}

class LostFoundClaim {
  const LostFoundClaim({
    required this.id,
    required this.postId,
    required this.claimantId,
    required this.claimantName,
    required this.message,
    required this.status,
    required this.createdAt,
    this.claimantAvatar,
    this.post,
  });

  final String id;
  final String postId;
  final String claimantId;
  final String claimantName;
  final String? claimantAvatar;
  final String message;
  final ClaimStatus status;
  final DateTime createdAt;

  /// Filled for "My claims" (the post the claim belongs to).
  final LostFoundPost? post;

  static const select =
      'id, post_id, claimant_id, message, status, created_at, '
      'claimant:profiles!claimant_id(full_name, avatar_url)';

  factory LostFoundClaim.fromJson(Map<String, dynamic> j) {
    final claimant = j['claimant'] as Map<String, dynamic>?;
    final post = j['post'] as Map<String, dynamic>?;
    return LostFoundClaim(
      id: j['id'] as String,
      postId: j['post_id'] as String,
      claimantId: j['claimant_id'] as String,
      claimantName: claimant?['full_name'] as String? ?? 'Student',
      claimantAvatar: claimant?['avatar_url'] as String?,
      message: j['message'] as String,
      status: ClaimStatus.values.byName(j['status'] as String),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      post: post == null ? null : LostFoundPost.fromJson(post),
    );
  }
}

/// Values entered in the "Post" form.
class LostFoundDraft {
  const LostFoundDraft({
    required this.kind,
    required this.category,
    required this.title,
    required this.description,
    required this.location,
    required this.happenedOn,
    this.photo,
    this.secretDetail,
  });

  final LostFoundKind kind;
  final LostFoundCategory category;
  final String title;
  final String description;
  final String location;
  final DateTime happenedOn;
  final Uint8List? photo;
  final String? secretDetail;
}

class LostFoundRepository {
  LostFoundRepository(this._client);

  final SupabaseClient _client;
  static const _bucket = 'lost-found-images';

  String publicUrl(String path) =>
      _client.storage.from(_bucket).getPublicUrl(path);

  /// Open posts at the user's university (RLS limits the university).
  Future<List<LostFoundPost>> fetchOpen({
    required LostFoundKind kind,
    LostFoundCategory? category,
    String query = '',
  }) async {
    var q = _client
        .from('lost_found_posts')
        .select(LostFoundPost.select)
        .eq('status', 'open')
        .eq('kind', kind.name);
    if (category != null) q = q.eq('category', category.db);
    final text = query.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
    if (text.isNotEmpty) {
      q = q.or(
        'title.ilike.%$text%,description.ilike.%$text%,location.ilike.%$text%',
      );
    }
    final rows = await q.order('created_at', ascending: false).limit(100);
    return rows.map(LostFoundPost.fromJson).toList();
  }

  Future<LostFoundPost?> fetchPost(String id) async {
    final row = await _client
        .from('lost_found_posts')
        .select(LostFoundPost.select)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : LostFoundPost.fromJson(row);
  }

  Future<List<LostFoundPost>> fetchMine(String userId) async {
    final rows = await _client
        .from('lost_found_posts')
        .select(LostFoundPost.select)
        .eq('author_id', userId)
        .neq('status', 'removed')
        .order('created_at', ascending: false);
    return rows.map(LostFoundPost.fromJson).toList();
  }

  /// The author's own hidden detail (null for everyone else).
  Future<String?> fetchSecret(String postId) async =>
      await _client.rpc('lost_found_secret', params: {'p_post_id': postId})
          as String?;

  /// Claims on a post (author sees all, others only their own).
  Future<List<LostFoundClaim>> fetchClaims(String postId) async {
    final rows = await _client
        .from('lost_found_claims')
        .select(LostFoundClaim.select)
        .eq('post_id', postId)
        .order('created_at', ascending: true);
    return rows.map(LostFoundClaim.fromJson).toList();
  }

  Future<List<LostFoundClaim>> fetchMyClaims(String userId) async {
    final rows = await _client
        .from('lost_found_claims')
        .select(
          '${LostFoundClaim.select}, '
          'post:lost_found_posts!post_id(${LostFoundPost.select})',
        )
        .eq('claimant_id', userId)
        .order('created_at', ascending: false);
    return rows.map(LostFoundClaim.fromJson).toList();
  }

  Future<String> create(String userId, LostFoundDraft d) async {
    String? path;
    if (d.photo != null) {
      path = '$userId/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            d.photo!,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
    }
    try {
      return await _client.rpc(
        'create_lost_found_post',
        params: {
          'p_kind': d.kind.name,
          'p_category': d.category.db,
          'p_title': d.title.trim(),
          'p_description': d.description.trim(),
          'p_location': d.location.trim(),
          'p_happened_on': toDbDate(d.happenedOn),
          'p_image_path': path,
          'p_secret_detail': d.kind == LostFoundKind.found
              ? d.secretDetail
              : null,
        },
      ) as String;
    } catch (_) {
      // Don't leave an orphaned photo behind.
      if (path != null) await _client.storage.from(_bucket).remove([path]);
      rethrow;
    }
  }

  /// "This is mine" / "I found this". Returns a chat id for lost posts.
  Future<String?> respond(String postId, String message) async =>
      await _client.rpc(
        'respond_to_lost_found',
        params: {'p_post_id': postId, 'p_message': message.trim()},
      ) as String?;

  /// Accept or reject a claim. Accepting returns the new chat id.
  Future<String?> answerClaim(String claimId, {required bool accept}) async =>
      await _client.rpc(
        'respond_lost_found_claim',
        params: {'p_claim_id': claimId, 'p_accept': accept},
      ) as String?;

  Future<void> setStatus(String postId, LostFoundStatus status) => _client.rpc(
    'set_lost_found_status',
    params: {'p_post_id': postId, 'p_status': status.name},
  );
}
