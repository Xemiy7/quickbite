import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/application/auth_controller.dart';
import '../application/cart_controller.dart';
import '../data/cart_models.dart';

/// The cart. Line prices shown before the server answers are marked as estimates; the totals and
/// the checkout button always come from the server's quote.
class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartControllerProvider);
    final controller = ref.read(cartControllerProvider.notifier);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your cart'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/discover'),
        ),
        actions: [
          if (!cart.isEmpty)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Empty your cart?'),
                    content: const Text('All items will be removed.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Keep items'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Empty cart'),
                      ),
                    ],
                  ),
                );
                if (ok == true) controller.clear();
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      body: cart.isEmpty
          ? EmptyView(
              icon: Icons.shopping_bag_outlined,
              title: 'Your cart is empty',
              message: 'Find a dish you like and it will appear here.',
              action: FilledButton(
                onPressed: () => context.go('/discover'),
                child: const Text('Browse restaurants'),
              ),
            )
          : RefreshIndicator(
              color: QbColors.tangerineDeep,
              onRefresh: controller.refresh,
              child: ListView(
                padding: context.centered(
                  const EdgeInsets.fromLTRB(
                    QbSpace.page,
                    QbSpace.sm,
                    QbSpace.page,
                    QbSpace.xxxl,
                  ),
                ),
                children: [
                  if (cart.local.restaurantName != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: QbSpace.md),
                      child: InkWell(
                        onTap: () => context.push(
                          '/restaurant/${cart.local.restaurantId}',
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.storefront_outlined,
                              size: 20,
                              color: QbColors.tangerineDeep,
                            ),
                            const SizedBox(width: QbSpace.sm),
                            Expanded(
                              child: Text(
                                cart.local.restaurantName!,
                                style: text.titleMedium,
                              ),
                            ),
                            const Text('Add more'),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ),
                  for (final (i, line) in cart.local.lines.indexed)
                    StaggeredEntrance(
                      key: ValueKey(line.lineId),
                      index: i,
                      child: _CartLineTile(
                        line: line,
                        server: cart.serverLineFor(line),
                        onQuantity: (q) => controller.setQuantity(line.lineId, q),
                      ),
                    ),
                  if (cart.server != null && cart.server!.issues.isNotEmpty) ...[
                    const SizedBox(height: QbSpace.md),
                    for (final issue in cart.server!.issues) _IssueBanner(message: issue),
                  ],
                  const SizedBox(height: QbSpace.xl),
                  _PromoField(cart: cart),
                  const SizedBox(height: QbSpace.xl),
                  _Totals(cart: cart, onRetry: controller.refresh),
                ],
              ),
            ),
      bottomNavigationBar: cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: context.centered(
                  const EdgeInsets.fromLTRB(
                    QbSpace.page,
                    QbSpace.sm,
                    QbSpace.page,
                    QbSpace.md,
                  ),
                ),
                child: PrimaryButton(
                  label: cart.syncing ? 'Updating prices…' : 'Go to checkout',
                  icon: Icons.lock_outline_rounded,
                  onPressed: cart.canCheckout ? () => _goToCheckout(context, ref) : null,
                  trailing: cart.server == null
                      ? null
                      : AnimatedNumberText(
                          value: cart.server!.quote.total,
                          format: formatNaira,
                        ),
                ),
              ),
            ),
    );
  }
}

