import 'package:borrowsafe/core/utils/formatters.dart';
import 'package:borrowsafe/features/listings/data/explore_filters.dart';
import 'package:borrowsafe/features/borrowing/data/borrowings_repository.dart';
import 'package:borrowsafe/shared/models/item.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  group('formatters', () {
    test('formatWon', () {
      expect(formatWon(5000), '₩5,000');
      expect(formatWon(35000), '₩35,000');
      expect(formatWon(0), '₩0');
    });
    test('kstToday uses Korean time regardless of device timezone', () {
      // 16:00 UTC on Oct 12 is already 01:00 on Oct 13 in Korea.
      expect(kstToday(DateTime.utc(2026, 10, 12, 16)), DateTime(2026, 10, 13));
      expect(kstToday(DateTime.utc(2026, 10, 12, 14)), DateTime(2026, 10, 12));
    });
    test('daysInclusive counts both ends', () {
      expect(daysInclusive(DateTime(2026, 10, 15), DateTime(2026, 10, 17)), 3);
      expect(daysInclusive(DateTime(2026, 10, 15), DateTime(2026, 10, 15)), 1);
    });
    test('timeAgo', () {
      final now = DateTime(2026, 10, 12, 12);
      expect(
        timeAgo(now.subtract(const Duration(seconds: 20)), now),
        'just now',
      );
      expect(
        timeAgo(now.subtract(const Duration(minutes: 5)), now),
        '5 min ago',
      );
      expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3 h ago');
      expect(timeAgo(now.subtract(const Duration(days: 2)), now), '2 days ago');
    });
  });

  group('fee calculation (spec example)', () {
    test('₩5,000 x 3 days + ₩20,000 deposit = ₩35,000', () {
      const q = FeeQuote(days: 3, pricePerDay: 5000, deposit: 20000);
      expect(q.fee, 15000);
      expect(q.total, 35000);
    });
    test('free item with deposit', () {
      const q = FeeQuote(days: 4, pricePerDay: 0, deposit: 10000);
      expect(q.fee, 0);
      expect(q.total, 10000);
    });
  });

  group('availability', () {
    final today = kstToday();
    final reserved = BookedRange(
      today.add(const Duration(days: 3)),
      today.add(const Duration(days: 6)),
    );
    final item = testItem(booked: [reserved]);

    test('reserved, past and out-of-window days are unavailable', () {
      expect(item.isDayAvailable(today, today), isTrue);
      expect(
        item.isDayAvailable(today.add(const Duration(days: 4)), today),
        isFalse,
      );
      expect(
        item.isDayAvailable(today.subtract(const Duration(days: 1)), today),
        isFalse,
      );
      expect(
        item.isDayAvailable(today.add(const Duration(days: 61)), today),
        isFalse,
      );
    });
    test('overlap check matches the spec example (15–18 vs 17–20)', () {
      final a = BookedRange(DateTime(2026, 10, 15), DateTime(2026, 10, 18));
      expect(
        a.overlaps(DateTime(2026, 10, 17), DateTime(2026, 10, 20)),
        isTrue,
      );
      expect(
        a.overlaps(DateTime(2026, 10, 19), DateTime(2026, 10, 20)),
        isFalse,
      );
    });
    test('availability label', () {
      expect(item.availabilityLabel(today), 'Available today');
      final bookedToday = testItem(
        booked: [BookedRange(today, today.add(const Duration(days: 1)))],
      );
      expect(
        bookedToday.availabilityLabel(today),
        'Available from ${formatShortDate(today.add(const Duration(days: 2)))}',
      );
    });
  });

  test('explore filters count and equality', () {
    const a = ExploreFilters();
    expect(a.activeCount, 0);
    final b = a.copyWith(
      freeOnly: true,
      conditions: {ItemCondition.good},
      categoryId: 'x',
    );
    expect(b.activeCount, 3);
    expect(
      b,
      a.copyWith(
        categoryId: 'x',
        freeOnly: true,
        conditions: {ItemCondition.good},
      ),
    );
    expect(b.copyWith(categoryId: null).categoryId, isNull);
  });
}
