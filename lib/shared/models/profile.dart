enum VerificationStatus { unverified, pending, verified, rejected }

class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    required this.verificationStatus,
    required this.isAdmin,
    required this.isRestricted,
    this.universityId,
    this.universityName,
    this.avatarUrl,
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.completedCount = 0,
  });

  final String id;
  final String fullName;
  final String? universityId;
  final String? universityName;
  final String? avatarUrl;
  final VerificationStatus verificationStatus;
  final bool isAdmin;
  final bool isRestricted;
  final double ratingAvg;
  final int ratingCount;
  final int completedCount;

  /// Verified and not restricted: allowed to borrow, lend and chat.
  bool get canTransact =>
      verificationStatus == VerificationStatus.verified && !isRestricted;

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
  }

  /// Columns to select, including the university name.
  static const select =
      'id, full_name, avatar_url, university_id, verification_status, role, '
      'is_restricted, rating_avg, rating_count, completed_count, '
      'universities(name)';

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    avatarUrl: json['avatar_url'] as String?,
    universityId: json['university_id'] as String?,
    universityName:
        (json['universities'] as Map<String, dynamic>?)?['name'] as String?,
    verificationStatus: VerificationStatus.values.byName(
      json['verification_status'] as String,
    ),
    isAdmin: json['role'] == 'admin',
    isRestricted: json['is_restricted'] as bool? ?? false,
    ratingAvg: (json['rating_avg'] as num?)?.toDouble() ?? 0,
    ratingCount: json['rating_count'] as int? ?? 0,
    completedCount: json['completed_count'] as int? ?? 0,
  );
}
