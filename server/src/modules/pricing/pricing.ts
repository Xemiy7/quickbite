import { applyBps, type Minor } from '../../lib/money';

/** Hard limits that keep carts sane and payloads small. Mirrored in the mobile app. */
export const CART_LIMITS = {
  maxLineQuantity: 20,
  maxCartItems: 50,
  maxCartLines: 30,
  maxNoteLength: 140,
} as const;

export interface PricingConfig {
  serviceFeeBps: number;
  serviceFeeCap: Minor;
  taxBps: number;
}

export interface PromoRule {
  code: string;
  percentOffBps: number;
  maxDiscount: Minor;
  minSubtotal: Minor;
}

export interface PricedLine {
  basePrice: Minor;
  optionDeltas: Minor[];
  quantity: number;
}

export interface Quote {
  subtotal: Minor;
  deliveryFee: Minor;
  serviceFee: Minor;
  discount: Minor;
  tax: Minor;
  total: Minor;
  /** The promo actually applied (null when none was given or it did not qualify). */
  promoCode: string | null;
}

export function unitPrice(line: Pick<PricedLine, 'basePrice' | 'optionDeltas'>): Minor {
  return line.optionDeltas.reduce((sum, d) => sum + d, line.basePrice);
}

export function lineTotal(line: PricedLine): Minor {
  return unitPrice(line) * line.quantity;
}

/**
 * Prices a single-restaurant basket. The order of operations is fixed and documented:
 *   subtotal  = sum of (base price + option deltas) x quantity
 *   discount  = promo % of subtotal, capped, only when subtotal >= promo minimum
 *   service   = service-fee % of (subtotal - discount), capped
 *   tax (VAT) = tax % of (subtotal - discount); delivery and service fees are not taxed
 *   total     = subtotal - discount + delivery + service + tax
 * Percentages round half-up to the nearest minor unit.
 */
export function calculateQuote(
  lines: PricedLine[],
  deliveryFee: Minor,
  config: PricingConfig,
  promo?: PromoRule | null,
): Quote {
  const subtotal = lines.reduce((sum, line) => sum + lineTotal(line), 0);
  if (subtotal === 0) {
    return { subtotal: 0, deliveryFee: 0, serviceFee: 0, discount: 0, tax: 0, total: 0, promoCode: null };
  }
  const promoApplies = !!promo && subtotal >= promo.minSubtotal;
  const discount = promoApplies ? Math.min(applyBps(subtotal, promo.percentOffBps), promo.maxDiscount, subtotal) : 0;
  const discounted = subtotal - discount;
  const serviceFee = Math.min(applyBps(discounted, config.serviceFeeBps), config.serviceFeeCap);
  const tax = applyBps(discounted, config.taxBps);
  return {
    subtotal,
    deliveryFee,
    serviceFee,
    discount,
    tax,
    total: discounted + deliveryFee + serviceFee + tax,
    promoCode: promoApplies ? promo.code : null,
  };
}

// ---------------------------------------------------------------------------
// Option selection
// ---------------------------------------------------------------------------

export interface OptionGroupRule {
  id: string;
  name: string;
  selectionType: 'single' | 'multiple';
  required: boolean;
  minChoices: number;
  maxChoices: number;
  choices: Array<{ id: string; name: string; priceDelta: Minor; available: boolean }>;
}

export interface SelectedOption {
  groupId: string;
  group: string;
  choiceId: string;
  choice: string;
  priceDelta: Minor;
}

export type SelectionResult = { ok: true; selected: SelectedOption[] } | { ok: false; problems: string[] };

/**
 * Checks a set of chosen option ids against an item's option groups: every id must belong to
 * the item, each group's min/max and required rules must hold, and every choice must be available.
 */
export function validateSelection(groups: OptionGroupRule[], choiceIds: string[]): SelectionResult {
  const problems: string[] = [];
  const unique = new Set(choiceIds);
  if (unique.size !== choiceIds.length) problems.push('The same option was chosen more than once.');

  const owner = new Map<string, { group: OptionGroupRule; choice: OptionGroupRule['choices'][number] }>();
  for (const group of groups) for (const choice of group.choices) owner.set(choice.id, { group, choice });

  const selected: SelectedOption[] = [];
  for (const id of unique) {
    const hit = owner.get(id);
    if (!hit) {
      problems.push('An option you chose no longer exists for this item.');
      continue;
    }
    if (!hit.choice.available) problems.push(`"${hit.choice.name}" is currently unavailable.`);
    selected.push({
      groupId: hit.group.id,
      group: hit.group.name,
      choiceId: hit.choice.id,
      choice: hit.choice.name,
      priceDelta: hit.choice.priceDelta,
    });
  }

  for (const group of groups) {
    const count = selected.filter((s) => s.groupId === group.id).length;
    const min = group.required ? Math.max(1, group.minChoices) : group.minChoices;
    const max = group.selectionType === 'single' ? 1 : group.maxChoices;
    if (count < min)
      problems.push(`Choose ${min === 1 ? 'an option' : `at least ${min} options`} for "${group.name}".`);
    if (count > max) problems.push(`Choose at most ${max} option${max === 1 ? '' : 's'} for "${group.name}".`);
  }

  if (problems.length) return { ok: false, problems };
  // Stable order: as the menu lists them.
  const order = new Map<string, number>();
  let i = 0;
  for (const group of groups) for (const choice of group.choices) order.set(choice.id, i++);
  selected.sort((a, b) => (order.get(a.choiceId) ?? 0) - (order.get(b.choiceId) ?? 0));
  return { ok: true, selected };
}
