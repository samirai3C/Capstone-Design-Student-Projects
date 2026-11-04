import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

enum ReportType {
  itemNotReturned('item_not_returned', 'Item not returned'),
  itemDamaged('item_damaged', 'Item damaged'),
  incorrectDescription('incorrect_description', 'Incorrect item description'),
  depositNotReturned('deposit_not_returned', 'Deposit not returned'),
  paymentProblem('payment_problem', 'Payment problem'),
  inappropriateListing('inappropriate_listing', 'Inappropriate listing'),
  other('other', 'Other');

  const ReportType(this.db, this.label);
  final String db;
  final String label;

  static ReportType fromDb(String v) => values.firstWhere((t) => t.db == v);
}

enum ReportStatus {
  open('Open'),
  inReview('In review'),
  resolved('Resolved'),
  dismissed('Dismissed');

  const ReportStatus(this.label);
  final String label;

  String get db => this == inReview ? 'in_review' : name;
  static ReportStatus fromDb(String v) =>
      v == 'in_review' ? inReview : values.byName(v);
}

class Report {
  const Report({
    required this.id,
    required this.type,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.reporterName,
    required this.photoPaths,
    this.adminNote,
    this.borrowingId,
    this.itemId,
    this.itemTitle,
    this.reportedUserId,
    this.reportedUserName,
    this.reportedUserRestricted = false,
    this.lostFoundPostId,
    this.lostFoundTitle,
  });

  final String id;
  final ReportType type;
  final String description;
  final ReportStatus status;
  final DateTime createdAt;
  final String reporterName;
  final List<String> photoPaths;
  final String? adminNote;
  final String? borrowingId;
  final String? itemId;
  final String? itemTitle;
  final String? reportedUserId;
  final String? reportedUserName;
  final bool reportedUserRestricted;
  final String? lostFoundPostId;
  final String? lostFoundTitle;

  bool get isOpen =>
      status == ReportStatus.open || status == ReportStatus.inReview;

  static const select =
      '*, reporter:profiles!reporter_id(full_name), '
      'reported:profiles!reported_user_id(full_name, is_restricted), item:items(title), '
      'lost_found:lost_found_posts(title)';

  factory Report.fromJson(Map<String, dynamic> j) => Report(
    id: j['id'] as String,
    type: ReportType.fromDb(j['type'] as String),
    description: j['description'] as String,
    status: ReportStatus.fromDb(j['status'] as String),
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    reporterName:
        (j['reporter'] as Map<String, dynamic>?)?['full_name'] as String? ??
        'Unknown',
    photoPaths: [
      for (final p in (j['photo_paths'] as List? ?? const [])) p as String,
    ],
    adminNote: j['admin_note'] as String?,
    borrowingId: j['borrowing_id'] as String?,
    itemId: j['item_id'] as String?,
    itemTitle: (j['item'] as Map<String, dynamic>?)?['title'] as String?,
    reportedUserId: j['reported_user_id'] as String?,
    reportedUserName:
        (j['reported'] as Map<String, dynamic>?)?['full_name'] as String?,
    reportedUserRestricted:
        (j['reported'] as Map<String, dynamic>?)?['is_restricted'] as bool? ??
        false,
    lostFoundPostId: j['lost_found_post_id'] as String?,
    lostFoundTitle:
        (j['lost_found'] as Map<String, dynamic>?)?['title'] as String?,
  );
}

class ReportsRepository {
  ReportsRepository(this._client);

  final SupabaseClient _client;
  static const _bucket = 'report-photos';

  Future<void> submit({
    required String reporterId,
    required ReportType type,
    required String description,
    String? borrowingId,
    String? itemId,
    String? reportedUserId,
    String? lostFoundPostId,
    List<Uint8List> photos = const [],
  }) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final paths = <String>[];
    for (var i = 0; i < photos.length; i++) {
      final path = '$reporterId/report-$stamp-$i.jpg';
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            photos[i],
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      paths.add(path);
    }
    await _client.from('user_reports').insert({
      'reporter_id': reporterId,
      'type': type.db,
      'description': description.trim(),
      'borrowing_id': borrowingId,
      'item_id': itemId,
      'reported_user_id': reportedUserId,
      'lost_found_post_id': lostFoundPostId,
      'photo_paths': paths,
    });
  }

  Future<List<Report>> mine(String userId) async {
    final rows = await _client
        .from('user_reports')
        .select(Report.select)
        .eq('reporter_id', userId)
        .order('created_at', ascending: false);
    return rows.map(Report.fromJson).toList();
  }

  // ---------- Admin (RLS: admins only) ----------

  Future<List<Report>> all() async {
    final rows = await _client
        .from('user_reports')
        .select(Report.select)
        .order('created_at', ascending: false);
    return rows.map(Report.fromJson).toList();
  }

  Future<void> setStatus({
    required String reportId,
    required ReportStatus status,
    required String adminId,
    String? note,
  }) => _client
      .from('user_reports')
      .update({
        'status': status.db,
        'admin_note': (note == null || note.trim().isEmpty)
            ? null
            : note.trim(),
        'reviewed_by': adminId,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      })
      .eq('id', reportId);

  Future<String> photoUrl(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 600);
}
