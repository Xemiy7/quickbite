import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/state_views.dart';
import '../application/order_providers.dart';
import '../data/order_models.dart';
import 'order_status_tag.dart';

/// Order history, split into orders still in progress and finished ones.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Orders'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Active'),
              Tab(text: 'Past'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _OrderList(scope: 'active'),
            _OrderList(scope: 'past'),
          ],
        ),
      ),
    );
  }
}

class _OrderList extends ConsumerWidget {
  const _OrderList({required this.scope});

  final String scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersProvider(scope));
    return RefreshIndicator(
      color: QbColors.tangerineDeep,
      onRefresh: () => ref.refresh(ordersProvider(scope).future),
      child: orders.when(
        skipLoadingOnRefresh: true,
        loading: () => const ListSkeleton(count: 3, imageHeight: 0),
        error: (e, _) => ListView(
          children: [
            ErrorView(
              error: e,
              onRetry: () => ref.invalidate(ordersProvider(scope)),
            ),
          ],
        ),
        data: (page) => page.items.isEmpty
            ? ListView(
                children: [
                  EmptyView(
                    icon: scope == 'active' ? Icons.delivery_dining_outlined : Icons.receipt_long_outlined,
                    title: scope == 'active' ? 'No orders on the way' : 'No past orders yet',
                    message: scope == 'active'
                        ? 'When you place an order, you can follow it here.'
                        : 'Delivered and cancelled orders will appear here.',
                    action: scope == 'active'
                        ? FilledButton(
                            onPressed: () => context.go('/discover'),
                            child: const Text('Find food'),
                          )
                        : null,
                  ),
                ],
              )
            : ListView.separated(
                padding: context.centered(const EdgeInsets.all(QbSpace.page)),
                itemCount: page.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: QbSpace.md),
                itemBuilder: (context, i) => StaggeredEntrance(
                  index: i,
                  child: OrderCard(order: page.items[i]),
                ),
              ),
      ),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order});

  final OrderSummary order;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final when = DateFormat('d MMM, HH:mm').format(order.createdAt.toLocal());
    return Pressable(
      onTap: () => context.push('/orders/${order.id}'),
      child: Container(
        padding: const EdgeInsets.all(QbSpace.md),
        decoration: BoxDecoration(
          color: QbColors.surface,
          borderRadius: QbRadius.card,
          border: Border.all(color: QbColors.border),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              height: 64,
              child: AppNetworkImage(
                url: order.restaurantImage,
                borderRadius: BorderRadius.circular(QbRadius.sm),
                memCacheWidth: 160,
              ),
            ),
            const SizedBox(width: QbSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    order.restaurantName,
                    style: text.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    order.itemSummary,
                    style: text.bodySmall?.copyWith(color: QbColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  OrderStatusTag(status: order.status),
                ],
              ),
            ),
            const SizedBox(width: QbSpace.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatCurrency(order.total, order.currency),
                  style: text.titleSmall,
                ),
                Text(
                  when,
                  style: text.bodySmall?.copyWith(color: QbColors.muted),
                ),
                Text(
                  order.reference,
                  style: text.bodySmall?.copyWith(color: QbColors.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
