import { randomUUID } from 'node:crypto';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { prisma } from '../../src/lib/prisma';
import { createCatalogue, type Catalogue } from '../fixtures';
import { addAddress, newCustomer, resetDb, type Session } from '../helpers';

describe('orders', () => {
  let cat: Catalogue;
  let alice: Session;
  let bob: Session;
  let aliceAddress: string;
  let bobAddress: string;

  beforeAll(async () => {
    await resetDb();
    cat = await createCatalogue();
    alice = await newCustomer('alice@example.com');
    bob = await newCustomer('bob@example.com');
    aliceAddress = await addAddress(alice);
    bobAddress = await addAddress(bob);
  });
  beforeEach(async () => {
    await prisma.order.deleteMany();
    await prisma.cart.deleteMany();
    await prisma.menuItem.updateMany({ data: { available: true } });
    await prisma.menuItem.update({ where: { id: cat.moimoi.id }, data: { available: false } });
    await prisma.menuItem.update({ where: { id: cat.jollof.id }, data: { price: '4500.00' } });
  });

  /** Jollof (Turkey) x2 = 12000 + Zobo 1200 = 13200; total 13200 + 1000 + 660 + 990 = 15850 */
  async function fillCart(s: Session = alice, promoCode?: string) {
    const res = await s.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [
        { menuItemId: cat.jollof.id, quantity: 2, choiceIds: [cat.choices.turkey], note: 'No pepper please' },
        { menuItemId: cat.zobo.id, quantity: 1 },
      ],
      promoCode,
    });
    return res.body.data;
  }

  const order = (s: Session, extra: object = {}) =>
    s.post('/orders', { idempotencyKey: randomUUID(), addressId: aliceAddress, expectedTotal: '15850.00', ...extra });

  it('creates a pending order from the cart with server-priced snapshots and empties the cart', async () => {
    const cart = await fillCart();
    expect(cart.quote.total).toBe('15850.00');

    const res = await order(alice, { deliveryInstructions: 'Leave with security' });
    expect(res.status).toBe(201);
    const o = res.body.data;
    expect(o.reference).toMatch(/^QB-[A-HJ-NP-Z2-9]{6}$/);
    expect(o).toMatchObject({ status: 'pending_payment', canPay: true, canCancel: true, itemCount: 3 });
    expect(o.totals).toEqual({
      currency: 'NGN',
      subtotal: '13200.00',
      deliveryFee: '1000.00',
      serviceFee: '660.00',
      discount: '0.00',
      tax: '990.00',
      total: '15850.00',
      promoCode: null,
    });
    expect(o.items[0]).toMatchObject({
      name: 'Jollof',
      quantity: 2,
      unitPrice: '6000.00',
      lineTotal: '12000.00',
      note: 'No pepper please',
      options: [{ group: 'Protein', choice: 'Turkey', priceDelta: '1500.00' }],
    });
    expect(o.address).toMatchObject({ recipient: 'Test Customer', city: 'Lagos' });
    expect(o.deliveryInstructions).toBe('Leave with security');
    expect(o.history).toEqual([expect.objectContaining({ from: null, to: 'pending_payment', actor: 'customer' })]);

    expect((await alice.get('/cart')).body.data.items).toEqual([]);
  });

  it('snapshots survive later menu edits', async () => {
    await fillCart();
    const created = (await order(alice)).body.data;
    await prisma.menuItem.update({ where: { id: cat.jollof.id }, data: { price: '9999.00', name: 'Renamed' } });
    const fetched = (await alice.get(`/orders/${created.id}`)).body.data;
    expect(fetched.items[0]).toMatchObject({ name: 'Jollof', unitPrice: '6000.00' });
    await prisma.menuItem.update({ where: { id: cat.jollof.id }, data: { name: 'Jollof' } });
  });

  it('returns the original order for a repeated idempotency key instead of creating another', async () => {
    await fillCart();
    const key = randomUUID();
    const first = await order(alice, { idempotencyKey: key });
    const second = await order(alice, { idempotencyKey: key });
    expect(first.status).toBe(201);
    expect(second.status).toBe(200);
    expect(second.body.data.id).toBe(first.body.data.id);
    expect(await prisma.order.count()).toBe(1);
  });

  it('creates only one order when duplicate submissions race', async () => {
    await fillCart();
    const key = randomUUID();
    const results = await Promise.all([1, 2, 3].map(() => order(alice, { idempotencyKey: key })));
    const ids = new Set(results.filter((r) => r.status < 300).map((r) => r.body.data.id));
    expect(ids.size).toBe(1);
    expect(await prisma.order.count()).toBe(1);
  });

  it('refuses an empty cart', async () => {
    const res = await order(alice);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('CART_EMPTY');
  });

  it('refuses when an item became unavailable and returns the refreshed cart', async () => {
    await fillCart();
    await prisma.menuItem.update({ where: { id: cat.zobo.id }, data: { available: false } });
    const res = await order(alice);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('ITEM_UNAVAILABLE');
    expect(res.body.error.details.cart.items[1].issues).toEqual(['Zobo is sold out right now.']);
    expect(await prisma.order.count()).toBe(0);
  });

  it('refuses when prices changed since the customer reviewed the total', async () => {
    await fillCart();
    await prisma.menuItem.update({ where: { id: cat.jollof.id }, data: { price: '4600.00' } });
    const res = await order(alice);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('PRICE_CHANGED');
    expect(res.body.error.details.cart.quote.total).not.toBe('15850.00');
    expect(await prisma.order.count()).toBe(0);

    // Confirming the new total succeeds.
    const retry = await order(alice, { expectedTotal: res.body.error.details.cart.quote.total });
    expect(retry.status).toBe(201);
  });

  it('applies a promo code at checkout and rejects one that does not qualify', async () => {
    await fillCart(alice, 'WELCOME10');
    // discount 1320 -> 11880; service 594; VAT 891; total 11880 + 1000 + 594 + 891 = 14365
    const ok = await order(alice, { promoCode: 'WELCOME10', expectedTotal: '14365.00' });
    expect(ok.status).toBe(201);
    expect(ok.body.data.totals).toMatchObject({ discount: '1320.00', promoCode: 'WELCOME10' });

    await fillCart();
    const bad = await order(alice, { promoCode: 'FAKE', expectedTotal: '15850.00' });
    expect(bad.status).toBe(409);
    expect(bad.body.error.code).toBe('PROMO_INVALID');
  });

  it('refuses a closed restaurant and an unmet minimum order', async () => {
    await alice.put('/cart', { restaurantId: cat.closed.id, items: [{ menuItemId: cat.cake.id, quantity: 1 }] });
    const closed = await order(alice, { expectedTotal: '0.00' });
    expect(closed.body.error.code).toBe('RESTAURANT_UNAVAILABLE');

    await alice.put('/cart', { restaurantId: cat.kitchen.id, items: [{ menuItemId: cat.zobo.id, quantity: 1 }] });
    const small = await order(alice, { expectedTotal: '0.00' });
    expect(small.body.error.code).toBe('MIN_ORDER_NOT_MET');
  });

  it("rejects using another customer's address", async () => {
    await fillCart();
    const res = await order(alice, { addressId: bobAddress });
    expect(res.status).toBe(404);
    expect(await prisma.order.count()).toBe(0);
  });

  it('validates the request body', async () => {
    const res = await alice.post('/orders', { idempotencyKey: 'short', addressId: '', expectedTotal: '12' });
    expect(res.status).toBe(400);
    expect(Object.keys(res.body.error.fieldErrors)).toEqual(
      expect.arrayContaining(['idempotencyKey', 'addressId', 'expectedTotal']),
    );
  });

  it('lists only the customer’s own orders and hides others behind 404', async () => {
    await fillCart();
    const mine = (await order(alice)).body.data;
    const list = await alice.get('/orders');
    expect(list.body.data.map((o: { id: string }) => o.id)).toEqual([mine.id]);
    expect(list.body.data[0]).toMatchObject({ isActive: true, itemSummary: '2× Jollof, 1× Zobo' });
    expect(list.body.meta.total).toBe(1);

    expect((await bob.get('/orders')).body.data).toEqual([]);
    expect((await bob.get(`/orders/${mine.id}`)).status).toBe(404);
    expect((await bob.post(`/orders/${mine.id}/cancel`)).status).toBe(404);
    expect((await bob.post(`/orders/${mine.id}/reorder`)).status).toBe(404);
  });

  it('filters active and past orders', async () => {
    await fillCart();
    const o = (await order(alice)).body.data;
    expect((await alice.get('/orders?scope=active')).body.data).toHaveLength(1);
    expect((await alice.get('/orders?scope=past')).body.data).toHaveLength(0);
    await alice.post(`/orders/${o.id}/cancel`);
    expect((await alice.get('/orders?scope=active')).body.data).toHaveLength(0);
    expect((await alice.get('/orders?scope=past')).body.data).toHaveLength(1);
  });

  it('lets the customer cancel an unpaid order, once', async () => {
    await fillCart();
    const o = (await order(alice)).body.data;
    const res = await alice.post(`/orders/${o.id}/cancel`);
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ status: 'cancelled', canCancel: false, canPay: false });
    expect(res.body.data.history.at(-1)).toMatchObject({ from: 'pending_payment', to: 'cancelled', actor: 'customer' });
    const again = await alice.post(`/orders/${o.id}/cancel`);
    expect(again.status).toBe(409);
    expect(again.body.error.code).toBe('INVALID_TRANSITION');
  });

  it('reorders available items into the cart and reports what was skipped', async () => {
    await fillCart();
    const o = (await order(alice)).body.data;
    await prisma.menuItem.update({ where: { id: cat.zobo.id }, data: { available: false } });

    const res = await alice.post(`/orders/${o.id}/reorder`);
    expect(res.status).toBe(200);
    expect(res.body.data.skipped).toEqual(['Zobo']);
    expect(res.body.data.cart.items).toEqual([
      expect.objectContaining({ name: 'Jollof', quantity: 2, choiceIds: [cat.choices.turkey] }),
    ]);
    expect((await alice.get('/cart')).body.data.items).toHaveLength(1);
  });

  it('shows recently ordered dishes on the home feed once an order is paid', async () => {
    await fillCart();
    const o = (await order(alice)).body.data;
    await prisma.order.update({ where: { id: o.id }, data: { status: 'delivered' } });
    const home = await alice.get('/home');
    expect(home.body.data.recentlyOrdered.map((d: { name: string }) => d.name)).toEqual(['Jollof', 'Zobo']);
  });
});
