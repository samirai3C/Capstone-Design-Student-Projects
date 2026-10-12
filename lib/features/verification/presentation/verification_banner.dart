import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../shared/models/profile.dart';
import '../../auth/providers/auth_providers.dart';

/// A tappable banner reminding unverified students to verify.
/// Shows nothing for verified students.
class VerificationBanner extends ConsumerWidget {
  const VerificationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    if (profile == null) return const SizedBox.shrink();

    final (String text, Color color)? info =
        switch (profile.verificationStatus) {
          VerificationStatus.verified when profile.isRestricted => (
            'Your account is restricted. Contact support.',
            AppColors.danger,
          ),
          VerificationStatus.verified => null,
          VerificationStatus.pending => (
            'Verification under review – you can browse meanwhile.',
            AppColors.warning,
          ),
          VerificationStatus.rejected => (
            'Verification not approved. Tap to submit again.',
            AppColors.danger,
          ),
          VerificationStatus.unverified => (
            'Verify your student status to borrow and lend.',
            AppColors.primaryInk,
          ),
        };
    if (info == null) return const SizedBox.shrink();

    return Material(
      color: info.$2.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/verify'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: info.$2, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  info.$1,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Returns true when the current user may borrow/lend/chat. Otherwise shows
/// a sheet explaining how to get verified and returns false.
Future<bool> ensureVerified(BuildContext context, WidgetRef ref) async {
  final profile = await ref.read(currentProfileProvider.future);
  if (profile != null && profile.canTransact) return true;
  if (!context.mounted) return false;

  final restricted = profile?.isRestricted ?? false;
  final pending = profile?.verificationStatus == VerificationStatus.pending;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.shield_outlined,
                size: 40,
                color: AppColors.primaryInk,
              ),
              const SizedBox(height: 12),
              Text(
                restricted
                    ? 'Your account is restricted'
                    : pending
                    ? 'Verification under review'
                    : 'Verified students only',
                textAlign: TextAlign.center,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                restricted
                    ? 'An administrator restricted this account. Please use Help / Report a problem.'
                    : pending
                    ? 'You can borrow and lend as soon as an administrator approves your student ID.'
                    : 'To keep BorrowSafe safe, only verified students can borrow, lend and chat. '
                          'It takes about a minute.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              if (!restricted)
                FilledButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    context.push('/verify');
                  },
                  child: Text(pending ? 'View status' : 'Verify now'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  return false;
}
