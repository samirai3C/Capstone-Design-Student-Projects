import 'package:supabase_flutter/supabase_flutter.dart';

class AdminUniversity {
  const AdminUniversity({
    required this.id,
    required this.name,
    required this.isActive,
    this.emailDomain,
  });

  final String id;
  final String name;
  final bool isActive;
  final String? emailDomain;

  factory AdminUniversity.fromJson(Map<String, dynamic> j) => AdminUniversity(
    id: j['id'] as String,
    name: j['name'] as String,
    isActive: j['is_active'] as bool,
    emailDomain: j['email_domain'] as String?,
  );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.fullName,
    required this.status,
    required this.isRestricted,
    required this.isAdmin,
  });

  final String id;
  final String fullName;
  final String status;
  final bool isRestricted;
  final bool isAdmin;

  factory AdminUser.fromJson(Map<String, dynamic> j) => AdminUser(
    id: j['id'] as String,
    fullName: j['full_name'] as String,
    status: j['verification_status'] as String,
    isRestricted: j['is_restricted'] as bool,
    isAdmin: j['role'] == 'admin',
  );
}

/// Admin-only operations. Every one is re-checked by the database
/// (RLS policies / admin functions call is_admin()).
class AdminRepository {
  AdminRepository(this._client);

  final SupabaseClient _client;

  Future<List<AdminUniversity>> universities() async {
    final rows = await _client
        .from('universities')
        .select()
        .order('name', ascending: true);
    return rows.map(AdminUniversity.fromJson).toList();
  }

  Future<void> addUniversity(String name, String? emailDomain) =>
      _client.from('universities').insert({
        'name': name.trim(),
        'email_domain': (emailDomain == null || emailDomain.trim().isEmpty)
            ? null
            : emailDomain.trim().toLowerCase(),
      });

  Future<void> updateUniversity(
    String id, {
    bool? isActive,
    String? emailDomain,
    bool clearDomain = false,
  }) => _client
      .from('universities')
      .update({
        'is_active': ?isActive,
        if (emailDomain != null || clearDomain)
          'email_domain': clearDomain
              ? null
              : emailDomain!.trim().toLowerCase(),
      })
      .eq('id', id);

  Future<List<AdminUser>> users(String query) async {
    var q = _client
        .from('profiles')
        .select('id, full_name, verification_status, is_restricted, role');
    if (query.trim().isNotEmpty) q = q.ilike('full_name', '%${query.trim()}%');
    final rows = await q.order('full_name', ascending: true).limit(100);
    return rows.map(AdminUser.fromJson).toList();
  }

  Future<void> setRestricted(String userId, bool restricted) => _client.rpc(
    'admin_set_restricted',
    params: {'p_user_id': userId, 'p_restricted': restricted},
  );

  Future<void> setItemStatus(String itemId, String status) =>
      _client.from('items').update({'status': status}).eq('id', itemId);
}
