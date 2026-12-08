import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { prisma } from '../../src/lib/prisma';
import { demoProvider } from '../../src/modules/payments/provider';
import { createCatalogue, type Catalogue } from '../fixtures';
import { addAddress, API, app, newCustomer, resetDb, type Session } from '../helpers';

describe('payments', () => {
  let cat: Catalogue;
  let alice: Session;
  let bob: Session;
  let addressId: string;

  beforeAll(async () => {
    await resetDb();
    cat = await createCatalogue();
    alice = await newCustomer('alice@example.com');
    bob = await newCustomer('bob@example.com');
    addressId = await addAddress(alice);
  });
  beforeEach(async () => {
    await prisma.paymentEvent.deleteMany();
    await prisma.demoTransaction.deleteMany();
    await prisma.notification.deleteMany();
    await prisma.order.deleteMany();
  });

  /** Places a 2x Zobo + Jollof (Chicken) order: 2400 + 4500 = 6900; total 6900 + 1000 + 345 + 517.50 = 8762.50 */
  async function placeOrder() {
    await alice.put('/cart', {
      restaurantId: cat.kitchen.id,
      items: [
        { menuItemId: cat.zobo.id, quantity: 2 },
        { menuItemId: cat.jollof.id, quantity: 1, choiceIds: [cat.choices.chicken] },
      ],
    });
    const res = await alice.post('/orders', { idempotencyKey: randomUUID(), addressId, expectedTotal: '8762.50' });
    expect(res.status).toBe(201);
    return res.body.data as { id: string; reference: string };
  }

  async function initPayment(orderId: string) {
    const res = await alice.post('/payments/initialize', { orderId });
    expect([200, 201]).toContain(res.status);
    return res.body.data as { reference: string; amount: string; simulated: boolean };
  }

  const signedWebhook = (event: object, signature?: string) => {
    const raw = JSON.stringify(event);
    return request(app)
      .post(`${API}/webhooks/payment`)
      .set('Content-Type', 'application/json')
      .set('x-quickbite-signature', signature ?? demoProvider.sign(raw))
      .send(raw);
  };

  it('initialises a clearly simulated payment and reuses it on repeated taps', async () => {
    const order = await placeOrder();
    const first = await alice.post('/payments/initialize', { orderId: order.id });
    expect(first.status).toBe(201);
    expect(first.body.data).toMatchObject({
      provider: 'demo',
      simulated: true,
      status: 'initialized',
      amount: '8762.50',
    });
    expect(first.body.data.reference).toMatch(/^QBPAY_[a-f0-9]{20}$/);
    const second = await alice.post('/payments/initialize', { orderId: order.id });
    expect(second.status).toBe(200);
    expect(second.body.data.reference).toBe(first.body.data.reference);
    expect(await prisma.payment.count()).toBe(1);
  });

  it('does not confirm an order until the payment is verified', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    const pending = await alice.get(`/payments/${payment.reference}/verify`);
    expect(pending.body.data).toMatchObject({ status: 'pending', orderStatus: 'pending_payment' });
  });

  it('confirms the order after a successful simulated payment, with history and a notification', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    const done = await alice.post(`/payments/demo/${payment.reference}/complete`, { outcome: 'success' });
    expect(done.status).toBe(202);

    const verify = await alice.get(`/payments/${payment.reference}/verify`);
    expect(verify.body.data).toMatchObject({
      status: 'succeeded',
      orderStatus: 'confirmed',
      orderReference: order.reference,
    });

    const detail = (await alice.get(`/orders/${order.id}`)).body.data;
    expect(detail.history.at(-1)).toMatchObject({
      from: 'pending_payment',
      to: 'confirmed',
      actor: 'payment_provider',
    });
    expect(detail.payment).toMatchObject({ status: 'succeeded', amount: '8762.50' });
    expect(detail.payment.verifiedAt).toBeTruthy();
    expect(detail).toMatchObject({ canPay: false, canCancel: false });

    const notes = await alice.get('/notifications');
    expect(notes.body.data.map((n: { title: string }) => n.title)).toEqual(['Order confirmed']);
    expect(notes.body.meta.unread).toBe(1);

    // A paid order cannot be cancelled by the customer, nor paid again.
    expect((await alice.post(`/orders/${order.id}/cancel`)).status).toBe(409);
    const again = await alice.post('/payments/initialize', { orderId: order.id });
    expect(again.body.error.code).toBe('PAYMENT_NOT_ALLOWED');
  });

  it('moves to payment_failed on a declined payment and allows a retry', async () => {
    const order = await placeOrder();
    const first = await initPayment(order.id);
    await alice.post(`/payments/demo/${first.reference}/complete`, { outcome: 'failed' });
    const failed = await alice.get(`/payments/${first.reference}/verify`);
    expect(failed.body.data).toMatchObject({ status: 'failed', orderStatus: 'payment_failed' });
    expect(failed.body.data.failureReason).toBe('Payment was declined.');

    const retry = await initPayment(order.id);
    expect(retry.reference).not.toBe(first.reference);
    expect((await alice.get(`/orders/${order.id}`)).body.data.status).toBe('pending_payment');
    await alice.post(`/payments/demo/${retry.reference}/complete`, { outcome: 'success' });
    const ok = await alice.get(`/payments/${retry.reference}/verify`);
    expect(ok.body.data.orderStatus).toBe('confirmed');

    const history = (await alice.get(`/orders/${order.id}`)).body.data.history.map((h: { to: string }) => h.to);
    expect(history).toEqual(['pending_payment', 'payment_failed', 'pending_payment', 'confirmed']);
  });

  it('treats a cancelled payment as not paid', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    await alice.post(`/payments/demo/${payment.reference}/complete`, { outcome: 'cancelled' });
    const res = await alice.get(`/payments/${payment.reference}/verify`);
    expect(res.body.data).toMatchObject({ status: 'cancelled', orderStatus: 'payment_failed' });
  });

  it('rejects webhooks with a missing or wrong signature', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    const event = {
      id: 'evt_forged',
      type: 'charge.success',
      data: { reference: payment.reference, amount: '8762.50', currency: 'NGN' },
    };
    const unsigned = await request(app)
      .post(`${API}/webhooks/payment`)
      .set('Content-Type', 'application/json')
      .send(JSON.stringify(event));
    expect(unsigned.status).toBe(401);
    const forged = await signedWebhook(event, 'a'.repeat(128));
    expect(forged.status).toBe(401);
    expect(forged.body.error.code).toBe('INVALID_SIGNATURE');
    expect((await alice.get(`/orders/${order.id}`)).body.data.status).toBe('pending_payment');
  });

  it('processes a replayed webhook only once', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    await demoProvider.settle(payment.reference, 'success');
    const event = {
      id: 'evt_replay_1',
      type: 'charge.success',
      data: { reference: payment.reference, amount: '8762.50', currency: 'NGN' },
    };
    const first = await signedWebhook(event);
    const replay = await signedWebhook(event);
    expect(first.body.data).toEqual({ received: true, duplicate: false });
    expect(replay.body.data).toEqual({ received: true, duplicate: true });

    const history = await prisma.orderStatusHistory.count({ where: { orderId: order.id, toStatus: 'confirmed' } });
    expect(history).toBe(1);
    expect(await prisma.notification.count({ where: { orderId: order.id } })).toBe(1);
  });

  it('records a success with the wrong amount as a failed payment', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    const event = {
      id: 'evt_short',
      type: 'charge.success',
      data: { reference: payment.reference, amount: '100.00', currency: 'NGN' },
    };
    expect((await signedWebhook(event)).status).toBe(200);
    const detail = (await alice.get(`/orders/${order.id}`)).body.data;
    expect(detail.status).toBe('payment_failed');
    expect(detail.payment.failureReason).toMatch(/did not match/);
  });

  it('rejects malformed webhook bodies after the signature check', async () => {
    const res = await signedWebhook({ id: 'evt_bad', type: 'charge.refund', data: {} });
    expect(res.status).toBe(400);
  });

  it('keeps payments private: another customer cannot pay, verify or complete them', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    expect((await bob.post('/payments/initialize', { orderId: order.id })).status).toBe(404);
    expect((await bob.get(`/payments/${payment.reference}/verify`)).status).toBe(404);
    expect((await bob.post(`/payments/demo/${payment.reference}/complete`, { outcome: 'success' })).status).toBe(404);
    expect((await alice.get(`/orders/${order.id}`)).body.data.status).toBe('pending_payment');
  });

  it('flags a payment that succeeds after the order was cancelled for refund', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    await alice.post(`/orders/${order.id}/cancel`);
    await alice.post(`/payments/demo/${payment.reference}/complete`, { outcome: 'success' });
    const detail = (await alice.get(`/orders/${order.id}`)).body.data;
    expect(detail.status).toBe('cancelled');
    expect(detail.payment.failureReason).toMatch(/refund required/);
  });

  it('marks notifications as read', async () => {
    const order = await placeOrder();
    const payment = await initPayment(order.id);
    await alice.post(`/payments/demo/${payment.reference}/complete`, { outcome: 'success' });
    const [note] = (await alice.get('/notifications')).body.data;
    expect((await bob.post(`/notifications/${note.id}/read`)).status).toBe(404);
    expect((await alice.post(`/notifications/${note.id}/read`)).status).toBe(204);
    expect((await alice.get('/notifications')).body.meta.unread).toBe(0);
  });
});
