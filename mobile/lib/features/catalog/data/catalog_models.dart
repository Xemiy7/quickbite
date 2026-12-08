import '../../../core/format/money.dart';
import '../../../core/networking/api_client.dart';

List<T> _list<T>(Object? raw, T Function(Json) parse) =>
    (raw as List<dynamic>? ?? const []).cast<Json>().map(parse).toList(growable: false);

class Cuisine {
  const Cuisine({required this.slug, required this.name});

  factory Cuisine.fromJson(Json j) => Cuisine(slug: j['slug'] as String, name: j['name'] as String);

  final String slug;
  final String name;
}

enum ServiceStatus {
  open,
  busy,
  closed;

  static ServiceStatus parse(Object? v) => ServiceStatus.values.firstWhere((s) => s.name == v, orElse: () => closed);
}

class RestaurantCard {
  const RestaurantCard({
    required this.id,
    required this.slug,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.area,
    required this.cuisines,
    required this.serviceStatus,
    required this.isOrderable,
    required this.deliveryFee,
    required this.minOrder,
    required this.etaMin,
    required this.etaMax,
    required this.featured,
  });

  factory RestaurantCard.fromJson(Json j) {
    final eta = j['etaMinutes'] as Json;
    return RestaurantCard(
      id: j['id'] as String,
      slug: j['slug'] as String,
      name: j['name'] as String,
      description: j['description'] as String,
      imageUrl: j['imageUrl'] as String,
      area: j['area'] as String,
      cuisines: _list(j['cuisines'], Cuisine.fromJson),
      serviceStatus: ServiceStatus.parse(j['serviceStatus']),
      isOrderable: j['isOrderable'] as bool,
      deliveryFee: parseMoney(j['deliveryFee']),
      minOrder: parseMoney(j['minOrder']),
      etaMin: eta['min'] as int,
      etaMax: eta['max'] as int,
      featured: j['featured'] as bool? ?? false,
    );
  }

  final String id;
  final String slug;
  final String name;
  final String description;
  final String imageUrl;
  final String area;
  final List<Cuisine> cuisines;
  final ServiceStatus serviceStatus;
  final bool isOrderable;
  final Kobo deliveryFee;
  final Kobo minOrder;

  /// Configured estimate window (minutes); always presented as an estimate.
  final int etaMin;
  final int etaMax;
  final bool featured;

  String get cuisineLabel => cuisines.map((c) => c.name).join(' · ');
}

class MenuItemSummary {
  const MenuItemSummary({
    required this.id,
    required this.restaurantId,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.price,
    required this.available,
    required this.popular,
    required this.hasOptions,
    this.restaurantName,
  });

  factory MenuItemSummary.fromJson(Json j) => MenuItemSummary(
    id: j['id'] as String,
    restaurantId: j['restaurantId'] as String,
    name: j['name'] as String,
    description: j['description'] as String,
    imageUrl: j['imageUrl'] as String,
    price: parseMoney(j['price']),
    available: j['available'] as bool,
    popular: j['popular'] as bool? ?? false,
    hasOptions: j['hasOptions'] as bool? ?? false,
    restaurantName: j['restaurantName'] as String?,
  );

  final String id;
  final String restaurantId;
  final String name;
  final String description;
  final String imageUrl;
  final Kobo price;
  final bool available;
  final bool popular;
  final bool hasOptions;
  final String? restaurantName;
}

class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.name,
    required this.items,
  });

  factory MenuCategory.fromJson(Json j) => MenuCategory(
    id: j['id'] as String,
    name: j['name'] as String,
    items: _list(j['items'], MenuItemSummary.fromJson),
  );

  final String id;
  final String name;
  final List<MenuItemSummary> items;
}

class RestaurantDetail {
  const RestaurantDetail({required this.restaurant, required this.categories});

  factory RestaurantDetail.fromJson(Json j) => RestaurantDetail(
    restaurant: RestaurantCard.fromJson(j),
    categories: _list(j['categories'], MenuCategory.fromJson),
  );

  final RestaurantCard restaurant;
  final List<MenuCategory> categories;
}

class OptionChoice {
  const OptionChoice({
    required this.id,
    required this.name,
    required this.priceDelta,
    required this.available,
    required this.isDefault,
  });

