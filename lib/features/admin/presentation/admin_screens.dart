import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/providers/supabase_provider.dart';
import '../../auth/providers/auth_providers.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../listings/providers/items_providers.dart';
import '../../reports/data/reports_repository.dart';
import '../../reports/providers/reports_providers.dart';
import '../../verification/providers/verification_providers.dart';
import '../data/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(ref.watch(supabaseClientProvider)),
);

final adminUniversitiesProvider = FutureProvider<List<AdminUniversity>>(
  (ref) => ref.watch(adminRepositoryProvider).universities(),
);

/// Wraps admin screens: non-admins see a message instead. (The database
/// enforces admin rights independently.)
class _AdminOnly extends ConsumerWidget {
  const _AdminOnly({required this.title, required this.child, this.actions});

  final String title;
  final Widget child;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(currentProfileProvider).value?.isAdmin ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: isAdmin ? actions : null),
      body: isAdmin ? child : const Center(child: Text('Administrators only.')),
    );
  }
}

Future<String?> _askText(
  BuildContext context, {
  required String title,
  String hint = '',
  String? initial,
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

// ============================================================
// Admin home
// ============================================================
class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingVerifications = ref
        .watch(pendingVerificationsProvider)
        .value
        ?.length;
    final openReports = ref
        .watch(adminReportsProvider)
        .value
        ?.where((r) => r.isOpen)
        .length;

    Widget tile(
      IconData icon,
      String title,
      String route, [
      int? count,
    ]) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: IconTile(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if ((count ?? 0) > 0) Badge(label: Text('$count')),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: () => context.push(route),
    );

    return _AdminOnly(
      title: 'Admin tools',
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(pendingVerificationsProvider);
          ref.invalidate(adminReportsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _AdminSummary(
              pendingVerifications: pendingVerifications,
              openReports: openReports,
            ),
            const SizedBox(height: 16),
            CardGroup(
              children: [
                tile(
                  Icons.how_to_reg_outlined,
                  'Verification requests',
                  '/admin/verifications',
                  pendingVerifications,
                ),
                tile(
                  Icons.flag_outlined,
                  'Reports & problems',
                  '/admin/reports',
                  openReports,
                ),
                tile(
                  Icons.school_outlined,
                  'Universities',
                  '/admin/universities',
                ),
                tile(Icons.manage_accounts_outlined, 'Users', '/admin/users'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Navy summary card with the real number of items waiting for an admin.
class _AdminSummary extends StatelessWidget {
  const _AdminSummary({this.pendingVerifications, this.openReports});

  final int? pendingVerifications;
  final int? openReports;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, int? value) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value == null ? '–' : '$value',
              style: const TextStyle(
                color: AppColors.primary, // 8.0:1 on navy
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.admin_panel_settings_rounded,
                color: AppColors.primary,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Waiting for review',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              stat('Verifications', pendingVerifications),
              const SizedBox(width: 10),
              stat('Open reports', openReports),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Reports
// ============================================================
class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen> {
  bool _showClosed = false;

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(adminReportsProvider);
    return _AdminOnly(
      title: 'Reports',
      actions: [
        FilterChip(
          label: const Text('Show closed'),
          selected: _showClosed,
          onSelected: (v) => setState(() => _showClosed = v),
        ),
        const SizedBox(width: 8),
      ],
      child: reports.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(adminReportsProvider),
        ),
        data: (all) {
          final list = all.where((r) => _showClosed || r.isOpen).toList();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(adminReportsProvider.future),
            child: list.isEmpty
                ? ListView(
                    children: const [
                      EmptyState(
                        icon: Icons.task_alt_rounded,
                        title: 'No open reports',
                        message: 'Problems reported by students appear here.',
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _ReportCard(report: list[i]),
                  ),
          );
        },
      ),
    );
  }
}

class _ReportCard extends ConsumerStatefulWidget {
  const _ReportCard({required this.report});

  final Report report;

  @override
  ConsumerState<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends ConsumerState<_ReportCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(adminReportsProvider);
      if (mounted) showSnack(context, done);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(ReportStatus status) async {
    String? note;
    if (status != ReportStatus.inReview) {
      note = await _askText(
        context,
        title: status == ReportStatus.resolved
            ? 'Resolution note'
            : 'Reason for closing',
        hint: 'Shown to the student who reported it',
      );
      if (note == null) return;
    }
    await _run(
      () => ref
          .read(reportsRepositoryProvider)
          .setStatus(
            reportId: widget.report.id,
            status: status,
            adminId: ref.read(currentUserIdProvider).value!,
            note: note,
          ),
      'Report marked ${status.label.toLowerCase()}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final admin = ref.read(adminRepositoryProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.type.label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  r.status.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: r.isOpen ? AppColors.warning : AppColors.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'From ${r.reporterName} · ${timeAgo(r.createdAt)}'
              '${r.reportedUserName != null ? '\nAbout ${r.reportedUserName}${r.reportedUserRestricted ? ' (restricted)' : ''}' : ''}'
              '${r.itemTitle != null ? '\nItem: ${r.itemTitle}' : ''}'
              '${r.lostFoundTitle != null ? '\nLost & Found: ${r.lostFoundTitle}' : ''}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(r.description, style: const TextStyle(height: 1.4)),
            if (r.photoPaths.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 80,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final p in r.photoPaths) _PrivatePhoto(path: p),
                  ],
                ),
              ),
            ],
            if (r.adminNote != null) ...[
              const SizedBox(height: 8),
              Text(
                'Note: ${r.adminNote}',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (r.borrowingId != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () =>
                        context.push('/borrowings/${r.borrowingId}'),
                    child: const Text('Open borrowing'),
                  ),
                if (r.itemId != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () => context.push('/items/${r.itemId}'),
                    child: const Text('View item'),
                  ),
                // Admins remove posts from the post's own menu.
                if (r.lostFoundPostId != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () =>
                        context.push('/lost-found/${r.lostFoundPostId}'),
                    child: const Text('View post'),
                  ),
                if (r.itemId != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            await admin.setItemStatus(r.itemId!, 'paused');
                            ref.invalidate(homeFeedProvider);
                          }, 'Listing hidden.'),
                    child: const Text('Hide listing'),
                  ),
                if (r.reportedUserId != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      foregroundColor: AppColors.danger,
                    ),
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => admin.setRestricted(
                              r.reportedUserId!,
                              !r.reportedUserRestricted,
                            ),
                            r.reportedUserRestricted
                                ? 'User unrestricted.'
                                : 'User restricted.',
                          ),
                    child: Text(
                      r.reportedUserRestricted
                          ? 'Unrestrict user'
                          : 'Restrict user',
                    ),
                  ),
              ],
            ),
            if (r.isOpen) ...[
              const Divider(height: 24),
              Row(
                children: [
                  if (r.status == ReportStatus.open)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _setStatus(ReportStatus.inReview),
                      child: const Text('In review'),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _setStatus(ReportStatus.dismissed),
                    child: const Text('Dismiss'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _setStatus(ReportStatus.resolved),
                    child: const Text('Resolve'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrivatePhoto extends ConsumerWidget {
  const _PrivatePhoto({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox.square(
        dimension: 80,
        child: FutureBuilder<String>(
          future: ref.read(reportsRepositoryProvider).photoUrl(path),
          builder: (_, s) => s.hasData
              ? Image.network(
                  s.data!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined),
                )
              : const ColoredBox(color: AppColors.surfaceGrey),
        ),
      ),
    ),
  );
}

// ============================================================
// Universities
// ============================================================
class AdminUniversitiesScreen extends ConsumerWidget {
  const AdminUniversitiesScreen({super.key});

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() f,
  ) async {
    try {
      await f();
      ref.invalidate(adminUniversitiesProvider);
      ref.invalidate(universitiesProvider);
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(adminUniversitiesProvider);
    final repo = ref.read(adminRepositoryProvider);
    return _AdminOnly(
      title: 'Universities',
      actions: [
        IconButton(
          tooltip: 'Add university',
          icon: const Icon(Icons.add_rounded),
          onPressed: () async {
            final name = await _askText(
              context,
              title: 'University name',
              hint: 'e.g. Pukyong National University',
            );
            if (name == null || name.trim().length < 3 || !context.mounted) {
              return;
            }
            final domain = await _askText(
              context,
              title: 'Student email domain (optional)',
              hint: 'e.g. pukyong.ac.kr',
            );
            if (!context.mounted) return;
            await _run(context, ref, () => repo.addUniversity(name, domain));
          },
        ),
      ],
      child: list.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(adminUniversitiesProvider),
        ),
        data: (unis) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 16),
              child: Text(
                'If an email domain is set, students who confirm an email at that domain are verified automatically. '
                'Otherwise they are verified by admin review.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            ),
            CardGroup(
              children: [
                for (final u in unis)
                  SwitchListTile(
                    title: Text(u.name),
                    subtitle: Text(
                      u.emailDomain == null
                          ? 'Admin review only · tap to set email domain'
                          : 'Email domain: ${u.emailDomain}',
                    ),
                    value: u.isActive,
                    onChanged: (v) => _run(
                      context,
                      ref,
                      () => repo.updateUniversity(u.id, isActive: v),
                    ),
                    secondary: IconButton(
                      tooltip: 'Edit email domain',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        final d = await _askText(
                          context,
                          title: 'Email domain',
                          hint: 'Leave empty for admin review only',
                          initial: u.emailDomain,
                        );
                        if (d == null || !context.mounted) return;
                        await _run(
                          context,
                          ref,
                          () => repo.updateUniversity(
                            u.id,
                            emailDomain: d.trim().isEmpty ? null : d,
                            clearDomain: d.trim().isEmpty,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// Users
// ============================================================
final _adminUserQueryProvider = NotifierProvider<_Query, String>(_Query.new);

class _Query extends Notifier<String> {
  @override
  String build() => '';

  void set(String v) => state = v;
}

final adminUsersProvider = FutureProvider<List<AdminUser>>(
  (ref) => ref
      .watch(adminRepositoryProvider)
      .users(ref.watch(_adminUserQueryProvider)),
);

class AdminUsersScreen extends ConsumerWidget {
  const AdminUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(adminUsersProvider);
    final myId = ref.watch(currentUserIdProvider).value;
    return _AdminOnly(
      title: 'Users',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search by name',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onSubmitted: (v) =>
                  ref.read(_adminUserQueryProvider.notifier).set(v),
            ),
          ),
          Expanded(
            child: users.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(adminUsersProvider),
              ),
              data: (list) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text(
                      'Switch on to restrict a user. Their listings are paused '
                      'until you switch it off again.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (list.isEmpty)
                    const EmptyState(
                      icon: Icons.person_search_rounded,
                      title: 'No users found',
                    )
                  else
                    CardGroup(
                      children: [
                        for (final u in list)
                          SwitchListTile(
                            title: Text(
                              u.fullName + (u.isAdmin ? ' (admin)' : ''),
                            ),
                            subtitle: Text(
                              '${u.status}${u.isRestricted ? ' · RESTRICTED' : ''}',
                            ),
                            value: u.isRestricted,
                            activeTrackColor: AppColors.danger,
                            onChanged: u.id == myId
                                ? null
                                : (v) async {
                                    try {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .setRestricted(u.id, v);
                                      ref.invalidate(adminUsersProvider);
                                      if (context.mounted) {
                                        showSnack(
                                          context,
                                          v
                                              ? '${u.fullName} restricted; listings paused.'
                                              : '${u.fullName} unrestricted.',
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        showSnack(context, friendlyError(e));
                                      }
                                    }
                                  },
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
