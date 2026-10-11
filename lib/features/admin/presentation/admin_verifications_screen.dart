import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../../verification/data/verification_repository.dart';
import '../../verification/providers/verification_providers.dart';

/// Admin queue of pending student verifications.
/// The screen hides itself from non-admins, and the database independently
/// refuses non-admin reviews (admin_review_verification checks is_admin()).
class AdminVerificationsScreen extends ConsumerWidget {
  const AdminVerificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(currentProfileProvider).value?.isAdmin ?? false;
    final requests = ref.watch(pendingVerificationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Verification requests')),
      body: !isAdmin
          ? const Center(child: Text('Administrators only.'))
          : requests.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(pendingVerificationsProvider),
              ),
              data: (list) => RefreshIndicator(
                onRefresh: () =>
                    ref.refresh(pendingVerificationsProvider.future),
                child: list.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 160),
                          Icon(
                            Icons.task_alt_rounded,
                            size: 48,
                            color: AppColors.success,
                          ),
                          SizedBox(height: 12),
                          Center(child: Text('No pending requests')),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _RequestCard(record: list[i]),
                      ),
              ),
            ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.record});

  final VerificationRecord record;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  late final Future<String> _documentUrl = ref
      .read(verificationRepositoryProvider)
      .documentUrl(widget.record.documentPath);
  bool _busy = false;

  Future<void> _review(bool approve) async {
    String? note;
    if (!approve) {
      note = await _askReason();
      if (note == null) return; // cancelled
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(verificationRepositoryProvider)
          .review(widget.record.id, approve: approve, note: note);
      ref.invalidate(pendingVerificationsProvider);
      if (mounted) {
        showSnack(
          context,
          approve
              ? '${widget.record.studentName} is now verified.'
              : 'Request rejected.',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askReason() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reason for rejection'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'e.g. The photo is blurry. Please upload a clearer one.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.6,
            child: ColoredBox(
              color: AppColors.surfaceGrey,
              child: FutureBuilder<String>(
                future: _documentUrl,
                builder: (_, snap) {
                  if (snap.hasError) {
                    return const _DocumentMissing();
                  }
                  if (!snap.hasData) return const LoadingView();
                  return Image.network(
                    snap.data!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const _DocumentMissing(),
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.studentName ?? 'Unknown student',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '${r.universityName ?? ''} · Student no. ${r.studentNumber}',
                ),
                const SizedBox(height: 2),
                Text(
                  'Submitted ${DateFormat('MMM d, HH:mm').format(r.createdAt)}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _review(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                        ),
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : () => _review(true),
                        child: const Text('Approve'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentMissing extends StatelessWidget {
  const _DocumentMissing();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.broken_image_outlined, color: AppColors.textSecondary),
        SizedBox(height: 4),
        Text(
          'Document image unavailable',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}
