import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/admin/presentation/admin_screens.dart';
import '../features/admin/presentation/admin_verifications_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/profile/presentation/public_profile_screen.dart';
import '../features/profile/presentation/settings_screen.dart';
import '../features/reports/presentation/help_screen.dart';
import '../features/reports/presentation/report_problem_screen.dart';
import '../core/deep_links/auth_links.dart';
import '../features/auth/presentation/auth_link_screens.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/signup_screen.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/chat/presentation/chats_screen.dart';
import '../features/explore/presentation/explore_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/lost_found/data/lost_found_repository.dart';
import '../features/lost_found/presentation/lost_found_detail_screen.dart';
import '../features/lost_found/presentation/lost_found_form_screen.dart';
import '../features/lost_found/presentation/lost_found_screen.dart';
import '../features/lost_found/presentation/my_lost_found_screen.dart';
import '../features/borrowing/presentation/borrow_request_screen.dart';
import '../features/borrowing/presentation/borrowing_detail_screen.dart';
import '../features/borrowing/presentation/my_borrowings_screens.dart';
import '../features/chat/presentation/chat_room_screen.dart';
import '../features/listings/presentation/item_detail_screen.dart';
import '../features/listings/presentation/listing_form_screen.dart';
import '../features/listings/presentation/my_items_screens.dart';
import '../features/profile/presentation/my_page_screen.dart';
import '../features/verification/presentation/verification_screen.dart';
import 'main_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

const _publicRoutes = {'/login', '/signup'};

/// Pages opened from email links; reachable whether or not someone is logged in.
const _linkRoutes = {'/auth-callback', '/reset-password'};

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);

  // Re-run the redirect whenever the user logs in or out.
  final authChanged = ValueNotifier(0);
  ref.listen(currentUserIdProvider, (_, _) => authChanged.value++);
  ref.onDispose(authChanged.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/home',
    refreshListenable: authChanged,
    redirect: (context, state) {
      if (_linkRoutes.contains(state.matchedLocation)) return null;
      final loggedIn = auth.currentUserId != null;
      final onPublicPage = _publicRoutes.contains(state.matchedLocation);
      if (!loggedIn) return onPublicPage ? null : '/login';
      if (onPublicPage) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, state) =>
            LoginScreen(notice: state.uri.queryParameters['notice']),
      ),
      GoRoute(
        path: '/auth-callback',
        // Keyed by URL so opening another link in the same tab starts fresh.
        builder: (_, state) => AuthCallbackScreen(
          key: ValueKey(state.uri.toString()),
          params: authScreenParams(state.uri),
        ),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) => ResetPasswordScreen(
          key: ValueKey(state.uri.toString()),
          params: authScreenParams(state.uri),
        ),
      ),
      GoRoute(path: '/signup', builder: (_, _) => const SignUpScreen()),
      StatefulShellRoute(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        // Like indexedStack, but hidden tabs are excluded from focus and
        // animations. Without this, Flutter web throws when the browser
        // window regains focus and tries to focus a field in a hidden tab.
        navigatorContainerBuilder: (context, shell, children) => IndexedStack(
          index: shell.currentIndex,
          children: [
            for (final (i, child) in children.indexed)
              ExcludeFocus(
                excluding: i != shell.currentIndex,
                child: TickerMode(
                  enabled: i == shell.currentIndex,
                  child: child,
                ),
              ),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/lost-found',
                builder: (_, _) => const LostFoundScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/chats', builder: (_, _) => const ChatsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/my', builder: (_, _) => const MyPageScreen()),
            ],
          ),
        ],
      ),
      // Full-screen pages that cover the bottom navigation.
      // Search & filters (opened from the Home search bar).
      GoRoute(
        path: '/explore',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const ExploreScreen(),
      ),
      GoRoute(
        path: '/lost-found/new',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (_, state) => MaterialPage(
          fullscreenDialog: true,
          child: LostFoundFormScreen(
            initialKind: state.uri.queryParameters['kind'] == 'found'
                ? LostFoundKind.found
                : LostFoundKind.lost,
          ),
        ),
      ),
      GoRoute(
        path: '/lost-found/mine',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const MyLostFoundScreen(),
      ),
      GoRoute(
        path: '/lost-found/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) =>
            LostFoundDetailScreen(postId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/lend',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (_, _) => const MaterialPage(
          fullscreenDialog: true,
          child: ListingFormScreen(),
        ),
      ),
      GoRoute(
        path: '/items/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) =>
            ItemDetailScreen(itemId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (_, state) =>
                ListingFormScreen(itemId: state.pathParameters['id']),
          ),
          GoRoute(
            path: 'request',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (_, state) =>
                BorrowRequestScreen(itemId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/borrowings/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) =>
            BorrowingDetailScreen(borrowingId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/chats/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) =>
            ChatRoomScreen(conversationId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/my/borrowing',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => MyBorrowingScreen(
          initialTab: int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/my/lending',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const MyLendingScreen(),
      ),
      GoRoute(
        path: '/my/listings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const MyListingsScreen(),
      ),
      GoRoute(
        path: '/my/favorites',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const FavoritesScreen(),
      ),
      GoRoute(
        path: '/verify',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const VerificationScreen(),
      ),
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/users/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) =>
            PublicProfileScreen(userId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/my/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/help',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const HelpScreen(),
      ),
      GoRoute(
        path: '/report',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => ReportProblemScreen(
          borrowingId: state.uri.queryParameters['borrowing'],
          itemId: state.uri.queryParameters['item'],
          reportedUserId: state.uri.queryParameters['user'],
          lostFoundPostId: state.uri.queryParameters['lostFound'],
          about: state.uri.queryParameters['about'],
        ),
      ),
      GoRoute(
        path: '/admin',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const AdminHomeScreen(),
      ),
      GoRoute(
        path: '/admin/reports',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const AdminReportsScreen(),
      ),
      GoRoute(
        path: '/admin/universities',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const AdminUniversitiesScreen(),
      ),
      GoRoute(
        path: '/admin/users',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => const AdminUsersScreen(),
      ),
      GoRoute(
        path: '/admin/verifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const AdminVerificationsScreen(),
      ),
    ],
  );
});
