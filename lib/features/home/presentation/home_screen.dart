import 'package:flutter/material.dart';

import '../../../core/widgets/phase_placeholder.dart';
import '../../verification/presentation/verification_banner.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('BorrowSafe')),
      body: const Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: VerificationBanner(),
          ),
          Expanded(
            child: PhasePlaceholder(
              icon: Icons.inventory_2_outlined,
              title: 'Recently available items',
              phase: 'Phase 5',
            ),
          ),
        ],
      ),
    );
  }
}
