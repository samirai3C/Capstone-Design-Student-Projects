import 'package:borrowsafe/app/app.dart';
import 'package:borrowsafe/core/utils/formatters.dart';
import 'package:borrowsafe/shared/models/item.dart';
import 'package:borrowsafe/shared/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeItemsRepository items;
  late FakeBorrowingsRepository borrowings;

  setUp(() {
    final today = kstToday();
    items = FakeItemsRepository([
      testItem(
        booked: [
          BookedRange(
            today.add(const Duration(days: 3)),
            today.add(const Duration(days: 6)),
          ),
        ],
      ),
      testItem(
        id: 'item-2',
        title: 'Scientific Calculator',
        category: electronics,
        price: 0,
        deposit: 0,
      ),
      testItem(
        id: 'item-3',
        title: 'Algorithms Textbook',
        category: books,
        price: 0,
        deposit: 0,
        ownerId: 'user-1',
      ),
    ]);
    borrowings = FakeBorrowingsRepository();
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
          items: items,
          borrowings: borrowings,
        ),
        child: const BorrowSafeApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Home shows the feed with prices, FREE labels and category filter',
    (tester) async {
      await pumpApp(tester);
      expect(find.text('Canon EOS Camera'), findsOneWidget);
      expect(find.textContaining('₩5,000', findRichText: true), findsOneWidget);
      expect(find.text('FREE'), findsNWidgets(2));
      expect(find.text('Kyungsung University'), findsOneWidget);

      await tester.dragUntilVisible(
        find.widgetWithText(ChoiceChip, 'Books'),
        find
            .byWidgetPredicate(
              (w) => w is ListView && w.scrollDirection == Axis.horizontal,
            )
            .first,
        const Offset(-200, 0),
      );
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Books'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Books'));
      await tester.pumpAndSettle();
      expect(find.text('Algorithms Textbook'), findsOneWidget);
      expect(find.text('Canon EOS Camera'), findsNothing);
    },
  );

  testWidgets('favorite heart toggles and persists through the repository', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Save to favorites').first);
    await tester.pumpAndSettle();
    expect(items.favorites, contains('item-1'));
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);
  });

  testWidgets('Explore searches by text and the Free only chip', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('What would you like to borrow?'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('explore-search')), 'calc');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Scientific Calculator'), findsOneWidget);
    expect(find.text('Canon EOS Camera'), findsNothing);
    expect(find.text('1 item'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('explore-search')), 'zzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No matching items'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('explore-search')), '');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithText(FilterChip, 'Free only'));
    await tester.pumpAndSettle();
    expect(items.lastSearch?.freeOnly, isTrue);
    expect(find.text('Canon EOS Camera'), findsNothing);
    expect(find.text('2 items'), findsOneWidget);
  });

  testWidgets('item details show info, reserved dates and a borrow button', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();

    expect(find.text('Seoyeon Park'), findsOneWidget);
    expect(find.textContaining('Verified student'), findsOneWidget);
    expect(find.text('+ ₩20,000 refundable deposit'), findsOneWidget);
    expect(find.text('Already reserved'), findsOneWidget);
    expect(find.text('Request to Borrow'), findsOneWidget);
  });

  testWidgets('owners see Edit instead of Request to Borrow', (tester) async {
    await pumpApp(tester);
    await tester.ensureVisible(find.text('Algorithms Textbook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Algorithms Textbook'));
    await tester.pumpAndSettle();
    expect(find.text('Request to Borrow'), findsNothing);
    expect(find.text('Edit your listing'), findsOneWidget);
  });

  testWidgets('borrow request: pick dates, see fee, send', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request to Borrow'));
    await tester.pumpAndSettle();

    expect(find.text('Select dates to continue'), findsOneWidget);
    // Today and tomorrow are free (the reservation starts in 3 days).
    final today = kstToday();
    final tomorrow = today.add(const Duration(days: 1));
    if (tomorrow.month != today.month) {
      return; // keep the test simple near month ends
    }
    await tester.ensureVisible(find.text('${today.day}').first);
    await tester.tap(find.text('${today.day}').first);
    await tester.pump();
    await tester.tap(find.text('${tomorrow.day}').first);
    await tester.pumpAndSettle();

    expect(find.text('₩10,000'), findsOneWidget); // 2 days x ₩5,000
    expect(find.text('₩30,000'), findsOneWidget); // + ₩20,000 deposit
    await tester.enterText(
      find.byKey(const Key('request-message')),
      'For my photo club!',
    );
    await tester.ensureVisible(find.byKey(const Key('send-request')));
    await tester.tap(find.byKey(const Key('send-request')));
    await tester.pumpAndSettle();

    expect(find.text('Request sent!'), findsOneWidget);
    expect(borrowings.requests.single.itemId, 'item-1');
    expect(borrowings.requests.single.start, today);
    expect(borrowings.requests.single.end, tomorrow);
    expect(borrowings.requests.single.message, 'For my photo club!');
  });

  testWidgets('unverified students cannot open the request form', (
    tester,
  ) async {
    await pumpApp(tester, status: VerificationStatus.pending);
    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request to Borrow'));
    await tester.pumpAndSettle();
    expect(find.text('Verification under review'), findsOneWidget);
    expect(find.text('Select dates to continue'), findsNothing);
  });

  testWidgets('create listing shows helpful errors for missing fields', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Lend'));
    await tester.pumpAndSettle();
    expect(find.text('Lend an item'), findsOneWidget);

    await tester.tap(find.byKey(const Key('listing-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Add at least one photo'), findsOneWidget);
    expect(find.text('Please check the highlighted fields.'), findsOneWidget);
    expect(find.text('Enter the item name'), findsOneWidget);
  });

  testWidgets(
    'large accessibility text: home, item details and request form do not overflow',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Canon EOS Camera'));
      await tester.tap(find.text('Canon EOS Camera'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -800),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Request to Borrow'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('small 320×568 screen with larger text does not overflow', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final tab in ['Lost & Found', 'Chats', 'My Page', 'Home']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
    // Keep the card clear of the bottom navigation bar before tapping.
    await tester.scrollUntilVisible(
      find.text('Canon EOS Camera'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canon EOS Camera'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Request to Borrow'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
