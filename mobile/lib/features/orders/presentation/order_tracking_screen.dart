import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../cart/application/cart_controller.dart';
import '../application/order_providers.dart';
import '../data/order_models.dart';
import '../data/order_updates.dart';
import 'order_status_tag.dart';

/// Live order status. Updates arrive over Socket.IO; a 10-second poll keeps the screen correct
/// when the socket is unavailable. There is no map: QuickBite has no rider GPS, so it shows only
/// the stages the server has recorded, each with its real timestamp.
class OrderTrackingScreen extends ConsumerStatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends ConsumerState<OrderTrackingScreen> {
  static const pollEvery = Duration(seconds: 10);

  StreamSubscription<Object?>? _pushes;
  ProviderSubscription<OrderUpdates>? _updates;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // listenManual (not read) keeps the auto-disposed socket provider alive while this screen is open.
    _updates = ref.listenManual(orderUpdatesProvider, (_, _) {});
    final updates = _updates!.read();
    _pushes = updates.stream.where((p) => p.orderId == widget.orderId).listen((_) => _reload());
    unawaited(updates.connect());
    _poll = Timer.periodic(pollEvery, (_) {
      final order = ref.read(orderDetailProvider(widget.orderId)).value;
      if (order == null || !order.status.isTerminal) _reload();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_pushes?.cancel());
    _updates?.close();
    super.dispose();
  }

  void _reload() {
    if (mounted) ref.invalidate(orderDetailProvider(widget.orderId));
  }

  Future<void> _cancel(OrderDetail order) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: const Text(
          "This order hasn't been paid yet, so the restaurant hasn't received it. It will stay in your history as cancelled.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep order'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Cancel order'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _act(() async {
      await ref.read(orderRepositoryProvider).cancel(order.id);
      _reload();
      if (mounted) showSnack(context, 'Order ${order.summary.reference} was cancelled.');
    });
  }

  Future<void> _reorder(OrderDetail order) async {
    await _act(() async {
      final result = await ref.read(orderRepositoryProvider).reorder(order.id);
      ref.read(cartControllerProvider.notifier).adoptServerCart(result.cart);
      if (!mounted) return;
      if (result.skipped.isNotEmpty) {
        showSnack(
          context,
          'Not available any more: ${result.skipped.join(', ')}.',
        );
      }
      if (result.cart.items.isNotEmpty) unawaited(context.push('/cart'));
    });
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(orderDetailProvider(widget.orderId));
    return Scaffold(
      appBar: AppBar(
        title: Text(detail.value?.summary.reference ?? 'Order'),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/orders'),
        ),
      ),
      body: detail.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        loading: () => const ListSkeleton(count: 2, imageHeight: 0),
        error: (e, _) => ErrorView(error: e, onRetry: _reload),
        data: (order) => RefreshIndicator(
          color: QbColors.tangerineDeep,
          onRefresh: () => ref.refresh(orderDetailProvider(widget.orderId).future),
          child: _body(context, order),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, OrderDetail order) {
    final text = Theme.of(context).textTheme;
    final status = order.status;
    final inProgress = status.progressIndex >= 0;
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
        FadeSlideIn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                order.summary.restaurantName,
                style: text.bodyMedium?.copyWith(color: QbColors.muted),
              ),
              const SizedBox(height: 2),
              Semantics(
                liveRegion: true,
                child: Text(status.label, style: text.headlineSmall),
              ),
              const SizedBox(height: QbSpace.sm),
              OrderStatusTag(status: status),
            ],
          ),
        ),
        const SizedBox(height: QbSpace.xl),
        if (inProgress) ...[
          _ProgressBar(
            index: status.progressIndex,
            count: OrderStatus.progress.length,
          ),
          const SizedBox(height: QbSpace.xl),
          for (final (i, stage) in OrderStatus.progress.indexed)
            _Stage(
              label: stage.label,
              at: order.reachedAt(stage),
              done: i <= status.progressIndex,
              current: i == status.progressIndex && !status.isTerminal,
              last: i == OrderStatus.progress.length - 1,
            ),
          if (order.progressIsSimulated)
            const Padding(
              padding: EdgeInsets.only(top: QbSpace.sm),
              child: Tag.neutral(
                label: 'Demo: kitchen and delivery steps are simulated',
                icon: Icons.science_outlined,
              ),
            ),
        ] else
          _StatusNotice(order: order),
        const SizedBox(height: QbSpace.xl),
        if (order.canPay)
          PrimaryButton(
            label: 'Complete payment',
            icon: Icons.payments_outlined,
            onPressed: () => context.push('/payment/${order.id}'),
          ),
        if (order.canCancel) ...[
          const SizedBox(height: QbSpace.sm),
          OutlinedButton(
            onPressed: _busy ? null : () => _cancel(order),
            child: const Text('Cancel order'),
          ),
        ],
        if (status.isTerminal || status == OrderStatus.paymentFailed)
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _reorder(order),
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Order again'),
          ),
        const SizedBox(height: QbSpace.xl),
        const SectionHeader(title: 'Details'),
        const SizedBox(height: QbSpace.sm),
        _Detail(icon: Icons.place_outlined, text: order.address),
        if (order.deliveryInstructions != null) _Detail(icon: Icons.notes_rounded, text: order.deliveryInstructions!),
        if (order.payment != null)
          _Detail(
            icon: Icons.payments_outlined,
            text: 'Payment ${order.payment!.status} · ${order.payment!.provider} (simulated)',
          ),
        const Divider(height: QbSpace.xxl),
        for (final line in order.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 32,
                  child: Text('${line.quantity}×', style: text.titleSmall),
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
                Text(formatCurrency(line.lineTotal, order.totals.currency)),
              ],
            ),
          ),
        const SizedBox(height: QbSpace.md),
        PriceRow(label: 'Subtotal', amount: order.totals.subtotal),
        if (order.totals.discount > 0)
          PriceRow(
            label: 'Promo',
            amount: order.totals.discount,
            negative: true,
          ),
        PriceRow(label: 'Delivery fee', amount: order.totals.deliveryFee),
        PriceRow(label: 'Service fee', amount: order.totals.serviceFee),
        PriceRow(label: 'VAT', amount: order.totals.tax),
        PriceRow(label: 'Total', amount: order.totals.total, emphasize: true),
      ],
    );
  }
}

