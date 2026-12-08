import { randomInt } from 'node:crypto';
import { Prisma, type Order, type OrderItem, type OrderStatusHistory, type Payment } from '@prisma/client';
import { Router } from 'express';
import { z } from 'zod';
import { env } from '../../config/env';
import { AppError, conflict, notFound } from '../../lib/errors';
import { fromMinor, toMinor } from '../../lib/money';
import { pageArgs, pageMeta, paginationSchema } from '../../lib/pagination';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';
import { paymentLimiter } from '../../middleware/rateLimit';
import { orderEvents } from '../../realtime/events';
import { findOwnedAddress } from '../addresses/addresses.routes';
import { basketDto, priceBasket, type BasketLineInput } from '../cart/basket';
import { loadCartLines, saveCart } from '../cart/cart.routes';
import { transitionOrder } from './orderStatus.service';
import { PROGRESS_PATH, TERMINAL_STATUSES } from './stateMachine';

const money = (v: Prisma.Decimal) => fromMinor(toMinor(v));

const createSchema = z.object({
  idempotencyKey: z
    .string()
    .trim()
    .regex(/^[A-Za-z0-9-]{16,64}$/, 'idempotencyKey must be 16-64 letters, digits or dashes.'),
  addressId: z.string().trim().min(1).max(40),
  deliveryInstructions: z
    .string()
    .trim()
    .max(280, 'Keep delivery instructions under 280 characters.')
    .transform((v) => v || null)
    .nullable()
    .optional(),
  promoCode: z
    .string()
    .trim()
    .max(20)
    .transform((v) => v.toUpperCase() || null)
    .nullable()
    .optional(),
  /** The total the customer reviewed. If the server's total differs, nothing is created. */
  expectedTotal: z.string().regex(/^\d{1,8}\.\d{2}$/, 'expectedTotal must look like 1234.00'),
});

const listQuery = paginationSchema.extend({ scope: z.enum(['active', 'past', 'all']).default('all') });
const idParam = z.object({ id: z.string().trim().min(1).max(40) });

const ACTIVE_STATUSES = [
  'pending_payment',
  'payment_failed',
  ...PROGRESS_PATH.filter((s) => s !== 'delivered'),
] as const;

// Unambiguous characters (no 0/O, 1/I/L) so references are easy to read aloud.
const REF_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
function newReference(): string {
  let out = 'QB-';
  for (let i = 0; i < 6; i++) out += REF_ALPHABET[randomInt(REF_ALPHABET.length)];
  return out;
}

type FullOrder = Order & {
  items: OrderItem[];
  history: OrderStatusHistory[];
  payments: Payment[];
  restaurant: { id: string; name: string; imageUrl: string };
};

const ORDER_INCLUDE = {
  items: { orderBy: { id: 'asc' } },
  history: { orderBy: [{ createdAt: 'asc' }, { id: 'asc' }] },
  payments: { orderBy: { createdAt: 'desc' } },
  restaurant: { select: { id: true, name: true, imageUrl: true } },
} satisfies Prisma.OrderInclude;

export function orderSummaryDto(
  o: Order & { restaurant: { id: string; name: string; imageUrl: string }; items: OrderItem[] },
) {
  return {
    id: o.id,
    reference: o.reference,
    status: o.status,
    restaurant: o.restaurant,
    itemCount: o.items.reduce((n, i) => n + i.quantity, 0),
    itemSummary: o.items.map((i) => `${i.quantity}× ${i.name}`).join(', '),
    currency: o.currency,
    total: money(o.total),
    isActive: !TERMINAL_STATUSES.includes(o.status),
    createdAt: o.createdAt,
    statusChangedAt: o.statusChangedAt,
  };
}

export function orderDetailDto(o: FullOrder) {
  const latestPayment = o.payments[0];
  return {
    ...orderSummaryDto(o),
    items: o.items.map((i) => ({
      id: i.id,
      menuItemId: i.menuItemId,
      name: i.name,
      imageUrl: i.imageUrl,
      quantity: i.quantity,
      unitPrice: money(i.unitPrice),
      lineTotal: money(i.lineTotal),
      options: i.options,
      note: i.note,
    })),
    totals: {
      currency: o.currency,
      subtotal: money(o.subtotal),
      deliveryFee: money(o.deliveryFee),
      serviceFee: money(o.serviceFee),
      discount: money(o.discount),
      tax: money(o.tax),
      total: money(o.total),
      promoCode: o.promoCode,
    },
    address: o.addressSnapshot,
    deliveryInstructions: o.deliveryInstructions,
    history: o.history.map((h) => ({
      from: h.fromStatus,
      to: h.toStatus,
      actor: h.actor,
      note: h.note,
      at: h.createdAt,
    })),
    payment: latestPayment
      ? {
          reference: latestPayment.reference,
          provider: latestPayment.provider,
          status: latestPayment.status,
          amount: money(latestPayment.amount),
          verifiedAt: latestPayment.verifiedAt,
          failureReason: latestPayment.failureReason,
        }
      : null,
    canCancel: o.status === 'pending_payment' || o.status === 'payment_failed',
    canPay: o.status === 'pending_payment' || o.status === 'payment_failed',
  };
}

