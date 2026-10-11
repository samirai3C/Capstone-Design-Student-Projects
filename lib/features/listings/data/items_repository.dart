import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/item.dart';
import 'explore_filters.dart';

/// Values entered in the create/edit listing form.
class ItemDraft {
  const ItemDraft({
    required this.categoryId,
    required this.title,
    required this.description,
    required this.condition,
    required this.pricePerDay,
    required this.depositAmount,
    required this.pickupArea,
    required this.availableFrom,
    required this.availableUntil,
    required this.maxDays,
    this.clothingSize,
    this.clothingBrand,
    this.clothingMaterial,
    this.clothingFit,
    this.clothingCleaningStatus,
  });

  final String categoryId;
  final String title;
  final String description;
  final ItemCondition condition;
  final int pricePerDay;
  final int depositAmount;
  final String pickupArea;
  final DateTime availableFrom;
  final DateTime availableUntil;
  final int maxDays;
  final String? clothingSize;
  final String? clothingBrand;
  final String? clothingMaterial;
  final String? clothingFit;
  final String? clothingCleaningStatus;

  Map<String, dynamic> toRow() => {
    'category_id': categoryId,
    'title': title.trim(),
    'description': description.trim(),
    'condition': condition.db,
    'price_per_day': pricePerDay,
    'deposit_amount': depositAmount,
    'pickup_area': pickupArea,
    'available_from': toDbDate(availableFrom),
    'available_until': toDbDate(availableUntil),
    'max_days': maxDays,
    'clothing_size': _blankToNull(clothingSize),
    'clothing_brand': _blankToNull(clothingBrand),
    'clothing_material': _blankToNull(clothingMaterial),
    'clothing_fit': _blankToNull(clothingFit),
    'clothing_cleaning_status': _blankToNull(clothingCleaningStatus),
  };

  static String? _blankToNull(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v.trim();
}

class ItemsRepository {
  ItemsRepository(this._client);

  final SupabaseClient _client;
  static const _bucket = 'item-images';
  static const pageSize = 50;

  String publicUrl(String path) =>
      _client.storage.from(_bucket).getPublicUrl(path);

  Future<List<Category>> fetchCategories() async {
    final rows = await _client
        .from('item_categories')
        .select('id, slug, name')
        .order('sort_order', ascending: true);
    return rows.map(Category.fromJson).toList();
  }

  /// Home feed: newest active listings at the user's university
  /// (RLS already limits rows to the user's own university).
  Future<List<Item>> fetchFeed({String? categoryId}) async {
    var q = _client.from('items').select(Item.select).eq('status', 'active');
    if (categoryId != null) q = q.eq('category_id', categoryId);
    final rows = await q.order('created_at', ascending: false).limit(pageSize);
    return _withBookings(rows.map(Item.fromJson).toList());
  }

  Future<List<Item>> search(ExploreFilters f) async {
    var q = _client.from('items').select(Item.select).eq('status', 'active');

    final text = f.query.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
    if (text.isNotEmpty) {
      q = q.or('title.ilike.%$text%,description.ilike.%$text%');
    }
    if (f.categoryId != null) q = q.eq('category_id', f.categoryId!);
    if (f.freeOnly) {
      q = q.eq('price_per_day', 0);
    } else if (f.maxPrice != null) {
      q = q.lte('price_per_day', f.maxPrice!);
    }
    if (f.conditions.isNotEmpty) {
      q = q.inFilter('condition', [for (final c in f.conditions) c.db]);
    }
    if (f.pickupArea != null) q = q.eq('pickup_area', f.pickupArea!);
    if (f.availableToday) {
      final today = toDbDate(kstToday());
      q = q.lte('available_from', today).gte('available_until', today);
    }

    final sorted = switch (f.sort) {
      ItemSort.recent => q.order('created_at', ascending: false),
      ItemSort.priceLow =>
        q
            .order('price_per_day', ascending: true)
            .order('created_at', ascending: false),
      ItemSort.priceHigh =>
        q
            .order('price_per_day', ascending: false)
            .order('created_at', ascending: false),
    };
    var items = await _withBookings(
      (await sorted.limit(pageSize)).map(Item.fromJson).toList(),
    );

    // "Available today" must also exclude items reserved today.
    if (f.availableToday) {
      final today = kstToday();
      items = items.where((i) => i.isDayAvailable(today, today)).toList();
    }
    return items;
  }

  Future<Item?> fetchItem(String id) async {
    final row = await _client
        .from('items')
        .select(Item.select)
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    return (await _withBookings([Item.fromJson(row)])).first;
  }

  Future<List<Item>> fetchMyListings(String ownerId) async {
    final rows = await _client
        .from('items')
        .select(Item.select)
        .eq('owner_id', ownerId)
        .neq('status', 'removed')
        .order('created_at', ascending: false);
    return _withBookings(rows.map(Item.fromJson).toList());
  }

