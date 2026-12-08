import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/features/orders/application/order_providers.dart';
import 'package:quickbite/features/orders/data/order_models.dart';
import 'package:quickbite/features/orders/data/order_repository.dart';
import 'package:quickbite/features/orders/presentation/order_tracking_screen.dart';

import '../support/harness.dart';

class _FakeOrders extends Fake implements OrderRepository {
  _FakeOrders(this.order);

  OrderDetail order;
  int gets = 0;

  @override
  Future<OrderDetail> get(String id) async {
    gets++;
    return order;
  }
}

OrderDetail _order(String status, List<String> reached) => OrderDetail.fromJson({
  'id': 'o1',
  'reference': 'QB-TEST01',
  'status': status,
  'restaurant': {'name': "Mama Tolu's Kitchen", 'imageUrl': ''},
  'itemCount': 1,
  'itemSummary': '1× Jollof Rice',
  'currency': 'NGN',
  'total': '6000.00',
  'isActive': true,
  'createdAt': '2026-12-08T12:00:00.000Z',
  'items': [
    {
      'name': 'Jollof Rice',
      'imageUrl': '',
      'quantity': 1,
      'unitPrice': '4500.00',
      'lineTotal': '4500.00',
      'options': <Object>[],
      'note': null,
    },
  ],
  'totals': {
    'currency': 'NGN',
    'subtotal': '4500.00',
    'deliveryFee': '1000.00',
    'serviceFee': '225.00',
    'discount': '0.00',
    'tax': '337.50',
    'total': '6062.50',
  },
  'address': {'addressLine': '12 Palmgrove Close', 'city': 'Lagos'},
  'deliveryInstructions': null,
  'history': [
    for (final (i, s) in reached.indexed)
      {
        'to': s,
        'actor': i == 0 ? 'payment_provider' : 'restaurant',
        'note': i == 0 ? null : 'Demo restaurant simulator',
        'at': '2026-12-08T12:0$i:00.000Z',
      },
  ],
  'payment': {'reference': 'pay_1', 'status': 'succeeded', 'provider': 'demo', 'failureReason': null},
  'canCancel': false,
  'canPay': false,
});

double _fillFraction(WidgetTester tester) =>
    tester.widget<FractionallySizedBox>(find.byType(FractionallySizedBox)).widthFactor!;

void main() {
  testWidgets('shows recorded stages, fills the progress bar and labels simulated steps', (tester) async {
    final orders = _FakeOrders(_order('preparing', ['confirmed', 'accepted', 'preparing']));
    final app = TestApp();
    await app.pump(
      tester,
      const OrderTrackingScreen(orderId: 'o1'),
      overrides: [orderRepositoryProvider.overrideWithValue(orders)],
    );
    await tester.pumpAndSettle();

    expect(find.text('Being prepared'), findsWidgets);
    // 3 of 6 stages reached: the fill is half the bar, and it has real height.
    expect(_fillFraction(tester), closeTo(0.5, 0.001));
    final bar = tester.getSize(find.byType(FractionallySizedBox));
    expect(bar.height, greaterThan(0));
    expect(find.text('Demo: kitchen and delivery steps are simulated'), findsOneWidget);
    // No invented times for stages that have not happened.
    expect(find.text('Out for delivery'), findsOneWidget);
    expect(find.byType(Text).evaluate().where((e) => (e.widget as Text).data == '12:03'), isEmpty);

    // A new status arrives (polling or socket): the bar moves forward.
    orders.order = _order('out_for_delivery', [
      'confirmed',
      'accepted',
      'preparing',
      'ready_for_pickup',
      'out_for_delivery',
    ]);
    app.container.invalidate(orderDetailProvider('o1'));
    await tester.pumpAndSettle();
    expect(_fillFraction(tester), closeTo(5 / 6, 0.001));
  });
}
