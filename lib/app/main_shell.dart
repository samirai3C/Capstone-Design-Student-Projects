import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/borrowing/providers/borrowing_providers.dart';
import '../features/chat/providers/chat_providers.dart';
import '../features/notifications/providers/notifications_providers.dart';
import '../features/verification/presentation/verification_banner.dart';
import 'theme.dart';

/// The bottom navigation: [Home] [Lost & Found] [+ Lend] [Chats] [My Page].
///
/// Home, Lost & Found, Chats and My Page are tabs that keep their own state
/// (scroll position etc.). "Lend" is an action: it opens the full-screen
/// create-listing form on top of the tabs.
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  // Navigation bar index -> shell branch index (index 2 is the Lend button).
  static const _branchForDestination = [0, 1, null, 2, 3];

  int get _selectedDestination {
    final branch = navigationShell.currentIndex;
    return _branchForDestination.indexOf(branch);
  }

  Future<void> _onSelect(
    BuildContext context,
    WidgetRef ref,
    int destination,
  ) async {
    final branch = _branchForDestination[destination];
    if (branch == null) {
      // Only verified students may lend.
      if (await ensureVerified(context, ref) && context.mounted) {
        context.push('/lend');
      }
      return;
    }
    navigationShell.goBranch(
      branch,
      // Tapping the current tab again scrolls/returns to its first page.
      initialLocation: branch == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Live updates for chats and borrowings while logged in.
    ref.watch(chatLiveUpdatesProvider);
    ref.watch(borrowingLiveUpdatesProvider);
    ref.watch(notificationsLiveProvider);
    final chatBadge = ref.watch(unreadMessagesProvider);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedDestination,
          onDestinationSelected: (i) => _onSelect(context, ref, i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            const NavigationDestination(
              icon: Icon(Icons.travel_explore_outlined),
              selectedIcon: Icon(Icons.travel_explore_rounded),
              label: 'Lost & Found',
            ),
            NavigationDestination(
              // Emphasised Lend action: raised orange circle.
              icon: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: AppColors.onPrimary,
                  size: 28,
                ),
              ),
              label: 'Lend',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: chatBadge > 0,
                label: Text('$chatBadge'),
                child: const Icon(Icons.chat_bubble_outline_rounded),
              ),
              selectedIcon: Badge(
                isLabelVisible: chatBadge > 0,
                label: Text('$chatBadge'),
                child: const Icon(Icons.chat_bubble_rounded),
              ),
              label: 'Chats',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'My Page',
            ),
          ],
        ),
      ),
    );
  }
}
