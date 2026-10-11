import 'package:flutter/material.dart';

import '../../../core/widgets/phase_placeholder.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('BorrowSafe')),
      body: const PhasePlaceholder(
        icon: Icons.inventory_2_outlined,
        title: 'Recently available items',
        phase: 'Phase 5',
      ),
    );
  }
}
