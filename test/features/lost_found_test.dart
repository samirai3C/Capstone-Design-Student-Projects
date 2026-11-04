import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/features/lost_found/data/lost_found_repository.dart';
import 'package:borrowsafe/shared/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeLostFoundRepository lostFound;

  setUp(() {
    lostFound = FakeLostFoundRepository()
      ..posts.addAll([
        testLostFoundPost(
          id: 'lf-1',
          kind: LostFoundKind.found,
          title: 'Brown leather wallet',
        ),
        testLostFoundPost(
          id: 'lf-2',
          kind: LostFoundKind.lost,
          title: 'Blue umbrella',
          category: LostFoundCategory.other,
        ),
        testLostFoundPost(
          id: 'lf-3',
          kind: LostFoundKind.lost,
          title: 'Dorm room keys',
          category: LostFoundCategory.keys,
        ),
      ]);
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    VerificationStatus status = VerificationStatus.verified,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeOverrides(
          FakeAuthRepository(
            userId: 'user-1',
            profile: testProfile(status: status),
          ),
          lostFound: lostFound,
        ),
        child: const BorrowSafeApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lost & Found'));
    await tester.pumpAndSettle();
  }

  /// Scrolls the post form until [key] is built and visible.
  Future<void> scrollFormTo(
    WidgetTester tester,
    String key, {
    bool up = false,
  }) async {
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      up ? -150 : 150,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPost(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('tab lists lost or found posts, with category and search', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Blue umbrella'), findsOneWidget);
    expect(find.text('Dorm room keys'), findsOneWidget);
    expect(find.text('Brown leather wallet'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Keys'));
    await tester.pumpAndSettle();
    expect(find.text('Dorm room keys'), findsOneWidget);
    expect(find.text('Blue umbrella'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('lost-found-search')), 'umb');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Blue umbrella'), findsOneWidget);
    expect(find.text('Dorm room keys'), findsNothing);
    await tester.enterText(find.byKey(const Key('lost-found-search')), '');
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Found').first);
    await tester.pumpAndSettle();
    expect(find.text('Brown leather wallet'), findsOneWidget);
    expect(find.text('Blue umbrella'), findsNothing);
  });

  testWidgets('post a found item with a hidden detail only the author sees', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('lost-found-post')));
    await tester.pumpAndSettle();
    expect(find.text('Post a lost item'), findsOneWidget);

    await tester.tap(find.text('I found something'));
    await tester.pumpAndSettle();
    expect(find.text('Post a found item'), findsOneWidget);

    // Missing fields are explained.
    await scrollFormTo(tester, 'lf-form-submit');
    await tester.tap(find.byKey(const Key('lf-form-submit')));
    await tester.pumpAndSettle();
    expect(lostFound.created, isEmpty);
    await scrollFormTo(tester, 'lf-form-title', up: true);
    expect(find.text('Please enter at least 3 characters'), findsOneWidget);
    await scrollFormTo(tester, 'lf-form-category', up: true);
    expect(find.text('Choose a category'), findsWidgets);
    await tester.tap(find.byKey(const Key('lf-form-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phone').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('lf-form-title')),
      'Black iPhone 15',
    );
    await scrollFormTo(tester, 'lf-form-location');
    await tester.tap(find.widgetWithText(ActionChip, 'Student Center'));
    await tester.pumpAndSettle();
    await scrollFormTo(tester, 'lf-form-secret');
    await tester.enterText(
      find.byKey(const Key('lf-form-secret')),
      'Lock screen shows a golden retriever',
    );
    await scrollFormTo(tester, 'lf-form-submit');
    await tester.tap(find.byKey(const Key('lf-form-submit')));
    await tester.pumpAndSettle();

    expect(lostFound.created, hasLength(1));
    final draft = lostFound.created.single;
    expect(draft.kind, LostFoundKind.found);
    expect(draft.category, LostFoundCategory.phone);
    expect(draft.location, 'Student Center');
    // Opened the new post: the author sees the hidden detail.
    expect(find.text('Found item'), findsOneWidget);
    expect(
      find.textContaining(
        'Lock screen shows a golden retriever',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.text('Claims'), findsOneWidget);
  });

  testWidgets('claiming a found item waits for the finder', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Found').first);
    await tester.pumpAndSettle();
    await openPost(tester, 'Brown leather wallet');
    // A visitor never sees the hidden detail.
    expect(find.textContaining('Hidden detail'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('lf-respond')));
    await tester.tap(find.byKey(const Key('lf-respond')));
    await tester.pumpAndSettle();
    expect(find.text('Prove it is yours'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lf-respond-send')));
    await tester.pumpAndSettle();
    expect(find.text('Please write at least 5 characters'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('lf-respond-message')),
      'There is a cat sticker inside',
    );
    await tester.tap(find.byKey(const Key('lf-respond-send')));
    await tester.pumpAndSettle();
    expect(lostFound.claims.single.status, ClaimStatus.pending);
    expect(find.text('Your claim: Waiting for the finder'), findsOneWidget);
    expect(find.byKey(const Key('lf-respond')), findsNothing);
  });

  testWidgets('"I found this" on a lost post opens the chat', (tester) async {
    await pumpApp(tester);
    await openPost(tester, 'Blue umbrella');
    await tester.ensureVisible(find.byKey(const Key('lf-respond')));
    await tester.tap(find.byKey(const Key('lf-respond')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('lf-respond-message')),
      'It is at the Student Center desk',
    );
    await tester.tap(find.byKey(const Key('lf-respond-send')));
    await tester.pumpAndSettle();
    expect(lostFound.claims.single.status, ClaimStatus.accepted);
    expect(find.text('Chat about chat-lf'), findsOneWidget);
    expect(find.text('View post'), findsOneWidget);
  });

  testWidgets('finder rejects a claim and marks the item returned', (
    tester,
  ) async {
    lostFound.posts[0] = testLostFoundPost(
      id: 'lf-1',
      authorId: 'user-1',
      kind: LostFoundKind.found,
    );
    lostFound.secrets['lf-1'] = 'Cat sticker inside';
    lostFound.claims.add(
      LostFoundClaim(
        id: 'claim-9',
        postId: 'lf-1',
        claimantId: 'user-9',
        claimantName: 'Jiho Lee',
        message: 'That wallet is mine, it is brown',
        status: ClaimStatus.pending,
        createdAt: DateTime.now(),
      ),
    );
    await pumpApp(tester);
    await tester.tap(find.byTooltip('My posts and claims'));
    await tester.pumpAndSettle();
    await openPost(tester, 'Brown leather wallet');

    expect(
      find.textContaining('Cat sticker inside', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Jiho Lee'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('lf-reject-claim-9')));
    await tester.tap(find.byKey(const Key('lf-reject-claim-9')));
    await tester.pumpAndSettle();
    expect(lostFound.claims.single.status, ClaimStatus.rejected);
    expect(find.text('Not accepted'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('lf-mark-returned')));
    await tester.tap(find.byKey(const Key('lf-mark-returned')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark returned'));
    await tester.pumpAndSettle();
    expect(lostFound.statusChanges.single, ('lf-1', LostFoundStatus.resolved));
    expect(find.text('Returned'), findsOneWidget);
    expect(find.byKey(const Key('lf-mark-returned')), findsNothing);
  });

  testWidgets('unverified students cannot post', (tester) async {
    await pumpApp(tester, status: VerificationStatus.unverified);
    await tester.tap(find.byKey(const Key('lost-found-post')));
    await tester.pumpAndSettle();
    expect(find.text('Verified students only'), findsOneWidget);
    expect(find.byKey(const Key('lf-form-submit')), findsNothing);
  });
}
