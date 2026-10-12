import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../providers/reports_providers.dart';

class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  static const _faq = [
    (
      'How does borrowing work?',
      'Find an item, choose your dates and send a request. When the lender accepts, arrange pickup '
          'in chat. Both of you confirm the handover, and later the return.',
    ),
    (
      'How do I pay?',
      'BorrowSafe never handles money. Pay the lender directly (at handover, cash or bank transfer). '
          'Then both of you confirm the payment in the app.',
    ),
    (
      'What is the security deposit?',
      'Some lenders ask for a refundable deposit, paid at pickup and returned when the item comes back. '
          'Both sides confirm each step so there is a clear record.',
    ),
    (
      'What if something goes wrong?',
      'Open the borrowing and tap "Report a problem" (item not returned, damaged, deposit not returned…). '
          'An administrator will review it.',
    ),
    (
      'Safety tips',
      'Meet in busy places on campus, check the item together at pickup, and keep all '
          'arrangements in BorrowSafe chat.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(myReportsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Report a problem')),
      body: ListView(
        children: [
          for (final (q, a) in _faq)
            ExpansionTile(
              title: Text(
                q,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [Text(a, style: const TextStyle(height: 1.45))],
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: () => context.push('/report'),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Report a problem'),
            ),
          ),
          if (reports.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'My reports',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            for (final r in reports)
              ListTile(
                title: Text(r.type.label),
                subtitle: Text(
                  [
                    r.description,
                    if (r.adminNote != null) 'Admin: ${r.adminNote}',
                  ].join('\n'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      r.status.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: r.isOpen ? AppColors.warning : AppColors.success,
                      ),
                    ),
                    Text(
                      timeAgo(r.createdAt),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
