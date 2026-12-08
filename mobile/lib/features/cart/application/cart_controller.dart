import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/format/money.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../auth/application/auth_controller.dart';
import '../data/cart_models.dart';
import '../data/cart_repository.dart';

final cartRepositoryProvider = Provider<CartRepository>(
  (ref) => CartRepository(ref.watch(apiClientProvider)),
);

class CartState {
  const CartState({
    this.local = LocalCart.empty,
    this.server,
    this.promoCode,
    this.syncing = false,
    this.syncError,
  });

  final LocalCart local;

  /// Latest server pricing for [local]; null until the first quote arrives (or when empty).
  final ServerCart? server;
  final String? promoCode;
  final bool syncing;
  final ApiException? syncError;

  int get itemCount => local.itemCount;
  bool get isEmpty => local.isEmpty;

  /// True when [server] describes exactly the current lines (no pending changes).
  bool get quoteIsCurrent {
    final s = server;
    if (s == null || syncing || s.items.length != local.lines.length) return false;
    for (var i = 0; i < s.items.length; i++) {
      final a = s.items[i];
      final b = local.lines[i];
      if (a.mergeKey != b.mergeKey || a.quantity != b.quantity) return false;
    }
    return true;
  }

  ServerCartLine? serverLineFor(CartLine line) {
    for (final item in server?.items ?? const <ServerCartLine>[]) {
      if (item.mergeKey == line.mergeKey) return item;
    }
    return null;
  }

  bool get canCheckout => !isEmpty && quoteIsCurrent && (server?.checkoutReady ?? false);

  CartState copyWith({
    LocalCart? local,
    ServerCart? server,
    bool clearServer = false,
    String? promoCode,
    bool clearPromo = false,
    bool? syncing,
    ApiException? syncError,
    bool clearError = false,
  }) => CartState(
    local: local ?? this.local,
    server: clearServer ? null : (server ?? this.server),
    promoCode: clearPromo ? null : (promoCode ?? this.promoCode),
    syncing: syncing ?? this.syncing,
    syncError: clearError ? null : (syncError ?? this.syncError),
  );
}

sealed class AddToCartResult {
  const AddToCartResult();
}

class Added extends AddToCartResult {
  const Added(this.quantity);
  final int quantity;
}

/// The cart holds another restaurant's items; the customer must explicitly start a new cart.
class NeedsNewCart extends AddToCartResult {
  const NeedsNewCart(this.currentRestaurantName);
  final String currentRestaurantName;
}

/// Adding would exceed a quantity limit.
class LimitReached extends AddToCartResult {
  const LimitReached(this.message);
  final String message;
}

class NewCartLine {
  const NewCartLine({
    required this.restaurantId,
    required this.restaurantName,
    required this.menuItemId,
    required this.name,
    required this.imageUrl,
    required this.quantity,
    required this.choiceIds,
    required this.optionsLabel,
    required this.unitPrice,
    this.note,
  });

  final String restaurantId;
  final String restaurantName;
  final String menuItemId;
  final String name;
  final String imageUrl;
  final int quantity;
  final List<String> choiceIds;
  final String optionsLabel;
  final Kobo unitPrice;
  final String? note;
}

final cartControllerProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);

/// Owns the cart. Changes apply locally at once (instant feedback), persist on the device, then
/// sync to the server, whose prices, fees and availability checks are authoritative.
class CartController extends Notifier<CartState> {
  static const syncDelay = Duration(milliseconds: 350);
  static const _uuid = Uuid();

  Timer? _debounce;
  int _generation = 0;

  @override
  CartState build() {
    ref.onDispose(() => _debounce?.cancel());
    ref.listen(authControllerProvider, (previous, next) {
      if (previous is! SignedIn && next is SignedIn) unawaited(_onSignedIn());
      if (previous is SignedIn && next is SignedOut) _replace(LocalCart.empty, clearPromo: true);
    });
    final saved = ref.read(preferencesProvider).readCart();
    final local = saved == null ? LocalCart.empty : LocalCart.fromJson(saved);
    if (!local.isEmpty) _schedule(immediate: true);
    return CartState(local: local);
  }

  bool get _signedIn => ref.read(authControllerProvider) is SignedIn;

