import '../../../core/format/money.dart';
import '../../../core/networking/api_client.dart';

/// Limits mirrored from the API (which enforces them); the app uses them to disable controls early.
abstract final class CartLimits {
  static const maxLineQuantity = 20;
  static const maxCartItems = 50;
  static const maxCartLines = 30;
}

/// One line in the on-device cart. [unitPrice] is the menu price the customer saw, used only as an
/// estimate until the server's quote arrives.
class CartLine {
  const CartLine({
    required this.lineId,
    required this.menuItemId,
    required this.name,
    required this.imageUrl,
    required this.quantity,
    required this.choiceIds,
    required this.optionsLabel,
    required this.unitPrice,
    this.note,
  });

  factory CartLine.fromJson(Json j) => CartLine(
    lineId: j['lineId'] as String,
    menuItemId: j['menuItemId'] as String,
    name: j['name'] as String,
    imageUrl: j['imageUrl'] as String,
    quantity: j['quantity'] as int,
    choiceIds: (j['choiceIds'] as List<dynamic>).cast<String>(),
    optionsLabel: j['optionsLabel'] as String? ?? '',
    unitPrice: j['unitPrice'] as int,
    note: j['note'] as String?,
  );

  final String lineId;
  final String menuItemId;
  final String name;
  final String imageUrl;
  final int quantity;
  final List<String> choiceIds;
  final String optionsLabel;
  final Kobo unitPrice;
  final String? note;

  /// Lines with the same item, options and note are merged instead of duplicated.
  String get mergeKey => '$menuItemId|${([...choiceIds]..sort()).join(',')}|${note ?? ''}';

  CartLine copyWith({int? quantity, Kobo? unitPrice, String? optionsLabel}) => CartLine(
    lineId: lineId,
    menuItemId: menuItemId,
    name: name,
    imageUrl: imageUrl,
    quantity: quantity ?? this.quantity,
    choiceIds: choiceIds,
    optionsLabel: optionsLabel ?? this.optionsLabel,
    unitPrice: unitPrice ?? this.unitPrice,
    note: note,
  );

  Json toJson() => {
    'lineId': lineId,
    'menuItemId': menuItemId,
    'name': name,
    'imageUrl': imageUrl,
    'quantity': quantity,
    'choiceIds': choiceIds,
    'optionsLabel': optionsLabel,
    'unitPrice': unitPrice,
    'note': note,
  };

  Json toApi() => {
    'menuItemId': menuItemId,
    'quantity': quantity,
    'choiceIds': choiceIds,
    'note': note,
  };
}

class LocalCart {
  const LocalCart({
    this.restaurantId,
    this.restaurantName,
    this.lines = const [],
  });

  factory LocalCart.fromJson(Json j) => LocalCart(
    restaurantId: j['restaurantId'] as String?,
    restaurantName: j['restaurantName'] as String?,
    lines: (j['lines'] as List<dynamic>? ?? const []).cast<Json>().map(CartLine.fromJson).toList(),
  );

  static const empty = LocalCart();

  final String? restaurantId;
  final String? restaurantName;
  final List<CartLine> lines;

  bool get isEmpty => lines.isEmpty;
  int get itemCount => lines.fold(0, (n, l) => n + l.quantity);
  Kobo get estimatedSubtotal => lines.fold(0, (n, l) => n + l.unitPrice * l.quantity);

  Json toJson() => {
    'restaurantId': restaurantId,
    'restaurantName': restaurantName,
    'lines': lines.map((l) => l.toJson()).toList(),
  };

  Json toApi({String? promoCode}) => {
    'restaurantId': isEmpty ? null : restaurantId,
    'items': lines.map((l) => l.toApi()).toList(),
    'promoCode': promoCode,
  };
}

class Quote {
  const Quote({
    required this.currency,
    required this.subtotal,
    required this.deliveryFee,
    required this.serviceFee,
    required this.discount,
    required this.tax,
    required this.total,
    this.promoCode,
  });

  factory Quote.fromJson(Json j) => Quote(
    currency: j['currency'] as String,
    subtotal: parseMoney(j['subtotal']),
    deliveryFee: parseMoney(j['deliveryFee']),
    serviceFee: parseMoney(j['serviceFee']),
    discount: parseMoney(j['discount']),
    tax: parseMoney(j['tax']),
    total: parseMoney(j['total']),
    promoCode: j['promoCode'] as String?,
  );

  final String currency;
  final Kobo subtotal;
  final Kobo deliveryFee;
  final Kobo serviceFee;
  final Kobo discount;
  final Kobo tax;
  final Kobo total;
  final String? promoCode;
}

class PromoState {
  const PromoState({
    required this.code,
    required this.status,
    required this.message,
  });

  factory PromoState.fromJson(Json j) => PromoState(
    code: j['code'] as String,
    status: j['status'] as String,
    message: j['message'] as String,
  );

  final String code;

  /// applied | invalid | below_minimum
  final String status;
  final String message;

  bool get applied => status == 'applied';
}

class ServerCartLine {
  const ServerCartLine({
    required this.menuItemId,
    required this.name,
    required this.imageUrl,
    required this.quantity,
    required this.choiceIds,
    required this.note,
    required this.optionsLabel,
    required this.unitPrice,
    required this.lineTotal,
    required this.issues,
  });

  factory ServerCartLine.fromJson(Json j) => ServerCartLine(
    menuItemId: j['menuItemId'] as String,
    name: j['name'] as String,
    imageUrl: j['imageUrl'] as String,
    quantity: j['quantity'] as int,
    choiceIds: (j['choiceIds'] as List<dynamic>).cast<String>(),
    note: j['note'] as String?,
    optionsLabel: (j['options'] as List<dynamic>).cast<Json>().map((o) => o['choice'] as String).join(', '),
    unitPrice: parseMoney(j['unitPrice']),
    lineTotal: parseMoney(j['lineTotal']),
    issues: (j['issues'] as List<dynamic>).cast<String>(),
  );

  final String menuItemId;
  final String name;
  final String imageUrl;
  final int quantity;
  final List<String> choiceIds;
  final String? note;
  final String optionsLabel;
  final Kobo unitPrice;
  final Kobo lineTotal;
  final List<String> issues;

  String get mergeKey => '$menuItemId|${([...choiceIds]..sort()).join(',')}|${note ?? ''}';
}

/// The server's view of the cart: authoritative prices, fees, issues and checkout readiness.
class ServerCart {
  const ServerCart({
    required this.restaurantId,
    required this.restaurantName,
    required this.items,
    required this.quote,
    required this.promo,
    required this.issues,
    required this.checkoutReady,
  });

  factory ServerCart.fromJson(Json j) {
    final restaurant = j['restaurant'] as Json?;
    return ServerCart(
      restaurantId: restaurant?['id'] as String?,
      restaurantName: restaurant?['name'] as String?,
      items: (j['items'] as List<dynamic>).cast<Json>().map(ServerCartLine.fromJson).toList(),
      quote: Quote.fromJson(j['quote'] as Json),
      promo: j['promo'] == null ? null : PromoState.fromJson(j['promo'] as Json),
      issues: (j['issues'] as List<dynamic>).cast<Json>().map((i) => i['message'] as String).toList(),
      checkoutReady: j['checkoutReady'] as bool,
    );
  }

  final String? restaurantId;
  final String? restaurantName;
  final List<ServerCartLine> items;
  final Quote quote;
  final PromoState? promo;
  final List<String> issues;
  final bool checkoutReady;
}
