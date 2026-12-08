import '../../../core/networking/api_client.dart';
import 'cart_models.dart';

class CartRepository {
  const CartRepository(this._api);

  final ApiClient _api;

  /// Signed-in: replaces the saved cart and returns it priced by the server.
  Future<ServerCart> save(LocalCart cart, {String? promoCode}) async => ServerCart.fromJson(
    (await _api.put('/cart', body: cart.toApi(promoCode: promoCode))).json,
  );

  /// Guest: prices the cart on the server without saving it.
  Future<ServerCart> quote(LocalCart cart, {String? promoCode}) async => ServerCart.fromJson(
    (await _api.post(
      '/cart/quote',
      body: cart.toApi(promoCode: promoCode),
      auth: false,
    )).json,
  );

  Future<ServerCart> load({String? promoCode}) async => ServerCart.fromJson(
    (await _api.get('/cart', query: {'promoCode': promoCode})).json,
  );
}