  AddToCartResult add(NewCartLine input) {
    final local = state.local;
    if (!local.isEmpty && local.restaurantId != input.restaurantId) {
      return NeedsNewCart(local.restaurantName ?? 'another restaurant');
    }
    if (local.itemCount + input.quantity > CartLimits.maxCartItems) {
      return const LimitReached(
        'Your cart is full (${CartLimits.maxCartItems} items). Remove something first.',
      );
    }
    final line = CartLine(
      lineId: _uuid.v4(),
      menuItemId: input.menuItemId,
      name: input.name,
      imageUrl: input.imageUrl,
      quantity: input.quantity,
      choiceIds: [...input.choiceIds]..sort(),
      optionsLabel: input.optionsLabel,
      unitPrice: input.unitPrice,
      note: input.note,
    );
    final lines = [...local.lines];
    final existing = lines.indexWhere((l) => l.mergeKey == line.mergeKey);
    if (existing >= 0) {
      final merged = lines[existing].quantity + input.quantity;
      if (merged > CartLimits.maxLineQuantity) {
        return const LimitReached(
          'You can add up to ${CartLimits.maxLineQuantity} of one item.',
        );
      }
      lines[existing] = lines[existing].copyWith(
        quantity: merged,
        unitPrice: input.unitPrice,
      );
    } else {
      if (lines.length >= CartLimits.maxCartLines) {
        return const LimitReached('Your cart has too many different items.');
      }
      lines.add(line);
    }
    _replace(
      LocalCart(
        restaurantId: input.restaurantId,
        restaurantName: input.restaurantName,
        lines: lines,
      ),
    );
    return Added(input.quantity);
  }

  /// Explicitly empties the cart, then adds [input] (switching restaurants).
  AddToCartResult startNewCartWith(NewCartLine input) {
    _replace(LocalCart.empty, clearPromo: true);
    return add(input);
  }

  void setQuantity(String lineId, int quantity) {
    if (quantity <= 0) return remove(lineId);
    final lines = [
      for (final l in state.local.lines)
        if (l.lineId == lineId) l.copyWith(quantity: quantity.clamp(1, CartLimits.maxLineQuantity)) else l,
    ];
    _replace(
      LocalCart(
        restaurantId: state.local.restaurantId,
        restaurantName: state.local.restaurantName,
        lines: lines,
      ),
    );
  }

  void remove(String lineId) {
    final lines = state.local.lines.where((l) => l.lineId != lineId).toList();
    _replace(
      lines.isEmpty
          ? LocalCart.empty
          : LocalCart(
              restaurantId: state.local.restaurantId,
              restaurantName: state.local.restaurantName,
              lines: lines,
            ),
    );
  }

  void clear() => _replace(LocalCart.empty, clearPromo: true);

  void applyPromo(String code) {
    final normalised = code.trim().toUpperCase();
    state = normalised.isEmpty ? state.copyWith(clearPromo: true) : state.copyWith(promoCode: normalised);
    _schedule(immediate: true);
  }

  void removePromo() {
    state = state.copyWith(clearPromo: true);
    _schedule(immediate: true);
  }

  /// Re-fetches server pricing now (pull to refresh, retry, entering checkout).
  Future<void> refresh() => _sync();

  /// Used after an order is placed: the server already emptied its copy.
  void clearAfterOrder() {
    _debounce?.cancel();
    _generation++;
    state = const CartState();
    unawaited(ref.read(preferencesProvider).writeCart(null));
  }

  /// Replaces the cart with one restored by "Order again".
  void adoptServerCart(ServerCart server) {
    final restaurantId = server.restaurantId;
    final lines = [
      for (final item in server.items)
        CartLine(
          lineId: _uuid.v4(),
          menuItemId: item.menuItemId,
          name: item.name,
          imageUrl: item.imageUrl,
          quantity: item.quantity,
          choiceIds: item.choiceIds,
          optionsLabel: item.optionsLabel,
          unitPrice: item.unitPrice,
          note: item.note,
        ),
    ];
    _generation++;
    final local = LocalCart(
      restaurantId: restaurantId,
      restaurantName: server.restaurantName,
      lines: lines,
    );
    state = CartState(local: local, server: server);
    unawaited(ref.read(preferencesProvider).writeCart(local.toJson()));
  }

  void _replace(LocalCart local, {bool clearPromo = false}) {
    state = state.copyWith(
      local: local,
      clearPromo: clearPromo,
      clearError: true,
      clearServer: local.isEmpty,
    );
    unawaited(
      ref.read(preferencesProvider).writeCart(local.isEmpty ? null : local.toJson()),
    );
    if (local.isEmpty && !_signedIn) return;
    _schedule();
  }

  void _schedule({bool immediate = false}) {
    _debounce?.cancel();
    _debounce = Timer(
      immediate ? Duration.zero : syncDelay,
      () => unawaited(_sync()),
    );
  }

  Future<void> _sync() async {
    _debounce?.cancel();
    final generation = ++_generation;
    final local = state.local;
    final promo = state.promoCode;
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final repo = ref.read(cartRepositoryProvider);
      final server = _signedIn ? await repo.save(local, promoCode: promo) : await repo.quote(local, promoCode: promo);
      if (generation != _generation) return; // a newer change is already on its way
      state = state.copyWith(server: server, syncing: false);
    } on ApiException catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(syncing: false, syncError: e);
    }
  }

  /// On sign-in the device cart wins if it has items; otherwise the saved server cart is restored.
  Future<void> _onSignedIn() async {
    if (!state.local.isEmpty) return _sync();
    try {
      final server = await ref.read(cartRepositoryProvider).load();
      if (server.items.isNotEmpty && state.local.isEmpty) adoptServerCart(server);
    } on ApiException {
      // Not fatal: the cart simply starts empty.
    }
  }
}
