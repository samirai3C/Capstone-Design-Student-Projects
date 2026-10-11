import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

enum ReviewStatus { pending, approved, rejected }

class VerificationRecord {
  const VerificationRecord({
    required this.id,
    required this.userId,
    required this.studentNumber,
    required this.documentPath,
    required this.status,
    required this.createdAt,
    this.adminNote,
    this.studentName,
    this.universityName,
  });

  final String id;
  final String userId;
  final String studentNumber;
  final String documentPath;
  final ReviewStatus status;
  final DateTime createdAt;
  final String? adminNote;
  final String? studentName; // admin view only
  final String? universityName; // admin view only

  /// "20231234" -> "2023••34". Student numbers are never shown in full
  /// outside the admin screen.
  String get maskedStudentNumber {
    final n = studentNumber;
    if (n.length <= 4) return '••••';
    return '${n.substring(0, 4)}${'•' * (n.length - 6).clamp(1, 12)}${n.substring(n.length - 2)}';
  }

  factory VerificationRecord.fromJson(Map<String, dynamic> json) =>
      VerificationRecord(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        studentNumber: json['student_number'] as String,
        documentPath: json['document_path'] as String,
        status: ReviewStatus.values.byName(json['status'] as String),
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
        adminNote: json['admin_note'] as String?,
        studentName:
            (json['profiles'] as Map<String, dynamic>?)?['full_name']
                as String?,
        universityName:
            (json['universities'] as Map<String, dynamic>?)?['name'] as String?,
      );
}

class VerificationRepository {
  VerificationRepository(this._client);

  final SupabaseClient _client;
  static const _bucket = 'verification-docs';

  Future<VerificationRecord?> latestForUser(String userId) async {
    final row = await _client
        .from('student_verifications')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : VerificationRecord.fromJson(row);
  }

  /// Uploads the student-ID photo to the PRIVATE bucket, then creates the
  /// verification request. The database sets the profile to "pending".
  Future<void> submit({
    required String userId,
    required String universityId,
    required String studentNumber,
    required Uint8List imageBytes,
  }) async {
    final path =
        '$userId/student-id-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          imageBytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    await _client.from('student_verifications').insert({
      'user_id': userId,
      'university_id': universityId,
      'student_number': studentNumber.trim(),
      'document_path': path,
    });
  }

  // ---------- Admin ----------

  Future<List<VerificationRecord>> pendingRequests() async {
    final rows = await _client
        .from('student_verifications')
        .select('*, profiles!user_id(full_name), universities(name)')
        .eq('status', 'pending')
        .order('created_at', ascending: true);
    return rows.map(VerificationRecord.fromJson).toList();
  }

  /// Short-lived link to view a private document (admins only, enforced by storage RLS).
  Future<String> documentUrl(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 600);

  Future<void> review(
    String verificationId, {
    required bool approve,
    String? note,
  }) => _client.rpc(
    'admin_review_verification',
    params: {
      'p_verification_id': verificationId,
      'p_approve': approve,
      'p_note': (note == null || note.trim().isEmpty) ? null : note.trim(),
    },
  );
}
