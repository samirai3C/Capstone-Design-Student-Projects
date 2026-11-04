import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/common.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../verification/presentation/verification_banner.dart';
import '../data/lost_found_repository.dart';
import '../providers/lost_found_providers.dart';
import 'lost_found_widgets.dart';

/// The Lost & Found tab: Lost / Found switch, search, category chips and
/// the list of open posts at the student's university.
class LostFoundScreen extends ConsumerStatefulWidget {
  const LostFoundScreen({super.key});

  @override
  ConsumerState<LostFoundScreen> createState() => _LostFoundScreenState();
}

class _LostFoundScreenState extends ConsumerState<LostFoundScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(lostFoundFiltersProvider).query;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _update(LostFoundFilters Function(LostFoundFilters) change) =>
      ref.read(lostFoundFiltersProvider.notifier).update(change);

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _update((f) => f.copyWith(query: value)),
    );
  }

  Future<void> _newPost() async {
    if (!await ensureVerified(context, ref) || !mounted) return;
    final kind = ref.read(lostFoundFiltersProvider).kind;
    context.push('/lost-found/new?kind=${kind.name}');
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(lostFoundFiltersProvider);
    final feed = ref.watch(lostFoundFeedProvider);
    final lost = filters.kind == LostFoundKind.lost;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lost & Found'),
        actions: [
          IconButton(
            tooltip: 'My posts and claims',
            icon: const Icon(Icons.inventory_2_outlined),
            onPressed: () => context.push('/lost-found/mine'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('lost-found-post'),
        onPressed: _newPost,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Post'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<LostFoundKind>(
                key: const Key('lost-found-kind'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: LostFoundKind.lost,
                    icon: Icon(Icons.search_off_rounded),
                    label: Text('Lost'),
                  ),
                  ButtonSegment(
                    value: LostFoundKind.found,
                    icon: Icon(Icons.volunteer_activism_outlined),
                    label: Text('Found'),
                  ),
                ],
                selected: {filters.kind},
                onSelectionChanged: (s) =>
                    _update((f) => f.copyWith(kind: s.first)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('lost-found-search'),
              controller: _search,
              onChanged: _onQueryChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: lost
                    ? 'Search lost items, e.g. "AirPods"'
                    : 'Search found items, e.g. "student ID"',
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('All'),
                    selected: filters.category == null,
                    onSelected: (_) =>
                        _update((f) => f.copyWith(category: () => null)),
                  ),
                ),
                for (final c in LostFoundCategory.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        c.icon,
                        size: 18,
                        color: filters.category == c
                            ? AppColors.onPrimary
                            : AppColors.navy,
                      ),
                      label: Text(c.label),
                      selected: filters.category == c,
                      onSelected: (_) => _update(
                        (f) => f.copyWith(
                          category: () => f.category == c ? null : c,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(lostFoundFeedProvider.future),
              child: feed.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(lostFoundFeedProvider),
                ),
                data: (posts) => posts.isEmpty
                    ? ListView(
                        children: [
                          EmptyState(
                            icon: lost
                                ? Icons.search_off_rounded
                                : Icons.volunteer_activism_outlined,
                            title: lost
                                ? 'No lost items posted'
                                : 'No found items posted',
                            message: lost
                                ? 'Lost something on campus? Post it so others can keep an eye out.'
                                : 'Found something? Post it to help it get back to its owner.',
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: posts.length,
                        itemBuilder: (_, i) =>
                            LostFoundPostCard(post: posts[i]),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
