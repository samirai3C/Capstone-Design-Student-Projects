import 'dart:async';

import 'package:borrowsafe/core/deep_links/auth_links.dart';
import 'package:borrowsafe/features/auth/data/auth_repository.dart';
import 'package:borrowsafe/features/auth/providers/auth_providers.dart';
import 'package:borrowsafe/features/borrowing/data/borrowings_repository.dart';
import 'package:borrowsafe/features/borrowing/providers/borrowing_providers.dart';
import 'package:borrowsafe/features/chat/data/chat_repository.dart';
import 'package:borrowsafe/features/chat/providers/chat_providers.dart';
import 'package:borrowsafe/features/listings/data/explore_filters.dart';
import 'package:borrowsafe/features/lost_found/data/lost_found_repository.dart';
import 'package:borrowsafe/features/lost_found/providers/lost_found_providers.dart';
import 'package:borrowsafe/features/notifications/data/notifications_repository.dart';
import 'package:borrowsafe/features/notifications/providers/notifications_providers.dart';
import 'package:borrowsafe/features/reviews/data/reviews_repository.dart';
import 'package:borrowsafe/features/reviews/providers/reviews_providers.dart';
import 'package:borrowsafe/features/listings/data/items_repository.dart';
import 'package:borrowsafe/features/listings/providers/items_providers.dart';
import 'package:borrowsafe/features/verification/data/verification_repository.dart';
import 'package:borrowsafe/features/verification/providers/verification_providers.dart';
import 'package:borrowsafe/core/utils/formatters.dart';
import 'package:borrowsafe/shared/models/borrowing.dart';
import 'package:borrowsafe/shared/models/item.dart';
import 'package:borrowsafe/shared/models/profile.dart';
import 'package:borrowsafe/shared/models/university.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const kyungsung = University(id: 'uni-1', name: 'Kyungsung University');

Profile testProfile({
  VerificationStatus status = VerificationStatus.verified,
  bool admin = false,
}) => Profile(
  id: 'user-1',
  fullName: 'Minjun Kim',
  universityId: kyungsung.id,
  universityName: kyungsung.name,
  verificationStatus: status,
  isAdmin: admin,
  isRestricted: false,
);

/// In-memory stand-in for Supabase auth, so widget tests run offline.
class FakeAuthRepository implements AuthRepository {
  // ignore: prefer_initializing_formals
  FakeAuthRepository({String? userId, this.profile}) : _userId = userId;

  String? _userId;
  Profile? profile;
  final _changes = StreamController<String?>.broadcast();
  final signInCalls = <String>[];
  Object? signInError;
  SignUpResult signUpResult = SignUpResult.signedIn;
  final resendCalls = <String>[];
  final resetEmails = <String>[];
  final exchangedCodes = <String>[];
  final verifiedTokenHashes = <String>[];
  final updatedPasswords = <String>[];
  Object? exchangeError;
  Object? verifyError;

  @override
  String? get currentUserId => _userId;

  @override
  Stream<String?> get userIdChanges => _changes.stream;

  void _set(String? id) {
    _userId = id;
    _changes.add(id);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls.add(email);
    if (signInError != null) throw signInError!;
    _set(profile?.id ?? 'user-1');
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    required String universityId,
  }) async {
    if (signUpResult != SignUpResult.signedIn) return signUpResult;
    profile = Profile(
      id: 'new-user',
      fullName: fullName,
      universityId: universityId,
      universityName: kyungsung.name,
      verificationStatus: VerificationStatus.unverified,
      isAdmin: false,
      isRestricted: false,
    );
    _set('new-user');
    return SignUpResult.signedIn;
  }

  @override
  Future<void> resendVerificationEmail(String email) async =>
      resendCalls.add(email);

  @override
  Future<void> sendPasswordReset(String email) async => resetEmails.add(email);

  @override
  Future<void> exchangeResetCode(String code) async {
    if (exchangeError != null) throw exchangeError!;
    exchangedCodes.add(code);
    _set(profile?.id ?? 'user-1');
  }

  @override
  Future<void> verifyRecoveryToken(String tokenHash) async {
    if (verifyError != null) throw verifyError!;
    verifiedTokenHashes.add(tokenHash);
    _set(profile?.id ?? 'user-1');
  }

  @override
  Future<void> updatePassword(String newPassword) async =>
      updatedPasswords.add(newPassword);

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<List<University>> fetchUniversities() async => [kyungsung];

  @override
  Future<Profile?> fetchProfile(String userId) async => profile;

  @override
  Future<void> updateUniversity(String userId, String universityId) async {}
}