export async function findOwnedOrder(userId: string, id: string): Promise<FullOrder> {
  const order = await prisma.order.findFirst({ where: { id, userId }, include: ORDER_INCLUDE });
  if (!order) throw notFound('Order not found.');
  return order;
}

export const ordersRouter = Router();

/**
 * Turns the saved cart into a pending order. Safe to retry with the same idempotencyKey: a repeat
 * returns the order created the first time (200) instead of creating another.
 */
ordersRouter.post('/', paymentLimiter, async (req, res) => {
  const userId = req.auth!.user.id;
  const input = parse(createSchema, req.body);

  const existing = await prisma.order.findUnique({
    where: { userId_idempotencyKey: { userId, idempotencyKey: input.idempotencyKey } },
    include: ORDER_INCLUDE,
  });
  if (existing) {
    res.status(200).json({ data: orderDetailDto(existing) });
    return;
  }

  const address = await findOwnedAddress(userId, input.addressId);
  const { restaurantId, lines } = await loadCartLines(userId);
  if (!restaurantId || lines.length === 0) throw conflict('CART_EMPTY', 'Your cart is empty.');

  const basket = await priceBasket(restaurantId, lines, input.promoCode);
  const cart = basketDto(basket);
  if (basket.lines.some((l) => l.issues.length)) {
    throw conflict('ITEM_UNAVAILABLE', 'Some items in your cart need attention before you can order.', { cart });
  }
  const basketIssue = basket.issues[0];
  if (basketIssue) throw conflict(basketIssue.code, basketIssue.message, { cart });
  if (input.promoCode && basket.promo?.status !== 'applied') {
    throw conflict('PROMO_INVALID', basket.promo?.message ?? 'This promo code is not valid.', { cart });
  }
  if (toMinor(input.expectedTotal) !== basket.quote.total) {
    throw conflict('PRICE_CHANGED', 'Prices changed since you reviewed your order. Please check the new total.', {
      cart,
    });
  }

  const q = basket.quote;
  const create = async () =>
    prisma.$transaction(async (tx) => {
      const order = await tx.order.create({
        data: {
          userId,
          restaurantId,
          reference: newReference(),
          status: 'pending_payment',
          currency: env.CURRENCY,
          subtotal: fromMinor(q.subtotal),
          deliveryFee: fromMinor(q.deliveryFee),
          serviceFee: fromMinor(q.serviceFee),
          discount: fromMinor(q.discount),
          tax: fromMinor(q.tax),
          total: fromMinor(q.total),
          promoCode: q.promoCode,
          addressSnapshot: {
            label: address.label,
            recipient: address.recipient,
            phone: address.phone,
            addressLine: address.addressLine,
            city: address.city,
          },
          deliveryInstructions: input.deliveryInstructions ?? address.instructions ?? null,
          idempotencyKey: input.idempotencyKey,
          items: {
            create: basket.lines.map((l) => ({
              menuItemId: l.menuItemId,
              name: l.name,
              imageUrl: l.imageUrl,
              unitPrice: fromMinor(l.unitPrice),
              quantity: l.quantity,
              options: l.options.map((o) => ({
                group: o.group,
                choice: o.choice,
                priceDelta: fromMinor(o.priceDelta),
              })),
              note: l.note,
              lineTotal: fromMinor(l.lineTotal),
            })),
          },
          history: { create: { fromStatus: null, toStatus: 'pending_payment', actor: 'customer' } },
        },
      });
      // The cart has become an order; empty it in the same transaction.
      await tx.cartItem.deleteMany({ where: { cart: { userId } } });
      await tx.cart.update({ where: { userId }, data: { restaurantId: null } });
      return order;
    });

  let orderId: string;
  try {
    orderId = (await create()).id;
  } catch (err) {
    if (err instanceof Prisma.PrismaClientKnownRequestError && err.code === 'P2002') {
      const target = String((err.meta as { target?: unknown } | undefined)?.target ?? '');
      if (target.includes('idempotency')) {
        // A concurrent duplicate submission won the race: return its order.
        const winner = await prisma.order.findUniqueOrThrow({
          where: { userId_idempotencyKey: { userId, idempotencyKey: input.idempotencyKey } },
          include: ORDER_INCLUDE,
        });
        res.status(200).json({ data: orderDetailDto(winner) });
        return;
      }
      orderId = (await create()).id; // reference collision: retry once with a new reference
    } else {
      throw err;
    }
  }
  res.status(201).json({ data: orderDetailDto(await findOwnedOrder(userId, orderId)) });
});

