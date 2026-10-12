import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/constants/campus.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/item.dart';
import '../../listings/data/explore_filters.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../listings/providers/items_providers.dart';

/// Lets Home's search bar ask Explore to focus its search field.
class ExploreFocusRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final exploreFocusRequestProvider = NotifierProvider<ExploreFocusRequest, int>(
  ExploreFocusRequest.new,
);

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(exploreFiltersProvider).query;
    if (ref.read(exploreFocusRequestProvider) > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focus.requestFocus(),
      );
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Wait until the user stops typing before searching.
  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      ref
          .read(exploreFiltersProvider.notifier)
          .update((f) => f.copyWith(query: value));
    });
  }

  void _update(ExploreFilters Function(ExploreFilters) change) =>
      ref.read(exploreFiltersProvider.notifier).update(change);

  @override
  Widget build(BuildContext context) {
    ref.listen(exploreFocusRequestProvider, (_, _) => _focus.requestFocus());
    final filters = ref.watch(exploreFiltersProvider);
    final results = ref.watch(exploreResultsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Explore')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const Key('explore-search'),
              controller: _search,
              focusNode: _focus,
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              onSubmitted: (v) {
                _debounce?.cancel();
                _update((f) => f.copyWith(query: v));
              },
              decoration: InputDecoration(
                hintText: 'Search items',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          _update((f) => f.copyWith(query: ''));
                          setState(() {});
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterChip(
                  avatar: Icon(
                    Icons.tune_rounded,
                    size: 18,
                    color: filters.activeCount > 0
                        ? Colors.white
                        : AppColors.navy,
                  ),
                  label: Text(
                    filters.activeCount == 0
                        ? 'Filters'
                        : 'Filters (${filters.activeCount})',
                  ),
                  selected: filters.activeCount > 0,
                  onSelected: (_) => _openFilters(context, filters),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Free only'),
                  selected: filters.freeOnly,
                  onSelected: (v) => _update((f) => f.copyWith(freeOnly: v)),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Available today'),
                  selected: filters.availableToday,
                  onSelected: (v) =>
                      _update((f) => f.copyWith(availableToday: v)),
                ),
                const SizedBox(width: 8),
                _SortChip(
                  value: filters.sort,
                  onChanged: (s) => _update((f) => f.copyWith(sort: s)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          const Divider(),
          Expanded(
            child: results.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(exploreResultsProvider),
              ),
              data: (items) => RefreshIndicator(
                onRefresh: () => ref.refresh(exploreResultsProvider.future),
                child: items.isEmpty
                    ? ListView(
                        children: [
                          EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No matching items',
                            message: 'Try a different word or fewer filters.',
                            action: filters.activeCount > 0
                                ? OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(160, 44),
                                    ),
                                    onPressed: () => ref
                                        .read(exploreFiltersProvider.notifier)
                                        .reset(),
                                    child: const Text('Clear filters'),
                                  )
                                : null,
                          ),
                        ],
                      )
                    : ListView.separated(
                        itemCount: items.length + 1,
                        separatorBuilder: (_, i) => i == 0
                            ? const SizedBox.shrink()
                            : const Divider(indent: 16, endIndent: 16),
                        itemBuilder: (_, i) => i == 0
                            ? Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  16,
                                  0,
                                ),
                                child: Text(
                                  '${items.length} ${items.length == 1 ? 'item' : 'items'}',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              )
                            : ItemTile(item: items[i - 1]),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openFilters(
    BuildContext context,
    ExploreFilters current,
  ) async {
    final result = await showModalBottomSheet<ExploreFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: current),
    );
    if (result != null) _update((_) => result);
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({required this.value, required this.onChanged});

  final ItemSort value;
  final ValueChanged<ItemSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<ItemSort>(
      tooltip: 'Sort',
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final s in ItemSort.values)
          PopupMenuItem(value: s, child: Text(s.label)),
      ],
      child: Chip(
        avatar: const Icon(Icons.swap_vert_rounded, size: 18),
        label: Text(value.label),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.initial});

  final ExploreFilters initial;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late ExploreFilters _f = widget.initial;

  static const _priceOptions = [null, 3000, 5000, 10000];

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filters', style: Theme.of(context).textTheme.titleLarge),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  _title('Category'),
                  DropdownButtonFormField<String?>(
                    initialValue: _f.categoryId,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('All categories'),
                      ),
                      for (final c in categories)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) =>
                        setState(() => _f = _f.copyWith(categoryId: v)),
                  ),
                  _title('Price per day'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in _priceOptions)
                        ChoiceChip(
                          label: Text(
                            p == null ? 'Any' : 'Up to ${formatWon(p)}',
                          ),
                          selected: !_f.freeOnly && _f.maxPrice == p,
                          onSelected: (_) => setState(
                            () =>
                                _f = _f.copyWith(maxPrice: p, freeOnly: false),
                          ),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Free items only'),
                    value: _f.freeOnly,
                    onChanged: (v) =>
                        setState(() => _f = _f.copyWith(freeOnly: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available today'),
                    value: _f.availableToday,
                    onChanged: (v) =>
                        setState(() => _f = _f.copyWith(availableToday: v)),
                  ),
                  _title('Condition'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in ItemCondition.values)
                        FilterChip(
                          label: Text(c.label),
                          selected: _f.conditions.contains(c),
                          onSelected: (v) => setState(() {
                            final next = {..._f.conditions};
                            v ? next.add(c) : next.remove(c);
                            _f = _f.copyWith(conditions: next);
                          }),
                        ),
                    ],
                  ),
                  _title('Campus pickup area'),
                  DropdownButtonFormField<String?>(
                    initialValue: _f.pickupArea,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Anywhere on campus'),
                      ),
                      for (final a in pickupAreas)
                        DropdownMenuItem(value: a, child: Text(a)),
                    ],
                    onChanged: (v) =>
                        setState(() => _f = _f.copyWith(pickupArea: v)),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(
                      () => _f = ExploreFilters(query: _f.query, sort: _f.sort),
                    ),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, _f),
                    child: const Text('Show results'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
