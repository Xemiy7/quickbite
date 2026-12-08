import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../catalog/data/catalog_models.dart';
import '../../profile/data/address_repository.dart';
import '../data/order_models.dart';
import '../data/order_repository.dart';
import '../data/order_updates.dart';

final orderRepositoryProvider = Provider<OrderRepository>(
  (ref) => OrderRepository(ref.watch(apiClientProvider)),
);

final addressRepositoryProvider = Provider<AddressRepository>(
  (ref) => AddressRepository(ref.watch(apiClientProvider)),
);

final addressesProvider = FutureProvider.autoDispose<List<Address>>(
  (ref) => ref.watch(addressRepositoryProvider).list(),
);

/// 'active' or 'past'.
final ordersProvider = FutureProvider.autoDispose.family<Paged<OrderSummary>, String>(
  (ref, scope) => ref.watch(orderRepositoryProvider).list(scope: scope),
);

final orderDetailProvider = FutureProvider.autoDispose.family<OrderDetail, String>(
  (ref, id) => ref.watch(orderRepositoryProvider).get(id),
);

/// One Socket.IO connection shared by tracking screens; closed when nothing listens.
final orderUpdatesProvider = Provider.autoDispose<OrderUpdates>((ref) {
  final updates = OrderUpdates(ref.watch(tokenStoreProvider));
  ref.onDispose(updates.dispose);
  return updates;
});