ordersRouter.get('/', async (req, res) => {
  const userId = req.auth!.user.id;
  const query = parse(listQuery, req.query);
  const where: Prisma.OrderWhereInput = {
    userId,
    ...(query.scope === 'active' && { status: { in: [...ACTIVE_STATUSES] } }),
    ...(query.scope === 'past' && { status: { in: [...TERMINAL_STATUSES] } }),
  };
  const [total, rows] = await Promise.all([
    prisma.order.count({ where }),
    prisma.order.findMany({
      where,
      include: { restaurant: { select: { id: true, name: true, imageUrl: true } }, items: true },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      ...pageArgs(query),
    }),
  ]);
  res.json({ data: rows.map(orderSummaryDto), meta: pageMeta(query, total) });
});

ordersRouter.get('/:id', async (req, res) => {
  const { id } = parse(idParam, req.params);
  res.json({ data: orderDetailDto(await findOwnedOrder(req.auth!.user.id, id)) });
});

/** Customers may cancel only before payment is confirmed. */
ordersRouter.post('/:id/cancel', async (req, res) => {
  const userId = req.auth!.user.id;
  const { id } = parse(idParam, req.params);
  const order = await findOwnedOrder(userId, id);
  if (order.payments.some((p) => p.status === 'succeeded')) {
    throw new AppError(409, 'INVALID_TRANSITION', 'This order has been paid and can no longer be cancelled here.');
  }
  const event = await prisma.$transaction((tx) => transitionOrder(tx, order.id, 'cancelled', 'customer'));
  orderEvents.publish([event]);
  res.json({ data: orderDetailDto(await findOwnedOrder(userId, id)) });
});

/**
 * Rebuilds the cart from a past order with the items that are still on the menu. The previous
 * cart is replaced; anything that could not be re-added is reported back.
 */
ordersRouter.post('/:id/reorder', async (req, res) => {
  const userId = req.auth!.user.id;
  const { id } = parse(idParam, req.params);
  const order = await findOwnedOrder(userId, id);

  const lines: BasketLineInput[] = [];
  const skipped: string[] = [];
  const items = await prisma.menuItem.findMany({
    where: { id: { in: order.items.flatMap((i) => (i.menuItemId ? [i.menuItemId] : [])) } },
    include: { optionGroups: { include: { choices: true } }, category: true },
  });
  const byId = new Map(items.map((i) => [i.id, i]));
  for (const line of order.items) {
    const item = line.menuItemId ? byId.get(line.menuItemId) : undefined;
    if (!item || !item.available || !item.category.active || item.restaurantId !== order.restaurantId) {
      skipped.push(line.name);
      continue;
    }
    // Map the snapshot's option names back to current choice ids; if any vanished, skip the line.
    const snapshot = (line.options as Array<{ group: string; choice: string }>) ?? [];
    const choiceIds: string[] = [];
    let complete = true;
    for (const opt of snapshot) {
      const choice = item.optionGroups
        .find((g) => g.name === opt.group)
        ?.choices.find((c) => c.name === opt.choice && c.available);
      if (choice) choiceIds.push(choice.id);
      else complete = false;
    }
    if (!complete) {
      skipped.push(line.name);
      continue;
    }
    lines.push({ menuItemId: item.id, quantity: line.quantity, choiceIds, note: line.note });
  }

  const basket = await priceBasket(order.restaurantId, lines);
  const valid = basket.lines.filter((l) => l.issues.length === 0);
  for (const l of basket.lines) if (l.issues.length) skipped.push(l.name);
  const kept = valid.map((l) => ({
    menuItemId: l.menuItemId,
    quantity: l.quantity,
    choiceIds: l.choiceIds,
    note: l.note,
  }));
  if (!kept.length) {
    throw conflict('ITEM_UNAVAILABLE', 'None of the items from this order are available right now.', { skipped });
  }
  await saveCart(userId, order.restaurantId, kept);
  res.json({ data: { cart: basketDto(await priceBasket(order.restaurantId, kept)), skipped } });
});
