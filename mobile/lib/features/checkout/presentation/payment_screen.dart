import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/success_mark.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/data/order_models.dart';

enum _Phase { loading, choose, verifying, succeeded, failed, error }

/// Pays for a pending order with the DEMO payment provider.
///
/// Nothing here touches real money. The customer picks an outcome on a clearly labelled simulated
/// sheet; the server settles the demo transaction and sends itself a signed webhook. Success is
/// shown only after the server verifies the payment, never on the button tap alone.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  static const _verifyAttempts = 10;

  _Phase _phase = _Phase.loading;
  PaymentSession? _session;
  OrderDetail? _order;
  String? _message;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.loading;
      _message = null;
    });
    final repo = ref.read(orderRepositoryProvider);
    try {
      final order = await repo.get(widget.orderId);
      if (!mounted) return;
      _order = order;
      if (!order.canPay) {
        // Already paid (or cancelled): show where the order stands instead of a payment sheet.
        setState(
          () => _phase = order.status == OrderStatus.cancelled ? _Phase.failed : _Phase.succeeded,
        );
        if (order.status == OrderStatus.cancelled) _message = 'This order was cancelled.';
        return;
      }
      final session = await repo.initializePayment(order.id);
      if (!mounted) return;
      setState(() {
        _session = session;
        _phase = _Phase.choose;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.error;
          _message = e.message;
        });
      }
    }
  }

  Future<void> _complete(String outcome) async {
    final session = _session;
    if (session == null || _submitting) return;
    setState(() => _submitting = true);
    final repo = ref.read(orderRepositoryProvider);
    try {
      await repo.completeDemoPayment(session.reference, outcome);
      if (!mounted) return;
      setState(() => _phase = _Phase.verifying);
      for (var attempt = 0; attempt < _verifyAttempts; attempt++) {
        final result = await repo.verifyPayment(session.reference);
        if (!mounted) return;
        if (!result.pending) {
          ref.invalidate(orderDetailProvider(widget.orderId));
          setState(() {
            _phase = result.succeeded ? _Phase.succeeded : _Phase.failed;
            _message = result.failureReason;
          });
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      setState(() {
        _phase = _Phase.error;
        _message = 'We could not confirm the payment yet. Check the order in a moment before paying again.';
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.error;
          _message = e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return PopScope(
      canPop: _phase != _Phase.verifying,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Payment'),
          automaticallyImplyLeading: false,
          actions: [
            if (_phase != _Phase.verifying)
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => context.go(
                  order == null ? '/orders' : '/orders/${order.id}',
                ),
              ),
          ],
        ),
        body: AnimatedSwitcher(
          duration: context.motion(QbDurations.standard),
          child: KeyedSubtree(key: ValueKey(_phase), child: _body(context)),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final order = _order;
    switch (_phase) {
      case _Phase.loading:
        return const Center(
          child: CircularProgressIndicator(color: QbColors.tangerineDeep),
        );
      case _Phase.error:
        return ErrorView(
          error: ApiException(
            code: 'PAYMENT',
            message: _message ?? 'Payment failed.',
          ),
          onRetry: _start,
        );
      case _Phase.verifying:
        return Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: QbColors.tangerineDeep),
                const SizedBox(height: QbSpace.lg),
                Text(
                  'Confirming payment with the server…',
                  style: text.titleMedium,
                ),
              ],
            ),
          ),
        );
      case _Phase.choose:
        final session = _session!;
        return ListView(
          padding: context.centered(const EdgeInsets.all(QbSpace.page)),
          children: [
            Container(
              padding: const EdgeInsets.all(QbSpace.xl),
              decoration: BoxDecoration(
                color: QbColors.surface,
                borderRadius: BorderRadius.circular(QbRadius.lg),
                border: Border.all(color: QbColors.tangerine, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Tag(
                    label: 'SIMULATED PAYMENT',
                    icon: Icons.science_outlined,
                  ),
                  const SizedBox(height: QbSpace.lg),
                  Text(
                    'Order ${order?.summary.reference ?? ''}',
                    style: text.bodyMedium?.copyWith(color: QbColors.muted),
                  ),
                  const SizedBox(height: QbSpace.xs),
                  Text(formatNaira(session.amount), style: text.displaySmall),
                  const SizedBox(height: QbSpace.lg),
                  Text(
                    'This is the QuickBite demo payment provider. No card details are collected and no money '
                    'moves. Choose what the payment should do, and the server will confirm the result.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: QbSpace.xl),
                  PrimaryButton(
                    label: 'Simulate successful payment',
                    icon: Icons.check_circle_outline_rounded,
                    busy: _submitting,
                    onPressed: () => _complete('success'),
                  ),
                  const SizedBox(height: QbSpace.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _submitting ? null : () => _complete('failed'),
                      child: const Text('Simulate a declined payment'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      case _Phase.succeeded:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(QbSpace.page),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SuccessMark(),
                const SizedBox(height: QbSpace.xl),
                Semantics(
                  liveRegion: true,
                  child: Text('Payment confirmed', style: text.headlineSmall),
                ),
                const SizedBox(height: QbSpace.sm),
                Text(
                  'Order ${order?.summary.reference ?? ''} is with the restaurant. (Demo payment, no money moved.)',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: QbColors.muted),
                ),
                const SizedBox(height: QbSpace.xxl),
                PrimaryButton(
                  label: 'Track order',
                  icon: Icons.delivery_dining_rounded,
                  onPressed: () => context.go('/orders/${widget.orderId}'),
                ),
                const SizedBox(height: QbSpace.sm),
                TextButton(
                  onPressed: () => context.go('/discover'),
                  child: const Text('Back to Discover'),
                ),
              ],
            ),
          ),
        );
      case _Phase.failed:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(QbSpace.page),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    color: QbColors.errorSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 48,
                    color: QbColors.error,
                  ),
                ),
                const SizedBox(height: QbSpace.xl),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Payment not completed',
                    style: text.headlineSmall,
                  ),
                ),
                const SizedBox(height: QbSpace.sm),
                Text(
                  _message ?? 'The payment was declined. Your order is saved; you can try again.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: QbColors.muted),
                ),
                const SizedBox(height: QbSpace.xxl),
                if (order?.status != OrderStatus.cancelled)
                  PrimaryButton(
                    label: 'Try again',
                    icon: Icons.refresh_rounded,
                    onPressed: _start,
                  ),
                const SizedBox(height: QbSpace.sm),
                TextButton(
                  onPressed: () => context.go('/orders/${widget.orderId}'),
                  child: const Text('View order'),
                ),
              ],
            ),
          ),
        );
    }
  }
}
