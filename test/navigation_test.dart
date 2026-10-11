import 'package:borrowsafe/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: BorrowSafeApp()));
    await tester.pumpAndSettle();
  }

  testWidgets('bottom navigation shows all five destinations', (tester) async {
    await pumpApp(tester);
    for (final label in ['Home', 'Explore', 'Lend', 'Chats', 'My Page']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Recently available items'), findsOneWidget);
  });

  testWidgets('every tab opens its screen', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Search and filter items'), findsOneWidget);

    await tester.tap(find.text('Chats'));
    await tester.pumpAndSettle();
    expect(find.text('Your conversations'), findsOneWidget);

    await tester.tap(find.text('My Page'));
    await tester.pumpAndSettle();
    expect(find.text('Your profile and activity'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Recently available items'), findsOneWidget);
  });

  testWidgets('Lend opens a full-screen form that can be closed', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Lend'));
    await tester.pumpAndSettle();
    expect(find.text('Lend an item'), findsWidgets);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