class FakeVerificationRepository implements VerificationRepository {
  VerificationRecord? latest;

  @override
  Future<VerificationRecord?> latestForUser(String userId) async => latest;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const electronics = Category(
  id: 'cat-el',
  slug: 'electronics',
  name: 'Electronics',
);
const photography = Category(
  id: 'cat-ph',
  slug: 'photography',
  name: 'Photography',
);
const books = Category(id: 'cat-bk', slug: 'books', name: 'Books');

Item testItem({
  String id = 'item-1',
  String title = 'Canon EOS Camera',
  String ownerId = 'owner-1',
  Category category = photography,
  int price = 5000,
  int deposit = 20000,
  int maxDays = 7,
  List<BookedRange> booked = const [],
  ItemStatus status = ItemStatus.active,
}) {
  final today = kstToday();
  return Item(
    id: id,
    ownerId: ownerId,
    category: category,
    title: title,
    description: 'Includes battery and case.',
    condition: ItemCondition.good,
    pricePerDay: price,
    depositAmount: deposit,
    pickupArea: 'Central Library',
    availableFrom: today.subtract(const Duration(days: 10)),
    availableUntil: today.add(const Duration(days: 60)),
    maxDays: maxDays,
    status: status,
    createdAt: DateTime.now().subtract(const Duration(hours: 3)),
    imagePaths: const [],
    owner: const OwnerSummary(
      id: 'owner-1',
      fullName: 'Seoyeon Park',
      isVerified: true,
      universityName: 'Kyungsung University',
      ratingAvg: 4.5,
      ratingCount: 2,
      completedCount: 3,
    ),
    booked: booked,
  );
}

/// In-memory items backend.
class FakeItemsRepository implements ItemsRepository {
  FakeItemsRepository(this.items);

  final List<Item> items;
  final favorites = <String>{};
  ExploreFilters? lastSearch;

  @override
  String publicUrl(String path) => 'https://example.invalid/$path';

  @override
  Future<List<Category>> fetchCategories() async => [
    electronics,
    photography,
    books,
  ];

  @override
  Future<List<Item>> fetchFeed({String? categoryId}) async => items
      .where(
        (i) =>
            i.status == ItemStatus.active &&
            (categoryId == null || i.category.id == categoryId),
      )
      .toList();

  @override
  Future<List<Item>> search(ExploreFilters f) async {
    lastSearch = f;
    return items.where((i) {
      final q = f.query.toLowerCase();
      return (q.isEmpty || i.title.toLowerCase().contains(q)) &&
          (!f.freeOnly || i.isFree) &&
          (f.categoryId == null || i.category.id == f.categoryId);
    }).toList();
  }

  @override
  Future<Item?> fetchItem(String id) async =>
      items.where((i) => i.id == id).firstOrNull;

  @override
  Future<List<Item>> fetchMyListings(String ownerId) async =>
      items.where((i) => i.ownerId == ownerId).toList();

  @override
  Future<Set<String>> fetchFavoriteIds(String userId) async => {...favorites};

  @override
  Future<void> setFavorite(String userId, String itemId, bool favorite) async =>
      favorite ? favorites.add(itemId) : favorites.remove(itemId);

