import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/models/item.dart';

class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  Future<OwnerSummary?> fetchPublic(String userId) async {
    final row = await _client
        .from('profiles')
        .select(OwnerSummary.select)
        .eq('id', userId)
        .maybeSingle();
    return row == null ? null : OwnerSummary.fromJson(row);
  }

  Future<List<Item>> activeListings(String userId) async {
    final rows = await _client
        .from('items')
        .select(Item.select)
        .eq('owner_id', userId)
        .eq('status', 'active')
        .order('created_at', ascending: false);
    return rows.map(Item.fromJson).toList();
  }

  /// Updates name and (optionally) the profile photo.
  Future<void> updateProfile({
    required String userId,
    required String fullName,
    Uint8List? avatar,
  }) async {
    // avatar_url stores the storage path; each device builds the URL itself
    // (the server address differs between emulator, simulator and hosting).
    String? avatarPath;
    if (avatar != null) {
      avatarPath =
          '$userId/avatar-${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _client.storage
          .from('avatars')
          .uploadBinary(
            avatarPath,
            avatar,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
    }
    await _client
        .from('profiles')
        .update({'full_name': fullName.trim(), 'avatar_url': ?avatarPath})
        .eq('id', userId);
  }

  String? get currentEmail => _client.auth.currentUser?.email;
}
