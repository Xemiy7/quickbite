import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../cart/application/cart_controller.dart';
import '../../orders/application/order_providers.dart';
import '../../profile/data/address_repository.dart';
import '../../profile/presentation/address_form.dart';

/// Checkout: choose an address, add instructions, review the server's total and place the order.
///
/// One idempotency key is used for every retry of this checkout, so a double tap or a retry after
/// a timeout cannot create two orders. It is only renewed when the server refuses the order.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  static const _uuid = Uuid();
  String _idempotencyKey = _uuid.v4();
  final _instructions = TextEditingController();
  String? _addressId;
  bool _placing = false;
  String? _addressError;

  @override
  void initState() {
    super.initState();
    // Re-price on entry so the total shown is current.
    unawaited(ref.read(cartControllerProvider.notifier).refresh());
  }

  @override
  void dispose() {
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _addAddress() async {
    final created = await showAddressForm(context, ref);
    if (created == null || !mounted) return;
    ref.invalidate(addressesProvider);
    setState(() {
      _addressId = created.id;
      _addressError = null;
    });
  }

  Future<void> _place(List<Address> addresses) async {
    final cart = ref.read(cartControllerProvider);
    final server = cart.server;
    final addressId = _addressId ?? _defaultAddress(addresses)?.id;
    if (addressId == null) {
      setState(() => _addressError = 'Add a delivery address to continue.');
      return;
    }
    if (server == null || !cart.canCheckout || _placing) return;
    setState(() => _placing = true);
    try {
      final instructions = _instructions.text.trim();
      final order = await ref
          .read(orderRepositoryProvider)
          .placeOrder(
            idempotencyKey: _idempotencyKey,
            addressId: addressId,
            expectedTotal: server.quote.total,
            promoCode: cart.promoCode,
            deliveryInstructions: instructions.isEmpty ? null : instructions,
          );
      ref.read(cartControllerProvider.notifier).clearAfterOrder();
      if (mounted) context.go('/payment/${order.id}');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (!e.isNetwork) _idempotencyKey = _uuid.v4(); // the server refused this attempt; a new one is a new order
      await _explain(e);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  Future<void> _explain(ApiException e) async {
    final controller = ref.read(cartControllerProvider.notifier);
    switch (e.code) {
      case 'PRICE_CHANGED':
        await controller.refresh();
        if (!mounted) return;
        final total = ref.read(cartControllerProvider).server?.quote.total;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Prices have changed'),
            content: Text(
              total == null
                  ? 'Some prices changed since you opened checkout. Please review your order.'
                  : 'Some prices changed since you opened checkout. Your new total is ${formatNaira(total)}. '
                        'Please review it before placing the order.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Review order'),
              ),
            ],
          ),
        );
      case 'ITEM_UNAVAILABLE' || 'RESTAURANT_UNAVAILABLE' || 'MIN_ORDER_NOT_MET' || 'PROMO_INVALID' || 'CART_EMPTY':
        await controller.refresh();
        if (!mounted) return;
        showSnack(context, e.message);
        if (e.code != 'PROMO_INVALID') context.pop();
      default:
        showSnack(context, e.message);
    }
  }

  Address? _defaultAddress(List<Address> addresses) {
    if (addresses.isEmpty) return null;
    return addresses.firstWhere(
      (a) => a.isDefault,
      orElse: () => addresses.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    final addresses = ref.watch(addressesProvider);
    final text = Theme.of(context).textTheme;
    final quote = cart.server?.quote;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: addresses.when(
        loading: () => const ListSkeleton(count: 2, imageHeight: 0),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(addressesProvider),
        ),
        data: (list) {
          final selected = _addressId ?? _defaultAddress(list)?.id;
          return ListView(
            padding: context.centered(
              const EdgeInsets.fromLTRB(
                QbSpace.page,
                QbSpace.sm,
                QbSpace.page,
                QbSpace.xxxl,
              ),
            ),
            children: [
              SectionHeader(
                title: 'Deliver to',
                trailing: TextButton.icon(
                  onPressed: _addAddress,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New address'),
                ),
              ),
              if (list.isEmpty)
                _AddressPrompt(error: _addressError, onAdd: _addAddress)
              else
                RadioGroup<String>(
                  groupValue: selected,
                  onChanged: (v) => setState(() => _addressId = v),
                  child: Column(
                    children: [
                      for (final a in list)
                        RadioListTile<String>(
                          value: a.id,
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: [
                              Text(a.label, style: text.titleSmall),
                              if (a.isDefault) ...[
                                const SizedBox(width: QbSpace.sm),
                                const Tag.neutral(label: 'Default'),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            '${a.recipient} · ${a.phone}\n${a.oneLine}',
                          ),
                          isThreeLine: true,
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: QbSpace.lg),
              TextField(
                controller: _instructions,
                maxLength: 200,
                maxLines: 3,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Delivery instructions (optional)',
                  hintText: 'Gate code, landmark, call on arrival…',
                ),
              ),
              const SizedBox(height: QbSpace.lg),
              SectionHeader(
                title: 'Your order',
                subtitle: cart.local.restaurantName,
              ),
              const SizedBox(height: QbSpace.sm),
              for (final line in cart.local.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text(
                          '${line.quantity}×',
                          style: text.titleSmall,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(line.name),
                            if (line.optionsLabel.isNotEmpty)
                              Text(
                                line.optionsLabel,
                                style: text.bodySmall?.copyWith(
                                  color: QbColors.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        formatNaira(
                          cart.serverLineFor(line)?.lineTotal ?? line.unitPrice * line.quantity,
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: QbSpace.xxl),
              if (cart.syncError != null && !cart.syncing)
                ErrorView(
                  error: cart.syncError!,
                  compact: true,
                  onRetry: () => unawaited(
                    ref.read(cartControllerProvider.notifier).refresh(),
                  ),
                )
              else if (quote == null)
                const LinearProgressIndicator(color: QbColors.tangerine)
              else ...[
                PriceRow(label: 'Subtotal', amount: quote.subtotal),
                if (quote.discount > 0)
                  PriceRow(
                    label: 'Promo (${quote.promoCode})',
                    amount: quote.discount,
                    negative: true,
                  ),
                PriceRow(label: 'Delivery fee', amount: quote.deliveryFee),
                PriceRow(label: 'Service fee', amount: quote.serviceFee),
                PriceRow(label: 'VAT (7.5%)', amount: quote.tax),
                const SizedBox(height: QbSpace.sm),
                PriceRow(label: 'Total', amount: quote.total, emphasize: true),
              ],
              if (cart.server != null)
                for (final issue in cart.server!.issues)
                  Padding(
                    padding: const EdgeInsets.only(top: QbSpace.sm),
                    child: Text(
                      issue,
                      style: const TextStyle(
                        color: QbColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              const SizedBox(height: QbSpace.lg),
              Container(
                padding: const EdgeInsets.all(QbSpace.md),
                decoration: BoxDecoration(
                  color: QbColors.tangerineSoft,
                  borderRadius: BorderRadius.circular(QbRadius.sm),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.science_outlined, color: QbColors.tangerineDeep),
                    SizedBox(width: QbSpace.sm),
                    Expanded(
                      child: Text(
                        'Demo build: payment is simulated on the next screen. No card is charged and no money moves.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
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
            label: 'Place order',
            busy: _placing,
            icon: Icons.lock_outline_rounded,
            trailing: quote == null ? null : Text(formatNaira(quote.total)),
            onPressed: cart.canCheckout && addresses.hasValue ? () => _place(addresses.value!) : null,
          ),
        ),
      ),
    );
  }
}

class _AddressPrompt extends StatelessWidget {
  const _AddressPrompt({required this.error, required this.onAdd});

  final String? error;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(QbSpace.lg),
    decoration: BoxDecoration(
      borderRadius: QbRadius.card,
      border: Border.all(
        color: error == null ? QbColors.border : QbColors.error,
        width: error == null ? 1 : 2,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          error ?? 'You have no saved addresses yet.',
          style: TextStyle(
            color: error == null ? QbColors.charcoal : QbColors.error,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: QbSpace.sm),
        OutlinedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_location_alt_outlined),
          label: const Text('Add address'),
        ),
      ],
    ),
  );
}
