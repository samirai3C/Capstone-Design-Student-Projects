import '../../core/utils/formatters.dart';
import 'profile.dart';

enum ItemCondition {
  likeNew('like_new', 'Like New'),
  good('good', 'Good'),
  fair('fair', 'Fair'),
  used('used', 'Used');

  const ItemCondition(this.db, this.label);
  final String db;
  final String label;

  static ItemCondition fromDb(String v) => values.firstWhere((c) => c.db == v);
}

enum ItemStatus { active, paused, removed }

class Category {
  const Category({required this.id, required this.slug, required this.name});

  final String id;
  final String slug;
  final String name;

  bool get isClothing => slug == 'clothes_fashion';

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    slug: json['slug'] as String,
    name: json['name'] as String,
  );
}

/// Public information about a listing's owner.
class OwnerSummary {
  const OwnerSummary({
    required this.id,
    required this.fullName,
    required this.isVerified,
    this.avatarUrl,
    this.universityName,
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.completedCount = 0,
  });

  final String id;
  final String fullName;
  final bool isVerified;
  final String? avatarUrl;
  final String? universityName;
  final double ratingAvg;
  final int ratingCount;
  final int completedCount;

  static const select =
      'id, full_name, avatar_url, verification_status, rating_avg, rating_count, '
      'completed_count, universities(name)';

  factory OwnerSummary.fromJson(Map<String, dynamic> json) => OwnerSummary(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    avatarUrl: json['avatar_url'] as String?,
    isVerified: json['verification_status'] == VerificationStatus.verified.name,
    universityName:
        (json['universities'] as Map<String, dynamic>?)?['name'] as String?,
    ratingAvg: (json['rating_avg'] as num?)?.toDouble() ?? 0,
    ratingCount: json['rating_count'] as int? ?? 0,
    completedCount: json['completed_count'] as int? ?? 0,
  );
}

/// A date range that is already reserved (approved or borrowed).
class BookedRange {
  const BookedRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  bool contains(DateTime day) => !day.isBefore(start) && !day.isAfter(end);

  bool overlaps(DateTime s, DateTime e) =>
      !e.isBefore(start) && !s.isAfter(end);
}

class Item {
  const Item({
    required this.id,
    required this.ownerId,
    required this.category,
    required this.title,
    required this.description,
    required this.condition,
    required this.pricePerDay,
    required this.depositAmount,
    required this.pickupArea,
    required this.availableFrom,
    required this.availableUntil,
    required this.maxDays,
    required this.status,
    required this.createdAt,
    required this.imagePaths,
    this.owner,
    this.clothingSize,
    this.clothingBrand,
    this.clothingMaterial,
    this.clothingFit,
    this.clothingCleaningStatus,
    this.booked = const [],
  });

  final String id;
  final String ownerId;
  final Category category;
  final String title;
  final String description;
  final ItemCondition condition;
  final int pricePerDay;
  final int depositAmount;
  final String pickupArea;
  final DateTime availableFrom;
  final DateTime availableUntil;
  final int maxDays;
  final ItemStatus status;
  final DateTime createdAt;
  final List<String> imagePaths; // storage paths, in display order
  final OwnerSummary? owner;
  final String? clothingSize;
  final String? clothingBrand;
  final String? clothingMaterial;
  final String? clothingFit;
  final String? clothingCleaningStatus;
  final List<BookedRange> booked;

  bool get isFree => pricePerDay == 0;
  String? get coverPath => imagePaths.isEmpty ? null : imagePaths.first;

  /// Whether [day] can be part of a new booking.
  bool isDayAvailable(DateTime day, DateTime today) =>
      !day.isBefore(today) &&
      !day.isBefore(availableFrom) &&
      !day.isAfter(availableUntil) &&
      !booked.any((b) => b.contains(day));

  /// Short availability text for cards, e.g. "Available today".
  String availabilityLabel(DateTime today) {
    if (status != ItemStatus.active) return 'Not listed';
    if (today.isAfter(availableUntil)) return 'No longer available';
    if (isDayAvailable(today, today)) return 'Available today';
    // Find the next free day within the listing window.
    var day = today.isBefore(availableFrom) ? availableFrom : today;
    for (var i = 0; i < 120 && !day.isAfter(availableUntil); i++) {
      if (isDayAvailable(day, today)) {
        return 'Available from ${formatShortDate(day)}';
      }
      day = day.add(const Duration(days: 1));
    }
    return 'Fully booked';
  }

  Item copyWith({List<BookedRange>? booked}) => Item(
    id: id,
    ownerId: ownerId,
    category: category,
    title: title,
    description: description,
    condition: condition,
    pricePerDay: pricePerDay,
    depositAmount: depositAmount,
    pickupArea: pickupArea,
    availableFrom: availableFrom,
    availableUntil: availableUntil,
    maxDays: maxDays,
    status: status,
    createdAt: createdAt,
    imagePaths: imagePaths,
    owner: owner,
    clothingSize: clothingSize,
    clothingBrand: clothingBrand,
    clothingMaterial: clothingMaterial,
    clothingFit: clothingFit,
    clothingCleaningStatus: clothingCleaningStatus,
    booked: booked ?? this.booked,
  );

  static const select =
      '*, item_categories(id, slug, name), item_images(storage_path, position), '
      'owner:profiles!owner_id(${OwnerSummary.select})';

  factory Item.fromJson(Map<String, dynamic> json) {
    final images = [...(json['item_images'] as List? ?? const [])]
      ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
    return Item(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      category: Category.fromJson(
        json['item_categories'] as Map<String, dynamic>,
      ),
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      condition: ItemCondition.fromDb(json['condition'] as String),
      pricePerDay: json['price_per_day'] as int,
      depositAmount: json['deposit_amount'] as int,
      pickupArea: json['pickup_area'] as String,
      availableFrom: parseDbDate(json['available_from'] as String),
      availableUntil: parseDbDate(json['available_until'] as String),
      maxDays: json['max_days'] as int,
      status: ItemStatus.values.byName(json['status'] as String),
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      imagePaths: [for (final i in images) i['storage_path'] as String],
      owner: json['owner'] == null
          ? null
          : OwnerSummary.fromJson(json['owner'] as Map<String, dynamic>),
      clothingSize: json['clothing_size'] as String?,
      clothingBrand: json['clothing_brand'] as String?,
      clothingMaterial: json['clothing_material'] as String?,
      clothingFit: json['clothing_fit'] as String?,
      clothingCleaningStatus: json['clothing_cleaning_status'] as String?,
    );
  }
}