  @override
  Future<List<Item>> fetchFavoriteItems(String userId) async =>
      items.where((i) => favorites.contains(i.id)).toList();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeBorrowingsRepository implements BorrowingsRepository {
  final borrowings = <Borrowing>[];
  final performed = <(String, BorrowingAction)>[];

  @override
  Future<List<Borrowing>> fetchMine(
    String userId, {
    required bool asLender,
  }) async => borrowings
      .where((b) => (asLender ? b.lender.id : b.borrower.id) == userId)
      .toList();

  @override
  Future<Borrowing?> fetch(String id) async =>
      borrowings.where((b) => b.id == id).firstOrNull;

  @override
  Future<void> perform(String borrowingId, BorrowingAction action) async =>
      performed.add((borrowingId, action));

  @override
  void Function() watch(String userId, void Function() onChange) => () {};

  final requests =
      <
        ({
          String itemId,
          DateTime start,
          DateTime end,
          PaymentMethod method,
          String? message,
        })
      >[];

  @override
  Future<String> createRequest({
    required String itemId,
    required DateTime start,
    required DateTime end,
    required PaymentMethod paymentMethod,
    String? message,
  }) async {
    requests.add((
      itemId: itemId,
      start: start,
      end: end,
      method: paymentMethod,
      message: message,
    ));
    return 'borrowing-1';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeChatRepository implements ChatRepository {
  final conversations = <ConversationSummary>[];

  @override
  Future<List<ConversationSummary>> fetchConversations() async => conversations;

  @override
  Future<ConversationDetails?> fetchDetails(String conversationId) async =>
      ConversationDetails(
        id: conversationId,
        itemTitle: 'Chat about $conversationId',
        otherUserName: 'Seoyeon Park',
        otherUserVerified: true,
        iAmLender: false,
        lostFoundPostId: conversationId == 'chat-lf' ? 'lf-1' : null,
        itemId: conversationId == 'chat-lf' ? null : 'item-1',
      );

  @override
  Stream<List<ChatMessage>> messages(String conversationId) =>
      Stream.value(const []);

  @override
  Future<void> markRead(String conversationId) async {}

  @override
  void Function() watchIncoming(String userId, void Function() onMessage) =>
      () {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeNotificationsRepository implements NotificationsRepository {
  final items = <AppNotification>[];
  final readIds = <String>[];

  @override
  Future<List<AppNotification>> fetch(String userId) async => [
    for (final n in items)
      readIds.contains(n.id)
          ? AppNotification(
              id: n.id,
              type: n.type,
              title: n.title,
              body: n.body,
              isRead: true,
              createdAt: n.createdAt,
              borrowingId: n.borrowingId,
              itemId: n.itemId,
              conversationId: n.conversationId,
            )
          : n,
  ];

  @override
  Future<void> markRead(String id) async => readIds.add(id);

  @override
  Future<void> markAllRead(String userId) async =>
      readIds.addAll(items.map((n) => n.id));

  @override
  void Function() watch(String userId, void Function(AppNotification) onNew) =>
      () {};
}

class FakeReviewsRepository implements ReviewsRepository {
  final reviews = <Review>[];
  final created =
      <
        ({String borrowingId, String revieweeId, int rating, String? comment})
      >[];

  @override
  Future<List<Review>> forUser(String userId) async =>
      reviews.where((r) => r.revieweeId == userId).toList();

  @override
  Future<List<Review>> forBorrowing(String borrowingId) async =>
      reviews.where((r) => r.borrowingId == borrowingId).toList();

  @override
  Future<void> create({
    required String borrowingId,
    required String reviewerId,
    required String revieweeId,
    required int rating,
    String? comment,
  }) async {
    created.add((
      borrowingId: borrowingId,
      revieweeId: revieweeId,
      rating: rating,
      comment: comment,
    ));
    reviews.add(
      Review(
        id: 'r-${reviews.length}',
        borrowingId: borrowingId,
        reviewerId: reviewerId,
        reviewerName: 'Me',
        revieweeId: revieweeId,
        rating: rating,
        comment: comment,
        createdAt: DateTime.now(),
      ),
    );
  }
}

List<Override> fakeOverrides(
  FakeAuthRepository auth, {
  FakeVerificationRepository? verification,
  FakeItemsRepository? items,
  FakeBorrowingsRepository? borrowings,
  FakeChatRepository? chat,
  FakeNotificationsRepository? notifications,
  FakeReviewsRepository? reviews,
  FakeLostFoundRepository? lostFound,
}) => [
  lostFoundRepositoryProvider.overrideWithValue(
    lostFound ?? FakeLostFoundRepository(),
  ),
  authLinkListenerProvider.overrideWithValue(null),
  notificationsRepositoryProvider.overrideWithValue(
    notifications ?? FakeNotificationsRepository(),
  ),
  reviewsRepositoryProvider.overrideWithValue(
    reviews ?? FakeReviewsRepository(),
  ),
  chatRepositoryProvider.overrideWithValue(chat ?? FakeChatRepository()),
  authRepositoryProvider.overrideWithValue(auth),
  verificationRepositoryProvider.overrideWithValue(
    verification ?? FakeVerificationRepository(),
  ),
  itemsRepositoryProvider.overrideWithValue(items ?? FakeItemsRepository([])),
  borrowingsRepositoryProvider.overrideWithValue(
    borrowings ?? FakeBorrowingsRepository(),
  ),
];

/// In-memory Lost & Found that mimics the database rules used by the UI.
class FakeLostFoundRepository implements LostFoundRepository {
  FakeLostFoundRepository({this.userId = 'user-1'});

  final String userId;
  final posts = <LostFoundPost>[];
  final claims = <LostFoundClaim>[];
  final secrets = <String, String>{};
  final created = <LostFoundDraft>[];
  final statusChanges = <(String, LostFoundStatus)>[];

  @override
  String publicUrl(String path) => 'https://example.test/$path';

  @override
  Future<List<LostFoundPost>> fetchOpen({
    required LostFoundKind kind,
    LostFoundCategory? category,
    String query = '',
  }) async => posts
      .where(
        (p) =>
            p.isOpen &&
            p.kind == kind &&
            (category == null || p.category == category) &&
            (query.isEmpty ||
                p.title.toLowerCase().contains(query.toLowerCase())),
      )
      .toList();

  @override
  Future<LostFoundPost?> fetchPost(String id) async =>
      posts.where((p) => p.id == id).firstOrNull;

  @override
  Future<List<LostFoundPost>> fetchMine(String userId) async =>
      posts.where((p) => p.authorId == userId).toList();

  @override
  Future<String?> fetchSecret(String postId) async {
    final post = await fetchPost(postId);
    return post?.authorId == userId ? secrets[postId] : null;
  }

  @override
  Future<List<LostFoundClaim>> fetchClaims(String postId) async {
    final post = await fetchPost(postId);
    return claims
        .where(
          (c) =>
              c.postId == postId &&
              (post?.authorId == userId || c.claimantId == userId),
        )
        .toList();
  }

  @override
  Future<List<LostFoundClaim>> fetchMyClaims(String userId) async => [
    for (final c in claims.where((c) => c.claimantId == userId))
      LostFoundClaim(
        id: c.id,
        postId: c.postId,
        claimantId: c.claimantId,
        claimantName: c.claimantName,
        message: c.message,
        status: c.status,
        createdAt: c.createdAt,
        post: posts.firstWhere((p) => p.id == c.postId),
      ),
  ];

  @override
  Future<String> create(String userId, LostFoundDraft d) async {
    created.add(d);
    final id = 'lf-${posts.length + 1}';
    posts.add(
      testLostFoundPost(
        id: id,
        authorId: userId,
        kind: d.kind,
        title: d.title,
        location: d.location,
        category: d.category,
      ),
    );
    if (d.secretDetail != null && d.secretDetail!.trim().isNotEmpty) {
      secrets[id] = d.secretDetail!.trim();
    }
    return id;
  }

  @override
  Future<String?> respond(String postId, String message) async {
    final post = (await fetchPost(postId))!;
    final lost = post.kind == LostFoundKind.lost;
    claims.add(
      LostFoundClaim(
        id: 'claim-${claims.length + 1}',
        postId: postId,
        claimantId: userId,
        claimantName: 'Minjun Kim',
        message: message,
        status: lost ? ClaimStatus.accepted : ClaimStatus.pending,
        createdAt: DateTime.now(),
      ),
    );
    return lost ? 'chat-lf' : null;
  }

  @override
  Future<String?> answerClaim(String claimId, {required bool accept}) async {
    final i = claims.indexWhere((c) => c.id == claimId);
    final c = claims[i];
    claims[i] = LostFoundClaim(
      id: c.id,
      postId: c.postId,
      claimantId: c.claimantId,
      claimantName: c.claimantName,
      message: c.message,
      status: accept ? ClaimStatus.accepted : ClaimStatus.rejected,
      createdAt: c.createdAt,
    );
    return accept ? 'chat-lf' : null;
  }

  @override
  Future<void> setStatus(String postId, LostFoundStatus status) async {
    statusChanges.add((postId, status));
    final i = posts.indexWhere((p) => p.id == postId);
    final p = posts[i];
    posts[i] = testLostFoundPost(
      id: p.id,
      authorId: p.authorId,
      kind: p.kind,
      title: p.title,
      location: p.location,
      category: p.category,
      status: status,
    );
  }
}

LostFoundPost testLostFoundPost({
  String id = 'lf-1',
  String authorId = 'owner-1',
  LostFoundKind kind = LostFoundKind.found,
  String title = 'Brown leather wallet',
  String location = 'Central Library',
  LostFoundCategory category = LostFoundCategory.wallet,
  LostFoundStatus status = LostFoundStatus.open,
}) => LostFoundPost(
  id: id,
  authorId: authorId,
  authorName: authorId == 'user-1' ? 'Minjun Kim' : 'Seoyeon Park',
  kind: kind,
  category: category,
  title: title,
  description: '',
  location: location,
  happenedOn: kstToday(),
  status: status,
  createdAt: DateTime.now().subtract(const Duration(hours: 2)),
);

/// Matches what Supabase throws for a wrong password.
const invalidCredentials = AuthException(
  'Invalid login credentials',
  statusCode: '400',
);

const lenderSummary = OwnerSummary(
  id: 'owner-1',
  fullName: 'Seoyeon Park',
  isVerified: true,
);
const borrowerSummary = OwnerSummary(
  id: 'user-1',
  fullName: 'Minjun Kim',
  isVerified: true,
);

Borrowing testBorrowing({
  String id = 'b-1',
  BorrowingStatus status = BorrowingStatus.pending,
  int pricePerDay = 5000,
  int deposit = 20000,
  OwnerSummary lender = lenderSummary,
  OwnerSummary borrower = borrowerSummary,
  DateTime? lenderHandoverAt,
  DateTime? borrowerHandoverAt,
  DateTime? borrowerReturnAt,
  DateTime? lenderReturnAt,
  DateTime? end,
}) {
  final today = kstToday();
  return Borrowing(
    id: id,
    item: const BorrowingItem(
      id: 'item-1',
      title: 'Canon EOS Camera',
      categorySlug: 'photography',
    ),
    borrower: borrower,
    lender: lender,
    startDate: today.add(const Duration(days: 1)),
    endDate: end ?? today.add(const Duration(days: 3)),
    days: 3,
    pricePerDay: pricePerDay,
    depositAmount: deposit,
    feeTotal: pricePerDay * 3,
    paymentMethodDb: pricePerDay == 0 ? 'free' : 'pay_at_handover',
    status: status,
    createdAt: DateTime.now(),
    message: 'For my photo club!',
    lenderHandoverAt: lenderHandoverAt,
    borrowerHandoverAt: borrowerHandoverAt,
    borrowerReturnAt: borrowerReturnAt,
    lenderReturnAt: lenderReturnAt,
  );
}
