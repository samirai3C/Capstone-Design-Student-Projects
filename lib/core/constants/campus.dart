import 'package:flutter/material.dart';

/// Approximate pickup areas on campus. Listings choose one, which keeps the
/// Explore "pickup area" filter clean.
const pickupAreas = [
  'Central Library',
  'Engineering Building',
  'Student Center',
  'Main Gate',
  'Dormitory Lobby',
  'Gymnasium',
  'Humanities Building',
  'Business Building',
  'Other',
];

/// Material icon for each category slug (matches item_categories.slug).
const categoryIcons = <String, IconData>{
  'electronics': Icons.devices_rounded,
  'study_equipment': Icons.calculate_outlined,
  'books': Icons.menu_book_rounded,
  'photography': Icons.photo_camera_outlined,
  'clothes_fashion': Icons.checkroom_rounded,
  'sports': Icons.sports_tennis_rounded,
  'tools': Icons.handyman_outlined,
  'gaming': Icons.sports_esports_outlined,
  'musical_instruments': Icons.music_note_rounded,
  'kitchen': Icons.kitchen_outlined,
  'outdoor_camping': Icons.forest_outlined,
  'travel': Icons.luggage_outlined,
  'home_living': Icons.chair_outlined,
  'other': Icons.category_outlined,
};

IconData iconForCategory(String? slug) =>
    categoryIcons[slug] ?? Icons.category_outlined;
