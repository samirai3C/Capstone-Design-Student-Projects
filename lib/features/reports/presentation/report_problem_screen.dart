import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/reports_repository.dart';
import '../providers/reports_providers.dart';

/// Report a borrowing problem, a listing, or a general issue.
class ReportProblemScreen extends ConsumerStatefulWidget {
  const ReportProblemScreen({
    super.key,
    this.borrowingId,
    this.itemId,
    this.reportedUserId,
    this.lostFoundPostId,
    this.about,
  });

  final String? borrowingId;
  final String? itemId;
  final String? reportedUserId;
  final String? lostFoundPostId;
  final String? about; // e.g. item title, shown for context

  @override
  ConsumerState<ReportProblemScreen> createState() =>
      _ReportProblemScreenState();
}

class _ReportProblemScreenState extends ConsumerState<ReportProblemScreen> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  ReportType? _type;
  final List<Uint8List> _photos = [];
  bool _sending = false;

  List<ReportType> get _types => widget.borrowingId != null
      ? [
          ReportType.itemNotReturned,
          ReportType.itemDamaged,
          ReportType.depositNotReturned,
          ReportType.paymentProblem,
          ReportType.incorrectDescription,
          ReportType.other,
        ]
      : widget.itemId != null || widget.lostFoundPostId != null
      ? [
          ReportType.incorrectDescription,
          ReportType.inappropriateListing,
          ReportType.other,
        ]
      : ReportType.values;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    try {
      final files = await ImagePicker().pickMultiImage(
        maxWidth: 1600,
        imageQuality: 80,
        limit: 3,
      );
      final bytes = [
        for (final f in files.take(3 - _photos.length)) await f.readAsBytes(),
      ];
      setState(() => _photos.addAll(bytes));
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(reportsRepositoryProvider)
          .submit(
            reporterId: ref.read(currentUserIdProvider).value!,
            type: _type!,
            description: _description.text,
            borrowingId: widget.borrowingId,
            itemId: widget.itemId,
            reportedUserId: widget.reportedUserId,
            lostFoundPostId: widget.lostFoundPostId,
            photos: _photos,
          );
      ref.invalidate(myReportsProvider);
      if (!mounted) return;
      showSnack(context, 'Report sent. An administrator will review it.');
      context.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showSnack(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report a problem')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.about != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceGrey,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'About: ${widget.about}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            Text(
              'What happened?',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ReportType>(
              key: const Key('report-type'),
              initialValue: _type,
              isExpanded: true,
              hint: const Text('Choose a problem type'),
              items: [
                for (final t in _types)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (v) => setState(() => _type = v),
              validator: (v) => v == null ? 'Choose a problem type' : null,
            ),
            const SizedBox(height: 20),
            Text('Description', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('report-description'),
              controller: _description,
              minLines: 4,
              maxLines: 8,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Describe the problem: what happened, when, and what you have tried.',
                counterText: '',
              ),
              validator: (v) => (v?.trim().length ?? 0) < 5
                  ? 'Please describe the problem'
                  : null,
            ),
            const SizedBox(height: 20),
            Text(
              'Photos (optional, up to 3)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _photos)
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          p,
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: () => setState(() => _photos.remove(p)),
                          child: const CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.black54,
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                if (_photos.length < 3)
                  InkWell(
                    onTap: _addPhoto,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceGrey,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(
                        Icons.add_a_photo_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Photos are private: only administrators can see them.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 28),
            FilledButton(
              key: const Key('report-submit'),
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.navy,
                      ),
                    )
                  : const Text('Send report'),
            ),
          ],
        ),
      ),
    );
  }
}
