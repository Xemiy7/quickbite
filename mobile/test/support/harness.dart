import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/core/motion/motion.dart';
import 'package:quickbite/core/networking/api_exception.dart';
import 'package:quickbite/core/providers.dart';
import 'package:quickbite/core/storage/token_store.dart';
import 'package:quickbite/core/theme/app_theme.dart';
import 'package:quickbite/core/widgets/app_image.dart';
import 'package:quickbite/features/auth/application/auth_controller.dart';
import 'package:quickbite/features/auth/data/auth_repository.dart';
import 'package:quickbite/features/cart/application/cart_controller.dart';
import 'package:quickbite/features/cart/data/cart_models.dart';
import 'package:quickbite/features/cart/data/cart_repository.dart';
import 'package:quickbite/features/catalog/application/catalog_providers.dart';
import 'package:quickbite/features/catalog/data/catalog_models.dart';
import 'package:quickbite/features/catalog/data/catalog_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures.dart';

/// Signed-out by default. Pass [user] to start signed in.
class FakeAuthRepository extends Fake implements AuthRepository {
  FakeAuthRepository({this.user, this.signInError});

  AppUser? user;
  ApiException? signInError;
  int signInCalls = 0;

  @override
  Future<bool> hasSession() async => user != null;

  @override
  Future<AppUser> me() async =>
      user ??
      (throw const ApiException(
        code: 'UNAUTHENTICATED',
        message: 'Sign in.',
        status: 401,
      ));

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    if (signInError != null) throw signInError!;
    return user = demoUser;
  }

  @override
  Future<void> signOut() async => user = null;
}

class FakeCatalogRepository extends Fake implements CatalogRepository {
  FakeCatalogRepository({this.homeResult, this.homeError});

  HomeFeed? homeResult;
  ApiException? homeError;
  Completer<HomeFeed>? homeGate;
  int homeCalls = 0;
  final Map<String, MenuItemDetail> items = {};

  @override
  Future<HomeFeed> home() async {
    homeCalls++;
    if (homeGate != null) return homeGate!.future;
    if (homeError != null) throw homeError!;
    return homeResult ?? homeFeed();
  }

  @override
  Future<Paged<RestaurantCard>> restaurants({
    String? cuisine,
    int page = 1,
    int pageSize = 20,
  }) async {
    final all = [mamaTolu(), emberSalt()];
    final filtered = cuisine == null ? all : all.where((r) => r.cuisines.any((c) => c.slug == cuisine)).toList();
    return Paged(
      items: filtered,
      page: 1,
      totalPages: 1,
      total: filtered.length,
    );
  }

  @override
  Future<MenuItemDetail> menuItem(String id) async =>
      items[id] ??
      (throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Dish not found.',
        status: 404,
      ));
}

/// Prices the cart the way the server would for these fixtures (no fees), or fails on demand.
class FakeCartRepository extends Fake implements CartRepository {
  ApiException? error;
  int calls = 0;

  ServerCart _price(LocalCart cart) {
    final subtotal = cart.estimatedSubtotal;
    return ServerCart(
      restaurantId: cart.restaurantId,
      restaurantName: cart.restaurantName,
      items: [
        for (final l in cart.lines)
          ServerCartLine(
            menuItemId: l.menuItemId,
            name: l.name,
            imageUrl: l.imageUrl,
            quantity: l.quantity,
            choiceIds: l.choiceIds,
            note: l.note,
            optionsLabel: l.optionsLabel,
            unitPrice: l.unitPrice,
            lineTotal: l.unitPrice * l.quantity,
            issues: const [],
          ),
      ],
      quote: Quote(
        currency: 'NGN',
        subtotal: subtotal,
        deliveryFee: 0,
        serviceFee: 0,
        discount: 0,
        tax: 0,
        total: subtotal,
      ),
      promo: null,
      issues: const [],
      checkoutReady: !cart.isEmpty,
    );
  }

  @override
  Future<ServerCart> quote(LocalCart cart, {String? promoCode}) async {
    calls++;
    if (error != null) throw error!;
    return _price(cart);
  }

  @override
  Future<ServerCart> save(LocalCart cart, {String? promoCode}) => quote(cart, promoCode: promoCode);

  @override
  Future<ServerCart> load({String? promoCode}) async => _price(LocalCart.empty);
}

class TestApp {
  TestApp({
    FakeAuthRepository? auth,
    FakeCatalogRepository? catalog,
    FakeCartRepository? cart,
  }) : auth = auth ?? FakeAuthRepository(),
       catalog = catalog ?? FakeCatalogRepository(),
       cart = cart ?? FakeCartRepository();

  final FakeAuthRepository auth;
  final FakeCatalogRepository catalog;
  final FakeCartRepository cart;
  late ProviderContainer container;

  /// Pumps [child] inside the real theme with every network dependency faked.
  /// Motion is reduced by default so tests are deterministic; pass `reduceMotion: false` to test it.
  Future<void> pump(
    WidgetTester tester,
    Widget? child, {
    GoRouter? router,
    List<Override> overrides = const [],
    bool reduceMotion = true,
    Size size = const Size(420, 900),
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    AppNetworkImage.debugUseFallback = true;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        authRepositoryProvider.overrideWithValue(auth),
        catalogRepositoryProvider.overrideWithValue(catalog),
        cartRepositoryProvider.overrideWithValue(cart),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: router == null
            ? MaterialApp(
                theme: buildQuickBiteTheme(),
                home: MotionScope(userPrefersReduced: reduceMotion, child: child!),
              )
            : MaterialApp.router(
                theme: buildQuickBiteTheme(),
                routerConfig: router,
                builder: (context, page) => MotionScope(userPrefersReduced: reduceMotion, child: page!),
              ),
      ),
    );
    await tester.pump();
  }
}
