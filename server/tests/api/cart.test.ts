import request from 'supertest';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { prisma } from '../../src/lib/prisma';
import { createCatalogue, type Catalogue } from '../fixtures';
import { API, app, newCustomer, resetDb, type Session } from '../helpers';

describe('cart', () => {
  let cat: Catalogue;
  let alice: Session;
  let bob: Session;

  beforeAll(async () => {
    await resetDb();
    cat = await createCatalogue();
    alice = await newCustomer('alice@example.com');
    bob = await newCustomer('bob@example.com');
  });
  beforeEach(async () => {
    await prisma.cart.deleteMany();
    await prisma.menuItem.updateMany({ where: { id: cat.jollof.id }, data: { price: '4500.00', available: true } });
  });

  const jollofLine = (choiceIds: string[], quantity = 1) => ({ menuItemId: cat.jollof.id, quantity, choiceIds });

  it('starts empty', async () => {
    const res = await alice.get('/cart');
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ restaurant: null, items: [], itemCount: 0, checkoutReady: false });
    expect(res.body.data.quote.total).toBe('0.00');
  });

  it('syncs a cart and prices it on the server, including option deltas, fees and VAT', async () => {
    const res = await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [jollofLine([cat.choices.turkey, cat.choices.dodo], 2), { menuItemId: cat.zobo.id, quantity: 1 }],
    });
    expect(res.status).toBe(200);
    const cart = res.body.data;
    // Jollof 4500 + Turkey 1500 + Dodo 800 = 6800 x 2 = 13600; Zobo 1200 -> subtotal 14800
    expect(cart.items[0]).toMatchObject({ unitPrice: '6800.00', lineTotal: '13600.00', issues: [] });
    expect(cart.items[0].options).toEqual([
      { group: 'Protein', choice: 'Turkey', priceDelta: '1500.00' },
      { group: 'Extras', choice: 'Dodo', priceDelta: '800.00' },
    ]);
    // service 5% of 14800 = 740 (under cap); VAT 7.5% = 1110; delivery 1000
    expect(cart.quote).toEqual({
      currency: 'NGN',
      subtotal: '14800.00',
      deliveryFee: '1000.00',
      serviceFee: '740.00',
      discount: '0.00',
      tax: '1110.00',
      total: '17650.00',
      promoCode: null,
    });
    expect(cart).toMatchObject({ itemCount: 3, checkoutReady: true, issues: [] });
    expect(cart.restaurant.name).toBe('Test Kitchen');

    // Persisted: a fresh GET (e.g. after an app restart) returns the same cart.
    const again = await alice.get('/cart');
    expect(again.body.data.quote.total).toBe('17650.00');
  });

  it('ignores any price the client sends and reflects menu price changes', async () => {
    await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [{ ...jollofLine([cat.choices.chicken]), price: '1.00', unitPrice: '1.00' }],
    });
    await prisma.menuItem.update({ where: { id: cat.jollof.id }, data: { price: '5000.00' } });
    const res = await alice.get('/cart');
    expect(res.body.data.items[0].unitPrice).toBe('5000.00');
  });

  it('flags sold-out items and invalid options instead of pricing them', async () => {
    const res = await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [
        { menuItemId: cat.moimoi.id, quantity: 1 },
        jollofLine([]), // missing required Protein
        jollofLine([cat.choices.chicken, cat.choices.egg]), // Egg unavailable
        { menuItemId: cat.zobo.id, quantity: 2 },
      ],
    });
    const cart = res.body.data;
    expect(cart.items[0].issues).toEqual(['Moi Moi is sold out right now.']);
    expect(cart.items[1].issues).toEqual(['Choose an option for "Protein".']);
    expect(cart.items[2].issues).toEqual(['"Egg" is currently unavailable.']);
    expect(cart.items[3].issues).toEqual([]);
    expect(cart.quote.subtotal).toBe('2400.00'); // only the valid Zobo line
    expect(cart.checkoutReady).toBe(false);
  });

  it('applies, rejects and explains promo codes', async () => {
    const body = { restaurantId: cat.kitchen.id, items: [jollofLine([cat.choices.chicken], 2)] }; // 9000
    const applied = await alice.put('/cart', { ...body, promoCode: 'welcome10' });
    expect(applied.body.data.promo).toMatchObject({ code: 'WELCOME10', status: 'applied' });
    expect(applied.body.data.quote).toMatchObject({ discount: '900.00', promoCode: 'WELCOME10' });

    const invalid = await alice.get('/cart?promoCode=NOPE');
    expect(invalid.body.data.promo).toMatchObject({ status: 'invalid' });
    expect(invalid.body.data.quote.discount).toBe('0.00');

    await alice.put('/cart', { restaurantId: cat.kitchen.id, items: [{ menuItemId: cat.zobo.id, quantity: 2 }] });
    const below = await alice.get('/cart?promoCode=WELCOME10');
    expect(below.body.data.promo).toMatchObject({ status: 'below_minimum' });
  });

  it('enforces a single restaurant per cart', async () => {
    const res = await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [jollofLine([cat.choices.chicken]), { menuItemId: cat.burger.id, quantity: 1 }],
    });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('CART_RESTAURANT_MISMATCH');

    // Replacing the cart with items from another restaurant is an explicit, allowed action.
    const replaced = await alice.put('/cart', {
      restaurantId: cat.grill.id,
      items: [{ menuItemId: cat.burger.id, quantity: 1 }],
    });
    expect(replaced.status).toBe(200);
    expect(replaced.body.data.restaurant.name).toBe('Other Grill');
  });

  it('rejects zero, negative, fractional and excessive quantities', async () => {
    for (const quantity of [0, -1, 1.5, 21]) {
      const res = await alice.put('/cart', {
        restaurantId: cat.kitchen.id,
        items: [{ menuItemId: cat.zobo.id, quantity }],
      });
      expect(res.status, `quantity ${quantity}`).toBe(400);
    }
    const tooMany = await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [1, 2, 3].map(() => ({ menuItemId: cat.zobo.id, quantity: 20 })),
    });
    expect(tooMany.status).toBe(400);
  });

  it('reports a closed restaurant and an unmet minimum order', async () => {
    const closed = await alice.put('/cart', {
      restaurantId: cat.closed.id,
      items: [{ menuItemId: cat.cake.id, quantity: 1 }],
    });
    expect(closed.body.data.issues.map((i: { code: string }) => i.code)).toContain('RESTAURANT_UNAVAILABLE');
    expect(closed.body.data.checkoutReady).toBe(false);

    const small = await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [{ menuItemId: cat.zobo.id, quantity: 1 }],
    });
    expect(small.body.data.issues).toEqual([
      { code: 'MIN_ORDER_NOT_MET', message: 'Test Kitchen has a minimum order of NGN 2000.00.' },
    ]);
  });

  it('keeps carts private to their owner and can be cleared', async () => {
    await alice.put('/cart', { restaurantId: cat.kitchen.id, items: [{ menuItemId: cat.zobo.id, quantity: 3 }] });
    expect((await bob.get('/cart')).body.data.items).toEqual([]);
    expect((await alice.del('/cart')).status).toBe(204);
    expect((await alice.get('/cart')).body.data.items).toEqual([]);
  });

  it('quotes a guest cart without signing in or saving anything', async () => {
    const res = await request(app)
      .post(`${API}/cart/quote`)
      .send({ restaurantId: cat.kitchen.id, items: [jollofLine([cat.choices.turkey], 2)], promoCode: 'WELCOME10' });
    expect(res.status).toBe(200);
    // 6000 x 2 = 12000; discount 1200 -> 10800; service 540; VAT 810; delivery 1000
    expect(res.body.data.quote).toMatchObject({ subtotal: '12000.00', discount: '1200.00', total: '13150.00' });
    expect(await prisma.cart.count()).toBe(0);

    const mismatch = await request(app)
      .post(`${API}/cart/quote`)
      .send({ restaurantId: cat.kitchen.id, items: [{ menuItemId: cat.burger.id, quantity: 1 }] });
    expect(mismatch.status).toBe(409);
  });
});
