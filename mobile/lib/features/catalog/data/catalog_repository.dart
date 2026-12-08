import '../../../core/networking/api_client.dart';
import 'catalog_models.dart';

/// Read-only access to restaurants, menus and search.
class CatalogRepository {
  const CatalogRepository(this._api);

  final ApiClient _api;

  Future<HomeFeed> home() async => HomeFeed.fromJson((await _api.get('/home')).json);

  Future<Paged<RestaurantCard>> restaurants({
    String? cuisine,
    int page = 1,
    int pageSize = 20,
  }) async {
    final r = await _api.get(
      '/restaurants',
      query: {'cuisine': cuisine, 'page': page, 'pageSize': pageSize},
      auth: false,
    );
    return Paged.from(r, RestaurantCard.fromJson);
  }

  Future<RestaurantDetail> restaurant(String id) async => RestaurantDetail.fromJson(
    (await _api.get('/restaurants/$id', auth: false)).json,
  );

  Future<MenuItemDetail> menuItem(String id) async => MenuItemDetail.fromJson(
    (await _api.get('/menu-items/$id', auth: false)).json,
  );

  Future<SearchResults> search(String query, {int page = 1}) async {
    final r = await _api.get(
      '/search',
      query: {'q': query, 'page': page, 'pageSize': 20},
      auth: false,
    );
    final data = r.json;
    return SearchResults(
      query: data['query'] as String,
      restaurants: (data['restaurants'] as List<dynamic>).cast<Json>().map(RestaurantCard.fromJson).toList(),
      dishes: (data['dishes'] as List<dynamic>).cast<Json>().map(MenuItemSummary.fromJson).toList(),
      page: r.meta!['page'] as int,
      totalPages: r.meta!['totalPages'] as int,
      totalDishes: r.meta!['total'] as int,
    );
  }
}
