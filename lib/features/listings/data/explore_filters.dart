import '../../../shared/models/item.dart';

enum ItemSort {
  recent('Recently listed'),
  priceLow('Price: low to high'),
  priceHigh('Price: high to low');

  const ItemSort(this.label);
  final String label;
}

/// Everything the Explore screen can filter by. Immutable: changing a filter
/// creates a new object, which makes Riverpod re-run the search.
class ExploreFilters {
  const ExploreFilters({
    this.query = '',
    this.categoryId,
    this.maxPrice,
    this.freeOnly = false,
    this.availableToday = false,
    this.conditions = const {},
    this.pickupArea,
    this.sort = ItemSort.recent,
  });

  final String query;
  final String? categoryId;
  final int? maxPrice; // per day, null = any
  final bool freeOnly;
  final bool availableToday;
  final Set<ItemCondition> conditions;
  final String? pickupArea;
  final ItemSort sort;

  int get activeCount =>
      (categoryId != null ? 1 : 0) +
      (maxPrice != null ? 1 : 0) +
      (freeOnly ? 1 : 0) +
      (availableToday ? 1 : 0) +
      (conditions.isNotEmpty ? 1 : 0) +
      (pickupArea != null ? 1 : 0);

  static const _unset = Object();

  ExploreFilters copyWith({
    String? query,
    Object? categoryId = _unset,
    Object? maxPrice = _unset,
    bool? freeOnly,
    bool? availableToday,
    Set<ItemCondition>? conditions,
    Object? pickupArea = _unset,
    ItemSort? sort,
  }) => ExploreFilters(
    query: query ?? this.query,
    categoryId: categoryId == _unset ? this.categoryId : categoryId as String?,
    maxPrice: maxPrice == _unset ? this.maxPrice : maxPrice as int?,
    freeOnly: freeOnly ?? this.freeOnly,
    availableToday: availableToday ?? this.availableToday,
    conditions: conditions ?? this.conditions,
    pickupArea: pickupArea == _unset ? this.pickupArea : pickupArea as String?,
    sort: sort ?? this.sort,
  );

  @override
  bool operator ==(Object other) =>
      other is ExploreFilters &&
      other.query == query &&
      other.categoryId == categoryId &&
      other.maxPrice == maxPrice &&
      other.freeOnly == freeOnly &&
      other.availableToday == availableToday &&
      other.conditions.length == conditions.length &&
      other.conditions.containsAll(conditions) &&
      other.pickupArea == pickupArea &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(
    query,
    categoryId,
    maxPrice,
    freeOnly,
    availableToday,
    Object.hashAllUnordered(conditions),
    pickupArea,
    sort,
  );
}