/// Checkout needs an account: sign in first (over the cart), then continue straight to checkout.
Future<void> _goToCheckout(BuildContext context, WidgetRef ref) async {
  if (ref.read(currentUserProvider) == null) {
    final signedIn = await context.push<bool>('/sign-in?from=${Uri.encodeComponent('/checkout')}');
    if (signedIn != true || !context.mounted) return;
  }
  unawaited(context.push('/checkout'));
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({
    required this.line,
    required this.server,
    required this.onQuantity,
  });

  final CartLine line;
  final ServerCartLine? server;
  final ValueChanged<int> onQuantity;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final issues = server?.issues ?? const <String>[];
    final total = server?.lineTotal ?? line.unitPrice * line.quantity;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: QbSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: AppNetworkImage(
              url: line.imageUrl,
              borderRadius: BorderRadius.circular(QbRadius.sm),
              memCacheWidth: 160,
            ),
          ),
          const SizedBox(width: QbSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.name, style: text.titleSmall),
                if (line.optionsLabel.isNotEmpty)
                  Text(
                    line.optionsLabel,
                    style: text.bodySmall?.copyWith(color: QbColors.muted),
                  ),
                if (line.note != null)
                  Text(
                    'Note: ${line.note}',
                    style: text.bodySmall?.copyWith(
                      color: QbColors.muted,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                for (final issue in issues)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      issue,
                      style: text.bodySmall?.copyWith(
                        color: QbColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: QbSpace.sm),
                Row(
                  children: [
                    QuantityStepper(
                      value: line.quantity,
                      min: 0,
                      max: CartLimits.maxLineQuantity,
                      compact: true,
                      itemName: line.name,
                      onChanged: onQuantity,
                    ),
                    const Spacer(),
                    AnimatedNumberText(
                      value: total,
                      format: formatNaira,
                      style: text.titleSmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IssueBanner extends StatelessWidget {
  const _IssueBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: QbSpace.sm),
    padding: const EdgeInsets.all(QbSpace.md),
    decoration: BoxDecoration(
      color: QbColors.amberSoft,
      borderRadius: BorderRadius.circular(QbRadius.sm),
    ),
    child: Semantics(
      liveRegion: true,
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: QbColors.amber),
          const SizedBox(width: QbSpace.sm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: QbColors.amber,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _PromoField extends ConsumerStatefulWidget {
  const _PromoField({required this.cart});

  final CartState cart;

  @override
  ConsumerState<_PromoField> createState() => _PromoFieldState();
}

class _PromoFieldState extends ConsumerState<_PromoField> {
  late final _code = TextEditingController(text: widget.cart.promoCode ?? '');

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final promo = widget.cart.server?.promo;
    final applied = widget.cart.promoCode != null;
    final controller = ref.read(cartControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                enabled: !applied,
                textCapitalization: TextCapitalization.characters,
                maxLength: 32,
                decoration: const InputDecoration(
                  labelText: 'Promo code',
                  counterText: '',
                  prefixIcon: Icon(Icons.local_offer_outlined),
                ),
                onSubmitted: controller.applyPromo,
              ),
            ),
            const SizedBox(width: QbSpace.sm),
            applied
                ? TextButton(
                    onPressed: () {
                      _code.clear();
                      controller.removePromo();
                    },
                    child: const Text('Remove'),
                  )
                : OutlinedButton(
                    onPressed: () => controller.applyPromo(_code.text),
                    child: const Text('Apply'),
                  ),
          ],
        ),
        if (promo != null && applied)
          Padding(
            padding: const EdgeInsets.only(top: QbSpace.sm),
            child: Semantics(
              liveRegion: true,
              child: Text(
                promo.message,
                style: TextStyle(
                  color: promo.applied ? QbColors.green : QbColors.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.cart, required this.onRetry});

  final CartState cart;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final server = cart.server;
    if (cart.syncError != null && !cart.syncing) {
      return ErrorView(
        error: cart.syncError!,
        compact: true,
        onRetry: () => unawaited(onRetry()),
      );
    }
    if (server == null) {
      return const Shimmer(
        child: Column(
          children: [
            SkeletonBox(),
            SizedBox(height: 10),
            SkeletonBox(),
            SizedBox(height: 10),
            SkeletonBox(height: 22),
          ],
        ),
      );
    }
    final q = server.quote;
    return AnimatedOpacity(
      opacity: cart.quoteIsCurrent ? 1 : 0.55,
      duration: context.motion(QbDurations.quick),
      child: Container(
        padding: const EdgeInsets.all(QbSpace.lg),
        decoration: BoxDecoration(
          color: QbColors.surface,
          borderRadius: QbRadius.card,
          border: Border.all(color: QbColors.border),
        ),
        child: Column(
          children: [
            PriceRow(label: 'Subtotal', amount: q.subtotal),
            if (q.discount > 0)
              PriceRow(
                label: 'Promo (${q.promoCode})',
                amount: q.discount,
                negative: true,
              ),
            PriceRow(label: 'Delivery fee', amount: q.deliveryFee),
            PriceRow(label: 'Service fee', amount: q.serviceFee),
            PriceRow(label: 'VAT (7.5%)', amount: q.tax),
            const Divider(height: QbSpace.xl),
            PriceRow(label: 'Total', amount: q.total, emphasize: true),
            if (!cart.quoteIsCurrent)
              const Padding(
                padding: EdgeInsets.only(top: QbSpace.sm),
                child: Text(
                  'Updating prices…',
                  style: TextStyle(color: QbColors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
