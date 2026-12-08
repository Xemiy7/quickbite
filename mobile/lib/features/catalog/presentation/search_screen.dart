import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../application/catalog_providers.dart';
import 'widgets/catalog_cards.dart';

/// Search restaurants and dishes. Queries run 300 ms after typing stops; recent searches are kept
/// on the device only.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _field = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) unawaited(ref.read(searchControllerProvider.notifier).loadMore());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {}); // clear button visibility
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(value));
  }

  void _run(String value) => unawaited(ref.read(searchControllerProvider.notifier).search(value));

  void _useSuggestion(String value) {
    _field
      ..text = value
      ..selection = TextSelection.collapsed(offset: value.length);
    _debounce?.cancel();
    setState(() {});
    _run(value);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    final recent = ref.watch(recentSearchesProvider);
    final text = Theme.of(context).textTheme;
    final results = state.results;

    Widget body;
    if (state.query.isEmpty) {
      body = ListView(
        padding: context.centered(const EdgeInsets.all(QbSpace.page)),
        children: [
          if (recent.isNotEmpty) ...[
            SectionHeader(
              title: 'Recent searches',
              trailing: TextButton(
                onPressed: () => unawaited(
                  ref.read(recentSearchesProvider.notifier).clear(),
                ),
                child: const Text('Clear'),
              ),
            ),
            const SizedBox(height: QbSpace.sm),
            Wrap(
              spacing: QbSpace.sm,
              runSpacing: QbSpace.sm,
              children: [
                for (final q in recent)
                  ActionChip(
                    avatar: const Icon(Icons.history_rounded, size: 18),
                    label: Text(q),
                    onPressed: () => _useSuggestion(q),
                  ),
              ],
            ),
            const SizedBox(height: QbSpace.xxl),
          ],
          const SectionHeader(title: 'Try searching for'),
          const SizedBox(height: QbSpace.sm),
          Wrap(
            spacing: QbSpace.sm,
            runSpacing: QbSpace.sm,
            children: [
              for (final q in const [
                'Jollof',
                'Suya',
                'Pizza',
                'Ramen',
                'Salad',
                'Cake',
              ])
                ActionChip(label: Text(q), onPressed: () => _useSuggestion(q)),
            ],
          ),
        ],
      );
    } else if (state.loading && results == null) {
      body = const ListSkeleton(count: 3, imageHeight: 90);
    } else if (state.error != null && results == null) {
      body = ErrorView(error: state.error!, onRetry: () => _run(state.query));
    } else if (results == null || results.isEmpty) {
      body = EmptyView(
        icon: Icons.search_off_rounded,
        title: 'Nothing for "${state.query}"',
        message: 'Check the spelling, or try a cuisine like "Japanese" or a dish like "suya".',
      );
    } else {
      body = ListView(
        controller: _scroll,
        padding: context.centered(
          const EdgeInsets.fromLTRB(
            QbSpace.page,
            QbSpace.sm,
            QbSpace.page,
            QbSpace.xxxl,
          ),
        ),
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              '${results.restaurants.length} restaurant${results.restaurants.length == 1 ? '' : 's'}, '
              '${results.totalDishes} dish${results.totalDishes == 1 ? '' : 'es'}',
              style: text.bodySmall?.copyWith(color: QbColors.muted),
            ),
          ),
          if (results.restaurants.isNotEmpty) ...[
            const SizedBox(height: QbSpace.lg),
            const SectionHeader(title: 'Restaurants'),
            const SizedBox(height: QbSpace.md),
            for (final (i, r) in results.restaurants.indexed) ...[
              StaggeredEntrance(
                index: i,
                child: RestaurantCardView(restaurant: r),
              ),
              const SizedBox(height: QbSpace.lg),
            ],
          ],
          if (results.dishes.isNotEmpty) ...[
            const SizedBox(height: QbSpace.sm),
            const SectionHeader(title: 'Dishes'),
            for (final (i, d) in results.dishes.indexed)
              StaggeredEntrance(
                index: i,
                child: DishRow(dish: d, heroPrefix: 'search'),
              ),
          ],
          if (state.loadingMore)
            const Padding(
              padding: EdgeInsets.all(QbSpace.lg),
              child: Center(
                child: CircularProgressIndicator(color: QbColors.tangerineDeep),
              ),
            ),
          if (state.error != null && results.hasMore)
            TextButton(
              onPressed: () => unawaited(
                ref.read(searchControllerProvider.notifier).loadMore(),
              ),
              child: const Text('Couldn’t load more. Try again'),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: QbSpace.page,
        title: TextField(
          controller: _field,
          autofocus: false,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: (v) {
            _debounce?.cancel();
            _run(v);
          },
          decoration: InputDecoration(
            hintText: 'Search restaurants and dishes',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _field.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _field.clear();
                      _onChanged('');
                    },
                  ),
          ),
        ),
        bottom: state.loading && results != null
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: QbColors.tangerine,
                ),
              )
            : null,
      ),
      body: body,
    );
  }
}
