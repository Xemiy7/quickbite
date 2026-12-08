import '../../../core/format/money.dart';
import '../../../core/networking/api_client.dart';
import '../../cart/data/cart_models.dart';
import '../../catalog/data/catalog_models.dart';
import 'order_models.dart';

class ReorderResult {
  const ReorderResult(this.cart, this.skipped);

  final ServerCart cart;
  final List<String> skipped;
}

class OrderRepository {
  const OrderRepository(this._api);

  final ApiClient _api;

  /// Creates a pending order from the saved cart. [idempotencyKey] stays the same across retries
  /// of one checkout, so a repeated submission returns the same order.
  Future<OrderDetail> placeOrder({
    required String idempotencyKey,
    required String addressId,
    required Kobo expectedTotal,
    String? promoCode,
    String? deliveryInstructions,
  }) async {
    final r = await _api.post(
      '/orders',
      body: {
        'idempotencyKey': idempotencyKey,
        'addressId': addressId,
        'expectedTotal': toWireMoney(expectedTotal),
        'promoCode': promoCode,
        'deliveryInstructions': deliveryInstructions,
      },
    );
    return OrderDetail.fromJson(r.json);
  }

  Future<Paged<OrderSummary>> list({
    String scope = 'all',
    int page = 1,
  }) async => Paged.from(
    await _api.get(
      '/orders',
      query: {'scope': scope, 'page': page, 'pageSize': 20},
    ),
    OrderSummary.fromJson,
  );

  Future<OrderDetail> get(String id) async => OrderDetail.fromJson((await _api.get('/orders/$id')).json);

  Future<OrderDetail> cancel(String id) async => OrderDetail.fromJson((await _api.post('/orders/$id/cancel')).json);

  Future<ReorderResult> reorder(String id) async {
    final data = (await _api.post('/orders/$id/reorder')).json;
    return ReorderResult(
      ServerCart.fromJson(data['cart'] as Json),
      (data['skipped'] as List<dynamic>).cast<String>(),
    );
  }

  Future<PaymentSession> initializePayment(String orderId) async => PaymentSession.fromJson(
    (await _api.post(
      '/payments/initialize',
      body: {'orderId': orderId},
    )).json,
  );

  /// DEMO ONLY: tells the simulated provider what the customer chose on the demo payment sheet.
  Future<void> completeDemoPayment(String reference, String outcome) =>
      _api.post('/payments/demo/$reference/complete', body: {'outcome': outcome});

  Future<PaymentVerification> verifyPayment(String reference) async => PaymentVerification.fromJson(
    (await _api.get('/payments/$reference/verify')).json,
  );
}
