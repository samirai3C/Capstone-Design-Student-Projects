import 'package:flutter/material.dart';

import '../../../core/widgets/phase_placeholder.dart';

class CreateListingScreen extends StatelessWidget {
  const CreateListingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lend an item')),
      body: const PhasePlaceholder(
        icon: Icons.add_a_photo_outlined,
        title: 'Lend an item',
        phase: 'Phase 6',
      ),
    );
  }
}
