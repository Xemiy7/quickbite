import type { Prisma } from '@prisma/client';
import { logger } from '../../lib/logger';
import { toMinor, type Minor } from '../../lib/money';
import { prisma } from '../../lib/prisma';
import { orderEvents, type OrderStatusEvent } from '../../realtime/events';
import { transitionOrder } from '../orders/orderStatus.service';
import type { ProviderEvent, ProviderOutcome } from './provider';

export interface PaymentResult {
  reference: string;
  outcome: Exclude<ProviderOutcome, 'pending'>;
  amount: Minor;
  currency: string;
}

/**
 * Applies a provider-confirmed result to our payment and order inside a transaction.
 * Idempotent: only a payment still `initialized` can change, so a replayed webhook, or a verify
 * call racing the webhook, does nothing the second time. A success whose amount or currency
 * differs from what we asked for is recorded as failed. Returns events to publish after commit.
 */
export async function applyPaymentResultTx(
  db: Prisma.TransactionClient,
  result: PaymentResult,
): Promise<OrderStatusEvent[]> {
  const events: OrderStatusEvent[] = [];
  const payment = await db.payment.findUnique({ where: { reference: result.reference }, include: { order: true } });
  if (!payment || payment.status !== 'initialized') return events;

  let outcome = result.outcome;
  let reason: string | null = null;
  if (outcome === 'success' && (result.amount !== toMinor(payment.amount) || result.currency !== payment.currency)) {
    outcome = 'failed';
    reason = 'The amount confirmed by the provider did not match the order total.';
    logger.warn({ reference: payment.reference }, 'Payment amount/currency mismatch');
  }
  if (outcome === 'failed') reason ??= 'Payment was declined.';
  if (outcome === 'cancelled') reason = 'Payment was cancelled.';

  const claimed = await db.payment.updateMany({
    where: { id: payment.id, status: 'initialized' },
    data: {
      status: outcome === 'success' ? 'succeeded' : outcome,
      verifiedAt: new Date(),
      failureReason: reason,
    },
  });
  if (claimed.count !== 1) return events; // another worker applied it first

  const order = payment.order;
  if (outcome === 'success') {
    if (order.status === 'pending_payment' || order.status === 'payment_failed') {
      events.push(await transitionOrder(db, order.id, 'confirmed', 'payment_provider', 'Payment verified'));
    } else {
      // The order was closed (e.g. cancelled) while the provider was processing. Flag for refund.
      await db.payment.update({
        where: { id: payment.id },
        data: { failureReason: `Paid while the order was ${order.status}; refund required.` },
      });
      logger.warn({ reference: payment.reference, orderStatus: order.status }, 'Payment succeeded on a closed order');
    }
  } else if (order.status === 'pending_payment') {
    events.push(await transitionOrder(db, order.id, 'payment_failed', 'payment_provider', reason ?? undefined));
  }
  return events;
}

export async function applyPaymentResult(result: PaymentResult): Promise<void> {
  const events = await prisma.$transaction((tx) => applyPaymentResultTx(tx, result));
  orderEvents.publish(events);
}

/**
 * Processes an authenticated webhook event exactly once. The event id is recorded in the same
 * transaction as its effects, so if processing fails nothing is recorded and the provider's retry
 * is processed normally; if it succeeded, a replay is reported as a duplicate and changes nothing.
 */
export async function processProviderEvent(provider: string, event: ProviderEvent): Promise<'processed' | 'duplicate'> {
  const outcome =
    event.type === 'charge.success' ? 'success' : event.type === 'charge.failed' ? 'failed' : ('cancelled' as const);
  const events = await prisma.$transaction(async (tx) => {
    // INSERT IGNORE on the (provider, eventId) unique key: 0 rows means this event was seen before.
    const recorded = await tx.paymentEvent.createMany({
      data: [{ provider, eventId: event.id, type: event.type, reference: event.data.reference }],
      skipDuplicates: true,
    });
    if (recorded.count === 0) return null;
    return applyPaymentResultTx(tx, {
      reference: event.data.reference,
      outcome,
      amount: toMinor(event.data.amount),
      currency: event.data.currency,
    });
  });
  if (!events) return 'duplicate';
  orderEvents.publish(events);
  return 'processed';
}
