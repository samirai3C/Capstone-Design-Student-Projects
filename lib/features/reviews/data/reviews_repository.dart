import 'package:supabase_flutter/supabase_flutter.dart';

class Review {
  const Review({
    required this.id,
    required this.borrowingId,
    required this.reviewerId,
    required this.reviewerName,
    required this.revieweeId,
    required this.rating,
    required this.createdAt,
    this.reviewerAvatar,
    this.comment,
  });

  final String id;
  final String borrowingId;
  final String reviewerId;
  final String reviewerName;
  final String? reviewerAvatar;
  final String revieweeId;
  final int rating;
  final String? comment;
  final DateTime createdAt;

  static const select =
      '*, reviewer:profiles!reviewer_id(full_name, avatar_url)';

  factory Review.fromJson(Map<String, dynamic> j) => Review(
    id: j['id'] as String,
    borrowingId: j['borrowing_id'] as String,
    reviewerId: j['reviewer_id'] as String,
    reviewerName:
        (j['reviewer'] as Map<String, dynamic>)['full_name'] as String,
    reviewerAvatar:
        (j['reviewer'] as Map<String, dynamic>)['avatar_url'] as String?,
    revieweeId: j['reviewee_id'] as String,
    rating: j['rating'] as int,
    comment: j['comment'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
  );
}

class ReviewsRepository {
  ReviewsRepository(this._client);

  final SupabaseClient _client;

  Future<List<Review>> forUser(String userId) async {
    final rows = await _client
        .from('reviews')
        .select(Review.select)
        .eq('reviewee_id', userId)
        .order('created_at', ascending: false);
    return rows.map(Review.fromJson).toList();
  }

  Future<List<Review>> forBorrowing(String borrowingId) async {
    final rows = await _client
        .from('reviews')
        .select(Review.select)
        .eq('borrowing_id', borrowingId)
        .order('created_at', ascending: true);
    return rows.map(Review.fromJson).toList();
  }

  /// RLS only allows this for participants of a completed borrowing,
  /// once per person, and never for yourself.
  Future<void> create({
    required String borrowingId,
    required String reviewerId,
    required String revieweeId,
    required int rating,
    String? comment,
  }) => _client.from('reviews').insert({
    'borrowing_id': borrowingId,
    'reviewer_id': reviewerId,
    'reviewee_id': revieweeId,
    'rating': rating,
    'comment': (comment == null || comment.trim().isEmpty)
        ? null
        : comment.trim(),
  });
}
