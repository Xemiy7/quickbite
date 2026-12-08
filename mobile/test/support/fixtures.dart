import 'package:quickbite/features/auth/data/auth_repository.dart';
import 'package:quickbite/features/catalog/data/catalog_models.dart';

/// Fictional test data, mirroring the server's test fixtures.
const demoUser = AppUser(
  id: 'u1',
  name: 'Tobi Adeyemi',
  email: 'demo@quickbite.test',
);

const _nigerian = Cuisine(slug: 'nigerian', name: 'Nigerian');
const _grill = Cuisine(slug: 'grill', name: 'Grill');

RestaurantCard mamaTolu({bool orderable = true}) => RestaurantCard(
  id: 'r1',
  slug: 'mama-tolus-kitchen',
  name: "Mama Tolu's Kitchen",
  description: 'Home-style Nigerian cooking.',
  imageUrl: '/static/food/jollof-rice.jpg',
  area: 'Yaba',
  cuisines: const [_nigerian],
  serviceStatus: orderable ? ServiceStatus.open : ServiceStatus.closed,
  isOrderable: orderable,
  deliveryFee: 80000,
  minOrder: 300000,
  etaMin: 25,
  etaMax: 40,
  featured: true,
);

RestaurantCard emberSalt() => const RestaurantCard(
  id: 'r2',
  slug: 'ember-and-salt',
  name: 'Ember & Salt',
  description: 'Burgers and grill.',
  imageUrl: '/static/food/smash-burger.jpg',
  area: 'Lekki',
  cuisines: [_grill],
  serviceStatus: ServiceStatus.open,
  isOrderable: true,
  deliveryFee: 100000,
  minOrder: 0,
  etaMin: 30,
  etaMax: 45,
  featured: false,
);

const jollof = MenuItemSummary(
  id: 'm1',
  restaurantId: 'r1',
  name: 'Jollof Rice',
  description: 'Smoky party jollof.',
  imageUrl: '/static/food/jollof-rice.jpg',
  price: 450000,
  available: true,
  popular: true,
  hasOptions: true,
  restaurantName: "Mama Tolu's Kitchen",
);

const proteinGroup = OptionGroup(
  id: 'g1',
  name: 'Protein',
  single: true,
  required: true,
  minChoices: 1,
  maxChoices: 1,
  choices: [
    OptionChoice(
      id: 'c-chicken',
      name: 'Chicken',
      priceDelta: 150000,
      available: true,
      isDefault: false,
    ),
    OptionChoice(
      id: 'c-turkey',
      name: 'Turkey',
      priceDelta: 150000,
      available: true,
      isDefault: false,
    ),
  ],
);

const extrasGroup = OptionGroup(
  id: 'g2',
  name: 'Extras',
  single: false,
  required: false,
  minChoices: 0,
  maxChoices: 2,
  choices: [
    OptionChoice(
      id: 'c-dodo',
      name: 'Dodo',
      priceDelta: 80000,
      available: true,
      isDefault: false,
    ),
    OptionChoice(
      id: 'c-egg',
      name: 'Egg',
      priceDelta: 30000,
      available: false,
      isDefault: false,
    ),
    OptionChoice(
      id: 'c-slaw',
      name: 'Coleslaw',
      priceDelta: 30000,
      available: true,
      isDefault: false,
    ),
    OptionChoice(
      id: 'c-plantain',
      name: 'Extra plantain',
      priceDelta: 50000,
      available: true,
      isDefault: false,
    ),
  ],
);

/// Protein is required and has no default, so the customer must choose before adding.
MenuItemDetail jollofDetail({bool orderable = true}) => MenuItemDetail(
  item: jollof,
  orderable: orderable,
  optionGroups: const [proteinGroup, extrasGroup],
  restaurant: mamaTolu(orderable: orderable),
);

HomeFeed homeFeed() => HomeFeed(
  cuisines: const [_nigerian, _grill],
  featured: [mamaTolu()],
  popular: const [jollof],
  recentlyOrdered: const [],
  offer: const Offer(
    code: 'WELCOME10',
    description: 'Welcome offer on orders over ₦5,000.',
    percentOff: 10,
    maxDiscount: 200000,
  ),
);
