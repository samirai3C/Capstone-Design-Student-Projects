import 'package:flutter/material.dart';

import '../../../core/widgets/phase_placeholder.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      body: const PhasePlaceholder(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Your conversations',
        phase: 'Phase 10',
      ),
    );
  }
}
