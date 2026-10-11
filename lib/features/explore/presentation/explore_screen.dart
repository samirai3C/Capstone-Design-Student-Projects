import 'package:flutter/material.dart';

import '../../../core/widgets/phase_placeholder.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Explore')),
      body: const PhasePlaceholder(
        icon: Icons.search,
        title: 'Search and filter items',
        phase: 'Phase 5',
      ),
    );
  }
}
