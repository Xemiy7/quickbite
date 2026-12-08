import type { OrderStatus, Prisma, StatusActor } from '@prisma/client';
import { AppError } from '../../lib/errors';
import type { OrderStatusEvent } from '../../realtime/events';
import { canTransition } from './stateMachine';

type Tx = Prisma.TransactionClient;

/** Customer-facing notification copy per status. Statuses without copy do not notify. */
const NOTIFICATION_COPY: Partial<
  Record<OrderStatus, { title: string; body: (ref: string, restaurant: string) => string }>
> = {
  confirmed: { title: 'Order confirmed', body: (ref, r) => `Payment received for ${ref}. ${r} has your order.` },
  preparing: { title: 'Being prepared', body: (ref, r) => `${r} is preparing ${ref}.` },
  out_for_delivery: { title: 'On the way', body: (ref) => `${ref} is out for delivery.` },
  delivered: { title: 'Delivered', body: (ref) => `${ref} was delivered. Enjoy your meal!` },
  payment_failed: {
    title: 'Payment not completed',
    body: (ref) => `Payment for ${ref} did not go through. You can retry.`,
  },
  cancelled: { title: 'Order cancelled', body: (ref) => `${ref} was cancelled.` },
};

/**
 * Moves an order to a new status inside the caller's transaction.
 * - Rejects transitions the state machine does not allow for this actor (409 INVALID_TRANSITION).
 * - Uses a guarded update on the current status, so two concurrent writers cannot both succeed.
 * - Appends status history and an in-app notification (deduplicated by order + status).
 * Returns the event to publish once the transaction has committed.
 */
export async function transitionOrder(
  tx: Tx,
  orderId: string,
  to: OrderStatus,
  actor: StatusActor,
  note?: string,
): Promise<OrderStatusEvent> {
  const order = await tx.order.findUniqueOrThrow({
    where: { id: orderId },
    include: { restaurant: { select: { name: true } } },
  });
  if (!canTransition(order.status, to, actor)) {
    throw new AppError(409, 'INVALID_TRANSITION', `This order cannot move from ${order.status} to ${to}.`);
  }
  const now = new Date();
  const updated = await tx.order.updateMany({
    where: { id: orderId, status: order.status },
    data: { status: to, statusChangedAt: now },
  });
  if (updated.count !== 1) {
    throw new AppError(409, 'INVALID_TRANSITION', 'This order was updated by someone else. Refresh and try again.');
  }
  // Which occurrence of this status this is (payment can fail more than once before succeeding).
  const occurrence = await tx.orderStatusHistory.count({ where: { orderId, toStatus: to } });
  await tx.orderStatusHistory.create({
    data: { orderId, fromStatus: order.status, toStatus: to, actor, note: note ?? null, createdAt: now },
  });

  const copy = NOTIFICATION_COPY[to];
  if (copy) {
    // createMany + skipDuplicates makes a replayed event a no-op instead of a second notification.
    await tx.notification.createMany({
      data: [
        {
          userId: order.userId,
          orderId,
          type: `order.${to}`,
          title: copy.title,
          body: copy.body(order.reference, order.restaurant.name),
          dedupeKey: `order:${orderId}:${to}:${occurrence + 1}`,
        },
      ],
      skipDuplicates: true,
    });
  }

  return { userId: order.userId, orderId, reference: order.reference, status: to, at: now.toISOString() };
}
