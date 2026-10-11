import 'package:flutter/material.dart';

import '../../../core/widgets/phase_placeholder.dart';

class MyPageScreen extends StatelessWidget {
  const MyPageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Page')),
      body: const PhasePlaceholder(
        icon: Icons.person_outline_rounded,
        title: 'Your profile and activity',
        phase: 'Phase 9',
      ),
    );
  }
}
