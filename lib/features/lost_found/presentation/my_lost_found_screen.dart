import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/common.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../data/lost_found_repository.dart';
import '../providers/lost_found_providers.dart';
import 'lost_found_widgets.dart';

/// "My posts" and "My claims" for Lost & Found.
class MyLostFoundScreen extends ConsumerWidget {
  const MyLostFoundScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = ref.watch(myLostFoundPostsProvider);
    final claims = ref.watch(myLostFoundClaimsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My Lost & Found'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'My posts'),
              Tab(text: 'My claims & replies'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            RefreshIndicator(
              onRefresh: () => ref.refresh(myLostFoundPostsProvider.future),
              child: posts.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(myLostFoundPostsProvider),
                ),
                data: (list) => list.isEmpty
                    ? ListView(
                        children: const [
                          EmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: 'No posts yet',
                            message:
                                'Posts you create in Lost & Found appear here.',
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: list.length,
                        itemBuilder: (_, i) =>
                            LostFoundPostCard(post: list[i], showStatus: true),
                      ),
              ),
            ),
            RefreshIndicator(
              onRefresh: () => ref.refresh(myLostFoundClaimsProvider.future),
              child: claims.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(myLostFoundClaimsProvider),
                ),
                data: (list) {
                  final withPost = list.where((c) => c.post != null).toList();
                  if (withPost.isEmpty) {
                    return ListView(
                      children: const [
                        EmptyState(
                          icon: Icons.back_hand_outlined,
                          title: 'No claims or replies',
                          message: 'When you claim a found item or reply to a lost one, it appears here.',
                        ),
                      ],
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: withPost.length,
                    itemBuilder: (_, i) {
                      final c = withPost[i];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LostFoundPostCard(post: c.post!, showStatus: true),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(28, 0, 28, 8),
                            child: Text(
                              c.post!.kind == LostFoundKind.found
                                  ? 'Your claim: ${c.status.label}'
                                  : 'You replied',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: switch (c.status) {
                                  ClaimStatus.accepted => AppColors.success,
                                  ClaimStatus.rejected => AppColors.danger,
                                  ClaimStatus.pending =>
                                    AppColors.textSecondary,
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