/// Fills smoothly to the current stage. Only real, recorded stages count: no time-based guessing.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final fraction = (index + 1) / count;
    return Semantics(
      label: 'Step ${index + 1} of $count',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: 10,
          child: Stack(
            children: [
              const Positioned.fill(
                child: ColoredBox(color: QbColors.skeleton),
              ),
              TweenAnimationBuilder<double>(
                tween: Tween(end: fraction),
                duration: context.motion(QbDurations.celebration),
                curve: QbCurves.emphasized,
                // Full bar height, growing from the start edge.
                builder: (context, v, _) => FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: 1,
                  widthFactor: v.clamp(0, 1),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(gradient: QbColors.brandGradient),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({
    required this.label,
    required this.at,
    required this.done,
    required this.current,
    required this.last,
  });

  final String label;
  final DateTime? at;
  final bool done;
  final bool current;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = done ? QbColors.tangerineDeep : QbColors.border;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: context.motion(QbDurations.standard),
                  width: current ? 20 : 14,
                  height: current ? 20 : 14,
                  margin: EdgeInsets.only(top: current ? 0 : 3),
                  decoration: BoxDecoration(
                    color: done ? color : QbColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 2),
                    boxShadow: current
                        ? const [
                            BoxShadow(
                              color: Color(0x55FF6B35),
                              blurRadius: 10,
                              spreadRadius: 2,
                            ),
                          ]
                        : null,
                  ),
                  child: done && !current
                      ? const Icon(
                          Icons.check_rounded,
                          size: 10,
                          color: QbColors.surface,
                        )
                      : null,
                ),
                if (!last) Expanded(child: Container(width: 2, color: color)),
              ],
            ),
          ),
          const SizedBox(width: QbSpace.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: QbSpace.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                        color: done ? QbColors.charcoal : QbColors.muted,
                      ),
                    ),
                  ),
                  if (at != null)
                    Text(
                      DateFormat('HH:mm').format(at!.toLocal()),
                      style: text.bodySmall?.copyWith(color: QbColors.muted),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusNotice extends StatelessWidget {
  const _StatusNotice({required this.order});

  final OrderDetail order;

  @override
  Widget build(BuildContext context) {
    final message = switch (order.status) {
      OrderStatus.pendingPayment => 'The restaurant receives your order once payment is confirmed.',
      OrderStatus.paymentFailed =>
        order.payment?.failureReason ?? 'The payment did not go through. You can try again or order again later.',
      OrderStatus.cancelled => 'This order was cancelled. If you paid, a refund would be issued in a real deployment.',
      _ => '',
    };
    return Container(
      padding: const EdgeInsets.all(QbSpace.lg),
      decoration: BoxDecoration(
        color: QbColors.surface,
        borderRadius: QbRadius.card,
        border: Border.all(color: QbColors.border),
      ),
      child: Text(message),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: QbColors.muted),
        const SizedBox(width: QbSpace.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
