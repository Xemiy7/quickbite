import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../auth/application/auth_controller.dart';
import '../data/catalog_models.dart';
import '../data/catalog_repository.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(ref.watch(apiClientProvider)),
);

/// The Discover feed. Re-fetched when the customer signs in or out (recently ordered changes).
final homeFeedProvider = FutureProvider<HomeFeed>((ref) {
  ref.watch(currentUserProvider.select((u) => u?.id));
  return ref.watch(catalogRepositoryProvider).home();
});

/// All restaurants, optionally narrowed to one cuisine (null = all).
final restaurantsProvider = FutureProvider.family<Paged<RestaurantCard>, String?>(
  (ref, cuisine) => ref.watch(catalogRepositoryProvider).restaurants(cuisine: cuisine, pageSize: 50),
);

final restaurantDetailProvider = FutureProvider.autoDispose.family<RestaurantDetail, String>(
  (ref, id) => ref.watch(catalogRepositoryProvider).restaurant(id),
);

final menuItemProvider = FutureProvider.autoDispose.family<MenuItemDetail, String>(
  (ref, id) => ref.watch(catalogRepositoryProvider).menuItem(id),
);

// ---------------------------------------------------------------------------
// Search
// ---------------------------------------------------------------------------

class SearchState {
  const SearchState({
    this.query = '',
    this.results,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final String query;
  final SearchResults? results;
  final bool loading;
  final bool loadingMore;
  final ApiException? error;
}

final recentSearchesProvider = NotifierProvider<RecentSearches, List<String>>(
  RecentSearches.new,
);

class RecentSearches extends Notifier<List<String>> {
  @override
  List<String> build() => ref.watch(preferencesProvider).recentSearches;

  Future<void> add(String q) async => state = await ref.read(preferencesProvider).addRecentSearch(q);

  Future<void> clear() async {
    await ref.read(preferencesProvider).clearRecentSearches();
    state = const [];
  }
}

final searchControllerProvider = NotifierProvider.autoDispose<SearchController, SearchState>(
  SearchController.new,
);

class SearchController extends Notifier<SearchState> {
  int _request = 0;

  @override
  SearchState build() => const SearchState();

  Future<void> search(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) {
      _request++;
      state = const SearchState();
      return;
    }
    final id = ++_request;
    state = SearchState(
      query: query,
      loading: true,
      results: state.query == query ? state.results : null,
    );
    try {
      final results = await ref.read(catalogRepositoryProvider).search(query);
      if (id != _request) return;
      state = SearchState(query: query, results: results);
      await ref.read(recentSearchesProvider.notifier).add(query);
    } on ApiException catch (e) {
      if (id != _request) return;
      state = SearchState(query: query, error: e);
    }
  }

  Future<void> loadMore() async {
    final current = state.results;
    if (current == null || !current.hasMore || state.loadingMore) return;
    final id = _request;
    state = SearchState(
      query: state.query,
      results: current,
      loadingMore: true,
    );
    try {
      final next = await ref.read(catalogRepositoryProvider).search(state.query, page: current.page + 1);
      if (id != _request) return;
      state = SearchState(
        query: state.query,
        results: SearchResults(
          query: current.query,
          restaurants: current.restaurants,
          dishes: [...current.dishes, ...next.dishes],
          page: next.page,
          totalPages: next.totalPages,
          totalDishes: next.totalDishes,
        ),
      );
    } on ApiException catch (e) {
      if (id != _request) return;
      state = SearchState(query: state.query, results: current, error: e);
    }
  }
}
