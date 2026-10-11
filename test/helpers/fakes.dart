import 'dart:async';

import 'package:borrowsafe/features/auth/data/auth_repository.dart';
import 'package:borrowsafe/features/auth/providers/auth_providers.dart';
import 'package:borrowsafe/features/verification/data/verification_repository.dart';
import 'package:borrowsafe/features/verification/providers/verification_providers.dart';
import 'package:borrowsafe/shared/models/profile.dart';
import 'package:borrowsafe/shared/models/university.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const kyungsung = University(id: 'uni-1', name: 'Kyungsung University');

Profile testProfile({
  VerificationStatus status = VerificationStatus.verified,
  bool admin = false,
}) => Profile(
  id: 'user-1',
  fullName: 'Minjun Kim',
  universityId: kyungsung.id,
  universityName: kyungsung.name,
  verificationStatus: status,
  isAdmin: admin,
  isRestricted: false,
);

/// In-memory stand-in for Supabase auth, so widget tests run offline.
class FakeAuthRepository implements AuthRepository {
  // ignore: prefer_initializing_formals
  FakeAuthRepository({String? userId, this.profile}) : _userId = userId;

  String? _userId;
  Profile? profile;
  final _changes = StreamController<String?>.broadcast();
  final signInCalls = <String>[];
  Object? signInError;

  @override
  String? get currentUserId => _userId;

  @override
  Stream<String?> get userIdChanges => _changes.stream;

  void _set(String? id) {
    _userId = id;
    _changes.add(id);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls.add(email);
    if (signInError != null) throw signInError!;
    _set(profile?.id ?? 'user-1');
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    required String universityId,
  }) async {
    profile = Profile(
      id: 'new-user',
      fullName: fullName,
      universityId: universityId,
      universityName: kyungsung.name,
      verificationStatus: VerificationStatus.unverified,
      isAdmin: false,
      isRestricted: false,
    );
    _set('new-user');
    return SignUpResult.signedIn;
  }

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<List<University>> fetchUniversities() async => [kyungsung];

  @override
  Future<Profile?> fetchProfile(String userId) async => profile;

  @override
  Future<void> updateUniversity(String userId, String universityId) async {}
}

class FakeVerificationRepository implements VerificationRepository {
  VerificationRecord? latest;

  @override
  Future<VerificationRecord?> latestForUser(String userId) async => latest;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Override> fakeOverrides(
  FakeAuthRepository auth, {
  FakeVerificationRepository? verification,
}) => [
  authRepositoryProvider.overrideWithValue(auth),
  verificationRepositoryProvider.overrideWithValue(
    verification ?? FakeVerificationRepository(),
  ),
];

/// Matches what Supabase throws for a wrong password.
const invalidCredentials = AuthException(
  'Invalid login credentials',
  statusCode: '400',
);
