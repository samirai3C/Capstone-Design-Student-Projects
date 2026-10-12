import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/borrowing.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/reviews_repository.dart';
import '../providers/reviews_providers.dart';

class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.rating, this.size = 16});

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        Icon(
          i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
          size: size,
          color: AppColors.warning,
        ),
    ],
  );
}

class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review, this.label});

  final Review review;
  final String? label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UserAvatar(
          name: review.reviewerName,
          url: review.reviewerAvatar,
          radius: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      label ?? review.reviewerName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    timeAgo(review.createdAt),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              StarRow(rating: review.rating),
              if (review.comment != null) ...[
                const SizedBox(height: 4),
                Text(review.comment!, style: const TextStyle(height: 1.4)),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Bottom sheet to rate the other student after a completed borrowing.
Future<void> showWriteReviewSheet(
  BuildContext context,
  WidgetRef ref,
  Borrowing b,
) async {
  final submitted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _WriteReviewSheet(borrowing: b),
  );
  if (submitted == true && context.mounted) {
    showSnack(context, 'Thanks for your review!');
  }
}

class _WriteReviewSheet extends ConsumerStatefulWidget {
  const _WriteReviewSheet({required this.borrowing});

  final Borrowing borrowing;

  @override
  ConsumerState<_WriteReviewSheet> createState() => _WriteReviewSheetState();
}

class _WriteReviewSheetState extends ConsumerState<_WriteReviewSheet> {
  final _comment = TextEditingController();
  int _rating = 0;
  bool _saving = false;

  static const _labels = ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final me = ref.read(currentUserIdProvider).value!;
    final other = widget.borrowing.otherParty(me);
    setState(() => _saving = true);
    try {
      await ref
          .read(reviewsRepositoryProvider)
          .create(
            borrowingId: widget.borrowing.id,
            reviewerId: me,
            revieweeId: other.id,
            rating: _rating,
            comment: _comment.text,
          );
      ref.invalidate(borrowingReviewsProvider(widget.borrowing.id));
      ref.invalidate(reviewsForUserProvider(other.id));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.read(currentUserIdProvider).value ?? '';
    final other = widget.borrowing.otherParty(me);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'How was borrowing with ${other.fullName}?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              widget.borrowing.item.title,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    key: Key('star-$i'),
                    tooltip: '$i star${i == 1 ? '' : 's'}',
                    iconSize: 40,
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(
                      i <= _rating
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: AppColors.warning,
                    ),
                  ),
              ],
            ),
            Text(
              _labels[_rating],
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('review-comment'),
              controller: _comment,
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Optional: e.g. "Very friendly and returned the camera on time."',
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('review-submit'),
              onPressed: _rating == 0 || _saving ? null : _submit,
              child: Text(
                _rating == 0 ? 'Tap a star to rate' : 'Submit review',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
