import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/cart_flight.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../application/cart_controller.dart';

/// The cart entry point. It is the destination of the add-to-cart flight, and its badge springs
/// when the flying thumbnail lands.
class CartButton extends ConsumerWidget {
  const CartButton({super.key, this.filled = false});

  /// A solid circular button for use over photography.
  final bool filled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartControllerProvider.select((s) => s.itemCount));
    return ValueListenableBuilder<int>(
      valueListenable: CartFlight.inFlight,
      builder: (context, inFlight, _) {
        final shown = (count - inFlight).clamp(0, 999);
        return CartFlightAnchor(
          child: Semantics(
            button: true,
            label: shown == 0 ? 'Cart, empty' : 'Cart, $shown item${shown == 1 ? '' : 's'}',
            excludeSemantics: true,
            child: SpringBadge(
              count: shown,
              child: IconButton(
                onPressed: () => context.push('/cart'),
                style: filled
                    ? IconButton.styleFrom(
                        backgroundColor: QbColors.surface,
                        foregroundColor: QbColors.charcoal,
                      )
                    : null,
                icon: const Icon(Icons.shopping_bag_outlined),
                tooltip: 'Cart',
              ),
            ),
          ),
        );
      },
    );
  }
}
