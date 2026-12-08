import type { Prisma, PromoCode } from '@prisma/client';
import { env } from '../../config/env';
import { fromMinor, toMinor } from '../../lib/money';
import { prisma } from '../../lib/prisma';
import { isOrderable, RESTAURANT_CARD_INCLUDE, restaurantCardDto, toOptionRules } from '../catalog/catalog.dto';
import {
  calculateQuote,
  lineTotal,
  unitPrice,
  validateSelection,
  type PricingConfig,
  type PromoRule,
  type Quote,
  type SelectedOption,
} from '../pricing/pricing';

export const pricingConfig = (): PricingConfig => ({
  serviceFeeBps: env.SERVICE_FEE_BPS,
  serviceFeeCap: toMinor(env.SERVICE_FEE_CAP),
  taxBps: env.TAX_BPS,
});

export interface BasketLineInput {
  menuItemId: string;
  quantity: number;
  choiceIds: string[];
  note?: string | null;
}

export interface PricedBasketLine {
  key: string;
  menuItemId: string;
  name: string;
  imageUrl: string;
  quantity: number;
  choiceIds: string[];
  note: string | null;
  options: SelectedOption[];
  unitPrice: number;
  lineTotal: number;
  /** Customer-facing reasons this line cannot be checked out. Empty means it is valid. */
  issues: string[];
}

export type PromoState =
  | { code: string; status: 'applied'; message: string }
  | { code: string; status: 'invalid' | 'below_minimum'; message: string };

export interface PricedBasket {
  restaurant: Prisma.RestaurantGetPayload<{ include: typeof RESTAURANT_CARD_INCLUDE }> | null;
  lines: PricedBasketLine[];
  quote: Quote;
  promo: PromoState | null;
  /** Basket-level problems (restaurant closed, minimum order not met). */
  issues: Array<{ code: 'RESTAURANT_UNAVAILABLE' | 'MIN_ORDER_NOT_MET'; message: string }>;
  checkoutReady: boolean;
}

const ITEM_INCLUDE = { optionGroups: { include: { choices: true } }, category: true } as const;

export async function findPromo(code: string | null | undefined): Promise<PromoCode | null> {
  if (!code) return null;
  const promo = await prisma.promoCode.findUnique({ where: { code: code.trim().toUpperCase() } });
  if (!promo || !promo.active || (promo.expiresAt && promo.expiresAt <= new Date())) return null;
  return promo;
}

/**
 * Re-reads every line from the live menu and prices it on the server. Client-supplied prices are
 * never used; the client only says which item, which options and how many.
 */
export async function priceBasket(
  restaurantId: string | null,
  inputs: BasketLineInput[],
  promoCode?: string | null,
): Promise<PricedBasket> {
  const restaurant = restaurantId
    ? await prisma.restaurant.findUnique({ where: { id: restaurantId }, include: RESTAURANT_CARD_INCLUDE })
    : null;
  const ids = [...new Set(inputs.map((l) => l.menuItemId))];
  const items = ids.length ? await prisma.menuItem.findMany({ where: { id: { in: ids } }, include: ITEM_INCLUDE }) : [];
  const byId = new Map(items.map((i) => [i.id, i]));

  const lines: PricedBasketLine[] = [];
  inputs.forEach((input, index) => {
    const item = byId.get(input.menuItemId);
    if (!item || item.restaurantId !== restaurantId) return; // unknown or foreign items are dropped
    const issues: string[] = [];
    if (!item.available || !item.category.active) issues.push(`${item.name} is sold out right now.`);
    const selection = validateSelection(toOptionRules(item.optionGroups), input.choiceIds);
    const options = selection.ok ? selection.selected : [];
    if (!selection.ok) issues.push(...selection.problems);
    const priced = {
      basePrice: toMinor(item.price),
      optionDeltas: options.map((o) => o.priceDelta),
      quantity: input.quantity,
    };
    lines.push({
      key: `${index}`,
      menuItemId: item.id,
      name: item.name,
      imageUrl: item.imageUrl,
      quantity: input.quantity,
      choiceIds: [...input.choiceIds].sort(),
      note: input.note ?? null,
      options,
      unitPrice: unitPrice(priced),
      lineTotal: lineTotal(priced),
      issues,
    });
  });

  const promo = await findPromo(promoCode);
  const promoRule: PromoRule | null = promo
    ? {
        code: promo.code,
        percentOffBps: promo.percentOffBps,
        maxDiscount: toMinor(promo.maxDiscount),
        minSubtotal: toMinor(promo.minSubtotal),
      }
    : null;

  const valid = lines.filter((l) => l.issues.length === 0);
  const quote = calculateQuote(
    valid.map((l) => ({ basePrice: l.unitPrice, optionDeltas: [], quantity: l.quantity })),
    restaurant ? toMinor(restaurant.deliveryFee) : 0,
    pricingConfig(),
    promoRule,
  );

  let promoState: PromoState | null = null;
  if (promoCode) {
    const code = promoCode.trim().toUpperCase();
    if (!promoRule) promoState = { code, status: 'invalid', message: 'This promo code is not valid.' };
    else if (quote.promoCode) promoState = { code, status: 'applied', message: promo!.description };
    else
      promoState = {
        code,
        status: 'below_minimum',
        message: `Spend at least ${env.CURRENCY} ${fromMinor(promoRule.minSubtotal)} to use this code.`,
      };
  }

  const issues: PricedBasket['issues'] = [];
  if (restaurant && lines.length && !isOrderable(restaurant)) {
    issues.push({ code: 'RESTAURANT_UNAVAILABLE', message: `${restaurant.name} is not taking orders right now.` });
  }
  if (restaurant && valid.length && quote.subtotal < toMinor(restaurant.minOrder)) {
    issues.push({
      code: 'MIN_ORDER_NOT_MET',
      message: `${restaurant.name} has a minimum order of ${env.CURRENCY} ${fromMinor(toMinor(restaurant.minOrder))}.`,
    });
  }

  return {
    restaurant: lines.length ? restaurant : null,
    lines,
    quote,
    promo: promoState,
    issues,
    checkoutReady: lines.length > 0 && lines.every((l) => l.issues.length === 0) && issues.length === 0,
  };
}

export function quoteDto(quote: Quote) {
  return {
    currency: env.CURRENCY,
    subtotal: fromMinor(quote.subtotal),
    deliveryFee: fromMinor(quote.deliveryFee),
    serviceFee: fromMinor(quote.serviceFee),
    discount: fromMinor(quote.discount),
    tax: fromMinor(quote.tax),
    total: fromMinor(quote.total),
    promoCode: quote.promoCode,
  };
}

export function basketDto(basket: PricedBasket) {
  return {
    restaurant: basket.restaurant ? restaurantCardDto(basket.restaurant) : null,
    items: basket.lines.map((l) => ({
      menuItemId: l.menuItemId,
      name: l.name,
      imageUrl: l.imageUrl,
      quantity: l.quantity,
      choiceIds: l.choiceIds,
      note: l.note,
      options: l.options.map((o) => ({ group: o.group, choice: o.choice, priceDelta: fromMinor(o.priceDelta) })),
      unitPrice: fromMinor(l.unitPrice),
      lineTotal: fromMinor(l.lineTotal),
      issues: l.issues,
    })),
    itemCount: basket.lines.reduce((n, l) => n + l.quantity, 0),
    quote: quoteDto(basket.quote),
    promo: basket.promo,
    issues: basket.issues,
    checkoutReady: basket.checkoutReady,
  };
}