  factory OptionChoice.fromJson(Json j) => OptionChoice(
    id: j['id'] as String,
    name: j['name'] as String,
    priceDelta: parseMoney(j['priceDelta']),
    available: j['available'] as bool,
    isDefault: j['isDefault'] as bool? ?? false,
  );

  final String id;
  final String name;
  final Kobo priceDelta;
  final bool available;
  final bool isDefault;
}

class OptionGroup {
  const OptionGroup({
    required this.id,
    required this.name,
    required this.single,
    required this.required,
    required this.minChoices,
    required this.maxChoices,
    required this.choices,
  });

  factory OptionGroup.fromJson(Json j) => OptionGroup(
    id: j['id'] as String,
    name: j['name'] as String,
    single: j['selectionType'] == 'single',
    required: j['required'] as bool,
    minChoices: j['minChoices'] as int,
    maxChoices: j['maxChoices'] as int,
    choices: _list(j['choices'], OptionChoice.fromJson),
  );

  final String id;
  final String name;
  final bool single;
  final bool required;
  final int minChoices;
  final int maxChoices;
  final List<OptionChoice> choices;

  String get hint {
    if (single) return required ? 'Required · choose 1' : 'Optional · choose up to 1';
    if (minChoices == maxChoices) return 'Required · choose $minChoices';
    if (minChoices > 0) return 'Choose $minChoices–$maxChoices';
    return 'Optional · up to $maxChoices';
  }
}

class MenuItemDetail {
  const MenuItemDetail({
    required this.item,
    required this.orderable,
    required this.optionGroups,
    required this.restaurant,
  });

  factory MenuItemDetail.fromJson(Json j) => MenuItemDetail(
    item: MenuItemSummary.fromJson(j),
    orderable: j['orderable'] as bool,
    optionGroups: _list(j['optionGroups'], OptionGroup.fromJson),
    restaurant: RestaurantCard.fromJson(j['restaurant'] as Json),
  );

  final MenuItemSummary item;
  final bool orderable;
  final List<OptionGroup> optionGroups;
  final RestaurantCard restaurant;
}

class Offer {
  const Offer({
    required this.code,
    required this.description,
    required this.percentOff,
    required this.maxDiscount,
  });

  factory Offer.fromJson(Json j) => Offer(
    code: j['code'] as String,
    description: j['description'] as String,
    percentOff: (j['percentOff'] as num).toDouble(),
    maxDiscount: parseMoney(j['maxDiscount']),
  );

  final String code;
  final String description;
  final double percentOff;
  final Kobo maxDiscount;
}

class HomeFeed {
  const HomeFeed({
    required this.cuisines,
    required this.featured,
    required this.popular,
    required this.recentlyOrdered,
    required this.offer,
  });

  factory HomeFeed.fromJson(Json j) => HomeFeed(
    cuisines: _list(j['cuisines'], Cuisine.fromJson),
    featured: _list(j['featuredRestaurants'], RestaurantCard.fromJson),
    popular: _list(j['popularDishes'], MenuItemSummary.fromJson),
    recentlyOrdered: _list(j['recentlyOrdered'], MenuItemSummary.fromJson),
    offer: j['offer'] == null ? null : Offer.fromJson(j['offer'] as Json),
  );

  final List<Cuisine> cuisines;
  final List<RestaurantCard> featured;
  final List<MenuItemSummary> popular;
  final List<MenuItemSummary> recentlyOrdered;
  final Offer? offer;
}

class Paged<T> {
  const Paged({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
  });

  final List<T> items;
  final int page;
  final int totalPages;
  final int total;

  bool get hasMore => page < totalPages;

  static Paged<T> from<T>(ApiResponse r, T Function(Json) parse) => Paged(
    items: r.list.map(parse).toList(growable: false),
    page: r.meta!['page'] as int,
    totalPages: r.meta!['totalPages'] as int,
    total: r.meta!['total'] as int,
  );
}

class SearchResults {
  const SearchResults({
    required this.query,
    required this.restaurants,
    required this.dishes,
    required this.page,
    required this.totalPages,
    required this.totalDishes,
  });

  final String query;
  final List<RestaurantCard> restaurants;
  final List<MenuItemSummary> dishes;
  final int page;
  final int totalPages;
  final int totalDishes;

  bool get isEmpty => restaurants.isEmpty && dishes.isEmpty;
  bool get hasMore => page < totalPages;
}