  /// Attaches reserved date ranges (from the booked_ranges database function).
  Future<List<Item>> _withBookings(List<Item> items) async {
    if (items.isEmpty) return items;
    final rows = await _client.rpc(
      'booked_ranges',
      params: {
        'p_item_ids': [for (final i in items) i.id],
      },
    ) as List;
    final byItem = <String, List<BookedRange>>{};
    for (final r in rows) {
      byItem
          .putIfAbsent(r['item_id'] as String, () => [])
          .add(
            BookedRange(
              parseDbDate(r['start_date'] as String),
              parseDbDate(r['end_date'] as String),
            ),
          );
    }
    return [
      for (final i in items) i.copyWith(booked: byItem[i.id] ?? const []),
    ];
  }

  // ---------- Create / edit / delete ----------

  Future<String> createItem({
    required String ownerId,
    required ItemDraft draft,
    required List<Uint8List> newImages,
  }) async {
    // university_id is overwritten by the database with the owner's university.
    final row = await _client
        .from('items')
        .insert({
          ...draft.toRow(),
          'owner_id': ownerId,
          'university_id': _placeholderUniversity,
        })
        .select('id')
        .single();
    final itemId = row['id'] as String;
    try {
      await _uploadImages(ownerId, itemId, newImages, startPosition: 0);
    } catch (_) {
      // Don't leave a half-created listing behind.
      await _client.from('items').delete().eq('id', itemId);
      rethrow;
    }
    return itemId;
  }

  /// The column is required, but the database trigger replaces it with the
  /// owner's real university, so any existing university id works here.
  static const _placeholderUniversity = '00000000-0000-4000-a000-000000000001';

  Future<void> updateItem({
    required String ownerId,
    required String itemId,
    required ItemDraft draft,
    required List<String> keptPaths,
    required List<String> removedPaths,
    required List<Uint8List> newImages,
  }) async {
    await _client.from('items').update(draft.toRow()).eq('id', itemId);
    if (removedPaths.isNotEmpty) {
      await _client
          .from('item_images')
          .delete()
          .eq('item_id', itemId)
          .inFilter('storage_path', removedPaths);
      await _client.storage.from(_bucket).remove(removedPaths);
    }
    // Re-number kept images, then append new ones.
    for (var i = 0; i < keptPaths.length; i++) {
      await _client
          .from('item_images')
          .update({'position': i})
          .eq('item_id', itemId)
          .eq('storage_path', keptPaths[i]);
    }
    await _uploadImages(
      ownerId,
      itemId,
      newImages,
      startPosition: keptPaths.length,
    );
  }

  Future<void> _uploadImages(
    String ownerId,
    String itemId,
    List<Uint8List> images, {
    required int startPosition,
  }) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < images.length; i++) {
      final path = '$ownerId/$itemId/$stamp-$i.jpg';
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            images[i],
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      await _client.from('item_images').insert({
        'item_id': itemId,
        'storage_path': path,
        'position': startPosition + i,
      });
    }
  }

  Future<void> setStatus(String itemId, ItemStatus status) =>
      _client.from('items').update({'status': status.name}).eq('id', itemId);

  /// Deletes a listing. Listings with borrowing history are hidden instead,
  /// so past transactions and reviews stay intact.
  Future<void> deleteItem(String itemId) async {
    final active = await _client
        .from('borrowings')
        .select('id')
        .eq('item_id', itemId)
        .inFilter('status', ['approved', 'borrowed', 'returned'])
        .limit(1);
    if (active.isNotEmpty) {
      throw const ListingInUseException();
    }
    try {
      final images = await _client
          .from('item_images')
          .select('storage_path')
          .eq('item_id', itemId);
      await _client.from('items').delete().eq('id', itemId);
      final paths = [for (final i in images) i['storage_path'] as String];
      if (paths.isNotEmpty) await _client.storage.from(_bucket).remove(paths);
    } on PostgrestException catch (e) {
      if (e.code != '23503') rethrow; // foreign key: has borrowing history
      await setStatus(itemId, ItemStatus.removed);
    }
  }

  // ---------- Favorites ----------

  Future<Set<String>> fetchFavoriteIds(String userId) async {
    final rows = await _client
        .from('favorites')
        .select('item_id')
        .eq('user_id', userId);
    return {for (final r in rows) r['item_id'] as String};
  }

  Future<void> setFavorite(String userId, String itemId, bool favorite) async {
    if (favorite) {
      await _client
          .from('favorites')
          .upsert(
            {'user_id': userId, 'item_id': itemId},
            onConflict: 'user_id,item_id',
            ignoreDuplicates: true,
          );
    } else {
      await _client
          .from('favorites')
          .delete()
          .eq('user_id', userId)
          .eq('item_id', itemId);
    }
  }

  Future<List<Item>> fetchFavoriteItems(String userId) async {
    final rows = await _client
        .from('favorites')
        .select('items(${Item.select})')
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    final items = [
      for (final r in rows)
        if (r['items'] != null)
          Item.fromJson(r['items'] as Map<String, dynamic>),
    ].where((i) => i.status == ItemStatus.active).toList();
    return _withBookings(items);
  }
}

class ListingInUseException extends AppException {
  const ListingInUseException()
    : super(
        'This item is currently reserved or borrowed. Finish that borrowing before deleting.',
      );
}
