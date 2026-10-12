import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/models/university.dart';

/// Result of a sign-up.
enum SignUpResult {
  /// Logged in immediately (email confirmation is disabled on the server).
  signedIn,

  /// A verification email was sent; the user must confirm before logging in.
  confirmEmail,

  /// The email already has an account (Supabase hides this on purpose by
  /// returning a user without identities instead of an error).
  alreadyRegistered,
}

/// Thrown when logging in with an email that has not been verified yet.
class EmailNotConfirmedException extends AppException {
  const EmailNotConfirmedException(this.email)
    : super('Please verify your email before logging in.');

  final String email;
}

/// Where Supabase sends people after they tap a link in an email.
/// These exact URLs must be in Supabase → Authentication → URL Configuration
/// → Redirect URLs.
class AuthLinks {
  const AuthLinks._();

  static const scheme = 'borrowsafe';
  static const emailVerifiedMobile = 'borrowsafe://auth-callback';
  static const resetPasswordMobile = 'borrowsafe://reset-password';

  /// On the web the link opens the BorrowSafe web app itself.
  static String get emailVerified =>
      kIsWeb ? '${Uri.base.origin}/#/auth-callback' : emailVerifiedMobile;

  static String get resetPassword =>
      kIsWeb ? '${Uri.base.origin}/#/reset-password' : resetPasswordMobile;
}

/// All authentication and profile calls to Supabase.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  /// Emits the user id (or null) whenever the user logs in or out.
  Stream<String?> get userIdChanges =>
      _client.auth.onAuthStateChange.map((s) => s.session?.user.id);

  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (e) {
      if (e.code == 'email_not_confirmed' ||
          e.message.toLowerCase().contains('email not confirmed')) {
        throw EmailNotConfirmedException(email.trim());
      }
      rethrow;
    }
  }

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
      emailRedirectTo: AuthLinks.emailVerified,
      data: {'full_name': fullName.trim(), 'university_id': universityId},
    );
    if (res.session != null) return SignUpResult.signedIn;
    final identities = res.user?.identities;
    if (identities != null && identities.isEmpty) {
      return SignUpResult.alreadyRegistered;
    }
    return SignUpResult.confirmEmail;
  }

  Future<void> resendVerificationEmail(String email) => _client.auth.resend(
    type: OtpType.signup,
    email: email.trim(),
    emailRedirectTo: AuthLinks.emailVerified,
  );

  Future<void> sendPasswordReset(String email) => _client.auth
      .resetPasswordForEmail(email.trim(), redirectTo: AuthLinks.resetPassword);

  /// Turns the one-time code from a password-reset link into a temporary
  /// session that is allowed to set a new password. Works only on the
  /// device/browser where the reset was requested (PKCE).
  Future<void> exchangeResetCode(String code) =>
      _client.auth.exchangeCodeForSession(code);

  /// Checks the one-time token from a password-reset email (token-hash
  /// flow) and signs in temporarily so a new password can be set. Works on
  /// any device or browser, unlike [exchangeResetCode].
  Future<void> verifyRecoveryToken(String tokenHash) =>
      _client.auth.verifyOTP(type: OtpType.recovery, tokenHash: tokenHash);

  Future<void> updatePassword(String newPassword) =>
      _client.auth.updateUser(UserAttributes(password: newPassword));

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
