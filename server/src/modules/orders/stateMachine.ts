import type { OrderStatus, StatusActor } from '@prisma/client';

/**
 * The order lifecycle. Each status lists the statuses it may move to and which actors may make
 * that move. Anything not listed is rejected by the server. Customers can only cancel an unpaid
 * order or retry a failed payment; nobody but the restaurant/courier side can mark delivery.
 */
const TRANSITIONS: Record<OrderStatus, Partial<Record<OrderStatus, readonly StatusActor[]>>> = {
  pending_payment: {
    confirmed: ['payment_provider'],
    payment_failed: ['payment_provider'],
    cancelled: ['customer', 'system'],
  },
  payment_failed: {
    pending_payment: ['customer'],
    confirmed: ['payment_provider'],
    cancelled: ['customer', 'system'],
  },
  confirmed: {
    accepted: ['restaurant'],
    cancelled: ['restaurant', 'system'],
  },
  accepted: {
    preparing: ['restaurant'],
    cancelled: ['restaurant', 'system'],
  },
  preparing: {
    ready_for_pickup: ['restaurant'],
  },
  ready_for_pickup: {
    out_for_delivery: ['restaurant'],
  },
  out_for_delivery: {
    delivered: ['restaurant'],
  },
  delivered: {},
  cancelled: {},
};

export const TERMINAL_STATUSES: readonly OrderStatus[] = ['delivered', 'cancelled'];

/** Statuses a customer sees on the progress path, in order. */
export const PROGRESS_PATH: readonly OrderStatus[] = [
  'confirmed',
  'accepted',
  'preparing',
  'ready_for_pickup',
  'out_for_delivery',
  'delivered',
];

export function canTransition(from: OrderStatus, to: OrderStatus, actor: StatusActor): boolean {
  return TRANSITIONS[from][to]?.includes(actor) ?? false;
}

export function allowedNext(from: OrderStatus, actor: StatusActor): OrderStatus[] {
  return (Object.entries(TRANSITIONS[from]) as Array<[OrderStatus, readonly StatusActor[]]>)
    .filter(([, actors]) => actors.includes(actor))
    .map(([to]) => to);
}

/** The next kitchen/delivery stage after `status`, or null once delivered or off the path. */
export function nextProgressStatus(status: OrderStatus): OrderStatus | null {
  const index = PROGRESS_PATH.indexOf(status);
  if (index < 0 || index === PROGRESS_PATH.length - 1) return null;
  return PROGRESS_PATH[index + 1] ?? null;
}
