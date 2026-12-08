import '../../../core/networking/api_client.dart';
import '../../catalog/data/catalog_models.dart';

enum FavouriteType {
  restaurant('restaurant'),
  dish('menu_item');

  const FavouriteType(this.wire);
  final String wire;
}

class FavouriteKey {
  const FavouriteKey(this.type, this.id);

  final FavouriteType type;
  final String id;

  @override
  bool operator ==(Object other) => other is FavouriteKey && other.type == type && other.id == id;

  @override
  int get hashCode => Object.hash(type, id);
}

class Favourites {
  const Favourites({required this.restaurants, required this.dishes});

  final List<RestaurantCard> restaurants;
  final List<MenuItemSummary> dishes;

  bool get isEmpty => restaurants.isEmpty && dishes.isEmpty;
}

class FavouritesRepository {
  const FavouritesRepository(this._api);

  final ApiClient _api;

  Future<Favourites> list() async {
    final data = (await _api.get('/favourites')).json;
    return Favourites(
      restaurants: (data['restaurants'] as List<dynamic>).cast<Json>().map(RestaurantCard.fromJson).toList(),
      dishes: (data['dishes'] as List<dynamic>).cast<Json>().map(MenuItemSummary.fromJson).toList(),
    );
  }

  Future<Set<FavouriteKey>> ids() async {
    final rows = (await _api.get('/favourites/ids')).list;
    return {
      for (final r in rows)
        FavouriteKey(
          r['targetType'] == 'restaurant' ? FavouriteType.restaurant : FavouriteType.dish,
          r['targetId'] as String,
        ),
    };
  }

  Future<void> add(FavouriteKey key) => _api.post(
    '/favourites',
    body: {'targetType': key.type.wire, 'targetId': key.id},
  );

  Future<void> remove(FavouriteKey key) => _api.delete('/favourites/${key.type.wire}/${key.id}');
}
