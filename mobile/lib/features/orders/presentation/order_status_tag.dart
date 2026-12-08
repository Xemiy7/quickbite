import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/common.dart';
import '../data/order_models.dart';

/// Status pill with an icon, so state is never conveyed by colour alone.
class OrderStatusTag extends StatelessWidget {
  const OrderStatusTag({super.key, required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
    OrderStatus.delivered => Tag.positive(
      label: status.label,
      icon: Icons.check_circle_outline_rounded,
    ),
    OrderStatus.cancelled => Tag.neutral(
      label: status.label,
      icon: Icons.block_rounded,
    ),
    OrderStatus.paymentFailed || OrderStatus.pendingPayment => Tag.warning(
      label: status.label,
      icon: Icons.payments_outlined,
    ),
    _ => Tag(label: status.label, icon: Icons.delivery_dining_rounded),
  };
}
