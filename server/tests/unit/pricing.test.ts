import { describe, expect, it } from 'vitest';
import { applyBps, fromMinor, toMinor } from '../../src/lib/money';
import {
  calculateQuote,
  lineTotal,
  validateSelection,
  type OptionGroupRule,
  type PricingConfig,
  type PromoRule,
} from '../../src/modules/pricing/pricing';

const config: PricingConfig = { serviceFeeBps: 500, serviceFeeCap: 100_000, taxBps: 750 };
const promo: PromoRule = { code: 'WELCOME10', percentOffBps: 1000, maxDiscount: 200_000, minSubtotal: 500_000 };

describe('money', () => {
  it('converts decimal strings to minor units exactly', () => {
    expect(toMinor('4500.00')).toBe(450_000);
    expect(toMinor('0.1')).toBe(10);
    expect(toMinor('19.99')).toBe(1999);
    expect(toMinor('-2.05')).toBe(-205);
    expect(toMinor(0.3)).toBe(30); // 0.1 + 0.2 style float noise never reaches stored amounts
  });

  it('rejects anything that is not a 2dp amount', () => {
    expect(() => toMinor('1.234')).toThrow();
    expect(() => toMinor('abc')).toThrow();
    expect(() => toMinor('1e3')).toThrow();
  });

  it('formats minor units back to the wire format', () => {
    expect(fromMinor(450_000)).toBe('4500.00');
    expect(fromMinor(5)).toBe('0.05');
    expect(fromMinor(-1050)).toBe('-10.50');
    expect(() => fromMinor(1.5)).toThrow();
  });

  it('rounds basis-point percentages half up', () => {
    expect(applyBps(1000, 750)).toBe(75);
    expect(applyBps(10, 750)).toBe(1); // 0.75 -> 1
    expect(applyBps(6, 750)).toBe(0); // 0.45 -> 0
    expect(applyBps(2, 2500)).toBe(1); // 0.5 -> 1 (half up)
  });
});

describe('calculateQuote', () => {
  it('adds option deltas to the unit price and multiplies by quantity', () => {
    expect(lineTotal({ basePrice: 450_000, optionDeltas: [150_000, 80_000], quantity: 2 })).toBe(1_360_000);
  });

  it('returns all zeros for an empty basket (no delivery fee on nothing)', () => {
    expect(calculateQuote([], 100_000, config)).toEqual({
      subtotal: 0,
      deliveryFee: 0,
      serviceFee: 0,
      discount: 0,
      tax: 0,
      total: 0,
      promoCode: null,
    });
  });

  it('itemises subtotal, delivery, service fee and VAT', () => {
    // 2 x 4500 = 9000.00; service 5% = 450.00; VAT 7.5% = 675.00; delivery 1000.00
    const q = calculateQuote([{ basePrice: 450_000, optionDeltas: [], quantity: 2 }], 100_000, config);
    expect(q).toEqual({
      subtotal: 900_000,
      deliveryFee: 100_000,
      serviceFee: 45_000,
      discount: 0,
      tax: 67_500,
      total: 900_000 + 100_000 + 45_000 + 67_500,
      promoCode: null,
    });
  });

  it('caps the service fee', () => {
    const q = calculateQuote([{ basePrice: 5_000_000, optionDeltas: [], quantity: 1 }], 0, config);
    expect(q.serviceFee).toBe(100_000);
  });

  it('applies a qualifying promo before fees and tax', () => {
    // subtotal 6000.00, discount 600.00 -> discounted 5400.00; service 270.00; VAT 405.00
    const q = calculateQuote([{ basePrice: 600_000, optionDeltas: [], quantity: 1 }], 100_000, config, promo);
    expect(q.discount).toBe(60_000);
    expect(q.serviceFee).toBe(27_000);
    expect(q.tax).toBe(40_500);
    expect(q.total).toBe(540_000 + 100_000 + 27_000 + 40_500);
    expect(q.promoCode).toBe('WELCOME10');
  });

  it('caps the promo discount', () => {
    const q = calculateQuote([{ basePrice: 5_000_000, optionDeltas: [], quantity: 1 }], 0, config, promo);
    expect(q.discount).toBe(200_000);
  });

  it('ignores a promo when the subtotal is below its minimum', () => {
    const q = calculateQuote([{ basePrice: 499_999, optionDeltas: [], quantity: 1 }], 0, config, promo);
    expect(q.discount).toBe(0);
    expect(q.promoCode).toBeNull();
  });

  it('can disable tax entirely', () => {
    const q = calculateQuote([{ basePrice: 100_000, optionDeltas: [], quantity: 1 }], 0, { ...config, taxBps: 0 });
    expect(q.tax).toBe(0);
  });
});

describe('validateSelection', () => {
  const groups: OptionGroupRule[] = [
    {
      id: 'g1',
      name: 'Protein',
      selectionType: 'single',
      required: true,
      minChoices: 1,
      maxChoices: 1,
      choices: [
        { id: 'chicken', name: 'Chicken', priceDelta: 0, available: true },
        { id: 'turkey', name: 'Turkey', priceDelta: 150_000, available: true },
      ],
    },
    {
      id: 'g2',
      name: 'Extras',
      selectionType: 'multiple',
      required: false,
      minChoices: 0,
      maxChoices: 2,
      choices: [
        { id: 'dodo', name: 'Dodo', priceDelta: 80_000, available: true },
        { id: 'egg', name: 'Egg', priceDelta: 40_000, available: false },
        { id: 'slaw', name: 'Coleslaw', priceDelta: 30_000, available: true },
      ],
    },
  ];

  it('accepts a valid selection and returns it in menu order with deltas', () => {
    const result = validateSelection(groups, ['slaw', 'turkey', 'dodo']);
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.selected.map((s) => s.choiceId)).toEqual(['turkey', 'dodo', 'slaw']);
      expect(result.selected.reduce((n, s) => n + s.priceDelta, 0)).toBe(260_000);
    }
  });

  it('requires a choice in a required group', () => {
    const result = validateSelection(groups, ['dodo']);
    expect(result).toEqual({ ok: false, problems: ['Choose an option for "Protein".'] });
  });

  it('rejects two choices in a single-choice group', () => {
    const result = validateSelection(groups, ['chicken', 'turkey']);
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.problems).toContain('Choose at most 1 option for "Protein".');
  });

  it('enforces a multiple-choice maximum', () => {
    const result = validateSelection(groups, ['chicken', 'dodo', 'slaw', 'egg']);
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.problems).toContain('Choose at most 2 options for "Extras".');
  });

  it('rejects unavailable, unknown and duplicated choices', () => {
    const result = validateSelection(groups, ['chicken', 'egg', 'ghost', 'chicken']);
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.problems).toEqual(
        expect.arrayContaining([
          'The same option was chosen more than once.',
          '"Egg" is currently unavailable.',
          'An option you chose no longer exists for this item.',
        ]),
      );
    }
  });

  it('accepts no options for an item without groups', () => {
    expect(validateSelection([], [])).toEqual({ ok: true, selected: [] });
  });
});
