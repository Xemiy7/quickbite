import '../../../core/format/money.dart';
import '../../../core/networking/api_client.dart';
import '../../cart/data/cart_models.dart';

enum OrderStatus {
  pendingPayment('pending_payment', 'Awaiting payment'),
  paymentFailed('payment_failed', 'Payment not completed'),
  confirmed('confirmed', 'Order confirmed'),
  accepted('accepted', 'Accepted by restaurant'),
  preparing('preparing', 'Being prepared'),
  readyForPickup('ready_for_pickup', 'Ready for pickup'),
  outForDelivery('out_for_delivery', 'Out for delivery'),
  delivered('delivered', 'Delivered'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.wire, this.label);

  final String wire;
  final String label;

  static OrderStatus parse(Object? v) => OrderStatus.values.firstWhere(
    (s) => s.wire == v,
    orElse: () => OrderStatus.pendingPayment,
  );

  /// The customer-facing progress path, in order.
  static const progress = [
    confirmed,
    accepted,
    preparing,
    readyForPickup,
    outForDelivery,
    delivered,
  ];

  bool get isTerminal => this == delivered || this == cancelled;
  int get progressIndex => progress.indexOf(this);
}

class OrderSummary {
  const OrderSummary({
    required this.id,
    required this.reference,
    required this.status,
    required this.restaurantName,
    required this.restaurantImage,
    required this.itemCount,
    required this.itemSummary,
    required this.currency,
    required this.total,
    required this.isActive,
    required this.createdAt,
  });

  factory OrderSummary.fromJson(Json j) {
    final r = j['restaurant'] as Json;
    return OrderSummary(
      id: j['id'] as String,
      reference: j['reference'] as String,
      status: OrderStatus.parse(j['status']),
      restaurantName: r['name'] as String,
      restaurantImage: r['imageUrl'] as String,
      itemCount: j['itemCount'] as int,
      itemSummary: j['itemSummary'] as String,
      currency: j['currency'] as String,
      total: parseMoney(j['total']),
      isActive: j['isActive'] as bool,
      createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
    );
  }

  final String id;
  final String reference;
  final OrderStatus status;
  final String restaurantName;
  final String restaurantImage;
  final int itemCount;
  final String itemSummary;
  final String currency;
  final Kobo total;
  final bool isActive;
  final DateTime createdAt;
}

class OrderLine {
  const OrderLine({
    required this.name,
    required this.imageUrl,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    required this.optionsLabel,
    this.note,
  });

  factory OrderLine.fromJson(Json j) => OrderLine(
    name: j['name'] as String,
    imageUrl: j['imageUrl'] as String,
    quantity: j['quantity'] as int,
    unitPrice: parseMoney(j['unitPrice']),
    lineTotal: parseMoney(j['lineTotal']),
    optionsLabel: (j['options'] as List<dynamic>).cast<Json>().map((o) => o['choice'] as String).join(', '),
    note: j['note'] as String?,
  );

  final String name;
  final String imageUrl;
  final int quantity;
  final Kobo unitPrice;
  final Kobo lineTotal;
  final String optionsLabel;
  final String? note;
}

class StatusEvent {
  const StatusEvent({
    required this.to,
    required this.actor,
    required this.at,
    this.note,
  });

  factory StatusEvent.fromJson(Json j) => StatusEvent(
    to: OrderStatus.parse(j['to']),
    actor: j['actor'] as String,
    note: j['note'] as String?,
    at: DateTime.parse(j['at'] as String).toLocal(),
  );

  final OrderStatus to;
  final String actor;
  final String? note;
  final DateTime at;
}

class PaymentInfo {
  const PaymentInfo({
    required this.reference,
    required this.status,
    required this.provider,
    this.failureReason,
  });

  factory PaymentInfo.fromJson(Json j) => PaymentInfo(
    reference: j['reference'] as String,
    status: j['status'] as String,
    provider: j['provider'] as String,
    failureReason: j['failureReason'] as String?,
  );

  final String reference;
  final String status;
  final String provider;
  final String? failureReason;
}

class OrderDetail {
  const OrderDetail({
    required this.summary,
    required this.lines,
    required this.totals,
    required this.address,
    required this.deliveryInstructions,
    required this.history,
    required this.payment,
    required this.canCancel,
    required this.canPay,
  });

  factory OrderDetail.fromJson(Json j) {
    final address = j['address'] as Json;
    return OrderDetail(
      summary: OrderSummary.fromJson(j),
      lines: (j['items'] as List<dynamic>).cast<Json>().map(OrderLine.fromJson).toList(),
      totals: Quote.fromJson(j['totals'] as Json),
      address: '${address['addressLine']}, ${address['city']}',
      deliveryInstructions: j['deliveryInstructions'] as String?,
      history: (j['history'] as List<dynamic>).cast<Json>().map(StatusEvent.fromJson).toList(),
      payment: j['payment'] == null ? null : PaymentInfo.fromJson(j['payment'] as Json),
      canCancel: j['canCancel'] as bool,
      canPay: j['canPay'] as bool,
    );
  }

  final OrderSummary summary;
  final List<OrderLine> lines;
  final Quote totals;
  final String address;
  final String? deliveryInstructions;
  final List<StatusEvent> history;
  final PaymentInfo? payment;
  final bool canCancel;
  final bool canPay;

  String get id => summary.id;
  OrderStatus get status => summary.status;

  /// When each progress stage was reached (for the tracking timeline).
  DateTime? reachedAt(OrderStatus status) {
    for (final e in history.reversed) {
      if (e.to == status) return e.at;
    }
    return null;
  }

  /// True when kitchen/delivery steps were produced by the demo simulator, not a real restaurant.
  bool get progressIsSimulated => history.any((e) => e.note == 'Demo restaurant simulator');
}

class PaymentSession {
  const PaymentSession({
    required this.reference,
    required this.amount,
    required this.simulated,
  });

  factory PaymentSession.fromJson(Json j) => PaymentSession(
    reference: j['reference'] as String,
    amount: parseMoney(j['amount']),
    simulated: j['simulated'] as bool,
  );

  final String reference;
  final Kobo amount;
  final bool simulated;
}

class PaymentVerification {
  const PaymentVerification({
    required this.status,
    required this.orderId,
    required this.orderReference,
    required this.orderStatus,
    this.failureReason,
  });

  factory PaymentVerification.fromJson(Json j) => PaymentVerification(
    status: j['status'] as String,
    orderId: j['orderId'] as String,
    orderReference: j['orderReference'] as String,
    orderStatus: OrderStatus.parse(j['orderStatus']),
    failureReason: j['failureReason'] as String?,
  );

  /// succeeded | failed | cancelled | pending
  final String status;
  final String orderId;
  final String orderReference;
  final OrderStatus orderStatus;
  final String? failureReason;

  bool get succeeded => status == 'succeeded';
  bool get pending => status == 'pending';
}
