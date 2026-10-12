import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/profile.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/verification_repository.dart';
import '../providers/verification_providers.dart';

/// Shows the student's verification status and, when needed, the form to
/// submit a student-ID photo for admin review.
class VerificationScreen extends ConsumerWidget {
  const VerificationScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(currentProfileProvider);
    ref.invalidate(myVerificationProvider);
    await ref.read(currentProfileProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final latest = ref.watch(myVerificationProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Student verification')),
      body: switch ((profile, latest)) {
        (AsyncError(:final error), _) || (_, AsyncError(:final error)) =>
          ErrorView(error: error, onRetry: () => _refresh(ref)),
        (AsyncData(value: final p?), AsyncData(value: final v)) =>
          RefreshIndicator(
            onRefresh: () => _refresh(ref),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _StatusCard(profile: p, latest: v),
                const SizedBox(height: 24),
                if (p.verificationStatus == VerificationStatus.unverified ||
                    p.verificationStatus == VerificationStatus.rejected)
                  _SubmitForm(profile: p),
              ],
            ),
          ),
        _ => const LoadingView(),
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.profile, required this.latest});

  final Profile profile;
  final VerificationRecord? latest;

  @override
  Widget build(BuildContext context) {
    final (
      IconData icon,
      Color color,
      String title,
      String body,
    ) = switch (profile.verificationStatus) {
      VerificationStatus.verified => (
        Icons.verified_rounded,
        AppColors.success,
        'You are a verified student',
        'You can borrow, lend and chat with other students at ${profile.universityName ?? 'your university'}.',
      ),
      VerificationStatus.pending => (
        Icons.hourglass_top_rounded,
        AppColors.warning,
        'Verification under review',
        'An administrator is checking your student ID. This usually takes less than a day. '
            'Pull down to refresh.',
      ),
      VerificationStatus.rejected => (
        Icons.error_outline_rounded,
        AppColors.danger,
        'Verification not approved',
        latest?.adminNote ??
            'Please check your photo and student number, then submit again.',
      ),
      VerificationStatus.unverified => (
        Icons.shield_outlined,
        AppColors.primaryInk,
        'Verify your student status',
        'Only verified students can borrow, lend and chat. This keeps BorrowSafe safe for everyone.\n\n'
            '1. Enter your student number\n'
            '2. Add a clear photo of your student ID card\n'
            '3. An administrator reviews it (your ID is never shown to other students)',
      ),
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(body, style: const TextStyle(height: 1.45)),
          if (latest != null &&
              profile.verificationStatus == VerificationStatus.pending) ...[
            const SizedBox(height: 12),
            Text(
              'Submitted ${DateFormat('MMM d, HH:mm').format(latest!.createdAt)} · '
              'Student no. ${latest!.maskedStudentNumber}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SubmitForm extends ConsumerStatefulWidget {
  const _SubmitForm({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_SubmitForm> createState() => _SubmitFormState();
}

class _SubmitFormState extends ConsumerState<_SubmitForm> {
  final _formKey = GlobalKey<FormState>();
  final _studentNumber = TextEditingController();
  Uint8List? _photo;
  bool _submitting = false;
  String? _photoError;

  @override
  void dispose() {
    _studentNumber.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _photo = bytes;
        _photoError = null;
      });
    } catch (e) {
      if (mounted) {
        showSnack(
          context,
          'Could not open the ${source.name}: ${friendlyError(e)}',
        );
      }
    }
  }

  Future<void> _submit() async {
    final formOk = _formKey.currentState!.validate();
    setState(
      () => _photoError = _photo == null
          ? 'Add a photo of your student ID'
          : null,
    );
    if (!formOk || _photo == null) return;
    if (widget.profile.universityId == null) {
      showSnack(context, 'Please select your university first.');
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref
          .read(verificationRepositoryProvider)
          .submit(
            userId: widget.profile.id,
            universityId: widget.profile.universityId!,
            studentNumber: _studentNumber.text,
            imageBytes: _photo!,
          );
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myVerificationProvider);
      if (mounted) {
        showSnack(
          context,
          'Submitted! We will notify you when it is reviewed.',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      // After the first validation, errors update as the user types.
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('University', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Text(widget.profile.universityName ?? 'Not selected'),
          const SizedBox(height: 20),
          Text('Student number', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          TextFormField(
            key: const Key('verify-student-number'),
            controller: _studentNumber,
            decoration: const InputDecoration(hintText: 'e.g. 20231234'),
            validator: Validators.studentNumber,
          ),
          const SizedBox(height: 20),
          Text(
            'Student ID photo',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          AspectRatio(
            aspectRatio: 1.6,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.surfaceGrey,
                borderRadius: BorderRadius.circular(AppTheme.radius),
                border: Border.all(
                  color: _photoError != null
                      ? AppColors.danger
                      : AppColors.border,
                ),
              ),
              child: _photo != null
                  ? Image.memory(_photo!, fit: BoxFit.cover)
                  : const Center(
                      child: Icon(
                        Icons.badge_outlined,
                        size: 48,
                        color: AppColors.textSecondary,
                      ),
                    ),
            ),
          ),
          if (_photoError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 12),
              child: Text(
                _photoError!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _submitting
                      ? null
                      : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Camera'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('verify-gallery'),
                  onPressed: _submitting
                      ? null
                      : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Your ID photo is stored privately and only administrators can see it.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('verify-submit'),
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.navy,
                    ),
                  )
                : const Text('Submit for review'),
          ),
        ],
      ),
    );
  }
}
