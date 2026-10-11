import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/models/profile.dart';
import '../../../shared/models/university.dart';

/// Result of a sign-up: either logged in immediately, or the user must
/// confirm their email first (when email confirmation is enabled).
enum SignUpResult { signedIn, confirmEmail }

/// All authentication and profile calls to Supabase.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  /// Emits the user id (or null) whenever the user logs in or out.
  Stream<String?> get userIdChanges =>
      _client.auth.onAuthStateChange.map((s) => s.session?.user.id);

  Future<void> signIn({required String email, required String password}) =>
      _client.auth.signInWithPassword(email: email.trim(), password: password);

  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    required String universityId,
  }) async {
    // full_name and university_id are read by the database trigger that
    // creates the user's profile.
    final res = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim(), 'university_id': universityId},
    );
    return res.session != null
        ? SignUpResult.signedIn
        : SignUpResult.confirmEmail;
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<List<University>> fetchUniversities() async {
    final rows = await _client
        .from('universities')
        .select('id, name')
        .order('name', ascending: true);
    return rows.map(University.fromJson).toList();
  }

  Future<Profile?> fetchProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select(Profile.select)
        .eq('id', userId)
        .maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }

  Future<void> updateUniversity(String userId, String universityId) => _client
      .from('profiles')
      .update({'university_id': universityId})
      .eq('id', userId);
}
