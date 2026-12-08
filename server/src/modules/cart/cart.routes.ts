import { Router } from 'express';
import { z } from 'zod';
import { AppError, badRequest } from '../../lib/errors';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';
import { CART_LIMITS } from '../pricing/pricing';
import { basketDto, priceBasket, type BasketLineInput } from './basket';

const id = z.string().trim().min(1).max(40);
const promoCode = z
  .string()
  .trim()
  .max(20)
  .transform((v) => v.toUpperCase() || null)
  .nullable()
  .optional();

const lineSchema = z.object({
  menuItemId: id,
  quantity: z
    .number()
    .int('Quantity must be a whole number.')
    .min(1, 'Quantity must be at least 1.')
    .max(CART_LIMITS.maxLineQuantity, `You can add up to ${CART_LIMITS.maxLineQuantity} of one item.`),
  choiceIds: z.array(id).max(30).default([]),
  note: z
    .string()
    .trim()
    .max(CART_LIMITS.maxNoteLength)
    .transform((v) => v || null)
    .nullable()
    .optional(),
});

const putSchema = z.object({
  restaurantId: id.nullable(),
  items: z.array(lineSchema).max(CART_LIMITS.maxCartLines, `A cart can hold up to ${CART_LIMITS.maxCartLines} lines.`),
  promoCode,
});

const getQuery = z.object({ promoCode });

export async function loadCartLines(
  userId: string,
): Promise<{ restaurantId: string | null; lines: BasketLineInput[] }> {
  const cart = await prisma.cart.findUnique({
    where: { userId },
    include: { items: { orderBy: { sortOrder: 'asc' } } },
  });
  if (!cart) return { restaurantId: null, lines: [] };
  return {
    restaurantId: cart.restaurantId,
    lines: cart.items.map((i) => ({
      menuItemId: i.menuItemId,
      quantity: i.quantity,
      choiceIds: Array.isArray(i.choiceIds) ? (i.choiceIds as string[]) : [],
      note: i.note,
    })),
  };
}

export async function saveCart(userId: string, restaurantId: string | null, lines: BasketLineInput[]) {
  await prisma.$transaction(async (tx) => {
    const cart = await tx.cart.upsert({
      where: { userId },
      update: { restaurantId: lines.length ? restaurantId : null },
      create: { userId, restaurantId: lines.length ? restaurantId : null },
    });
    await tx.cartItem.deleteMany({ where: { cartId: cart.id } });
    if (lines.length) {
      await tx.cartItem.createMany({
        data: lines.map((l, i) => ({
          cartId: cart.id,
          menuItemId: l.menuItemId,
          quantity: l.quantity,
          choiceIds: [...l.choiceIds].sort(),
          note: l.note ?? null,
          sortOrder: i,
        })),
      });
    }
  });
}

export const cartRouter = Router();

/** The saved cart, re-priced against the live menu. */
cartRouter.get('/', async (req, res) => {
  const { promoCode: code } = parse(getQuery, req.query);
  const { restaurantId, lines } = await loadCartLines(req.auth!.user.id);
  res.json({ data: basketDto(await priceBasket(restaurantId, lines, code)) });
});

/**
 * Replaces the saved cart with the app's copy (sync). All lines must come from one restaurant;
 * switching restaurants is an explicit client action that sends a cart with only the new items.
 */
/** Validates a cart body: limits, one restaurant, and drops items that no longer exist. */
async function parseCartBody(body: unknown) {
  const input = parse(putSchema, body);
  const totalQuantity = input.items.reduce((n, l) => n + l.quantity, 0);
  if (totalQuantity > CART_LIMITS.maxCartItems) {
    throw badRequest(`A cart can hold up to ${CART_LIMITS.maxCartItems} items.`);
  }
  if (input.items.length && !input.restaurantId) throw badRequest('restaurantId is required when the cart has items.');

  if (input.items.length) {
    const ids = [...new Set(input.items.map((l) => l.menuItemId))];
    const found = await prisma.menuItem.findMany({
      where: { id: { in: ids } },
      select: { id: true, restaurantId: true },
    });
    if (found.some((i) => i.restaurantId !== input.restaurantId)) {
      throw new AppError(
        409,
        'CART_RESTAURANT_MISMATCH',
        'A cart can only hold items from one restaurant. Clear the cart to order from a different one.',
      );
    }
    // Items that no longer exist are dropped silently; they cannot be priced or ordered.
    const known = new Set(found.map((i) => i.id));
    input.items = input.items.filter((l) => known.has(l.menuItemId));
  }
  return input;
}

cartRouter.put('/', async (req, res) => {
  const input = await parseCartBody(req.body);
  await saveCart(req.auth!.user.id, input.restaurantId, input.items);
  res.json({ data: basketDto(await priceBasket(input.restaurantId, input.items, input.promoCode)) });
});

/**
 * Public: prices a cart without saving it, so guests see server-calculated totals before they
 * sign in. Same validation and pricing as the saved cart.
 */
export const quoteRouter = Router();
quoteRouter.post('/', async (req, res) => {
  const input = await parseCartBody(req.body);
  res.json({ data: basketDto(await priceBasket(input.restaurantId, input.items, input.promoCode)) });
});
cartRouter.delete('/', async (req, res) => {
  await saveCart(req.auth!.user.id, null, []);
  res.status(204).end();
});
