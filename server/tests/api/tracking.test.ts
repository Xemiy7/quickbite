import { randomUUID } from 'node:crypto';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { io as connect, type Socket } from 'socket.io-client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { prisma } from '../../src/lib/prisma';
import { attachRealtime } from '../../src/realtime/socket';
import { advanceDemoOrders, SIMULATOR_NOTE } from '../../src/services/demoSimulator';
import { createCatalogue, type Catalogue } from '../fixtures';
import { addAddress, app, newCustomer, resetDb, type Session } from '../helpers';

describe('order tracking', () => {
  let cat: Catalogue;
  let alice: Session;
  let bob: Session;
  let addressId: string;
  let server: Server;
  let realtime: ReturnType<typeof attachRealtime>;
  let url: string;

  beforeAll(async () => {
    await resetDb();
    cat = await createCatalogue();
    alice = await newCustomer('alice@example.com');
    bob = await newCustomer('bob@example.com');
    addressId = await addAddress(alice);
    server = createServer(app);
    realtime = attachRealtime(server);
    await new Promise<void>((resolve) => server.listen(0, resolve));
    url = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  });
  afterAll(async () => {
    await realtime.close();
    await new Promise((resolve) => server.close(resolve));
  });

  async function paidOrder() {
    await alice.put('/cart', { restaurantId: cat.kitchen.id, items: [{ menuItemId: cat.zobo.id, quantity: 2 }] });
    // 2400 + 1000 + 120 + 180 = 3700
    const order = (await alice.post('/orders', { idempotencyKey: randomUUID(), addressId, expectedTotal: '3700.00' }))
      .body.data;
    const payment = (await alice.post('/payments/initialize', { orderId: order.id })).body.data;
    await alice.post(`/payments/demo/${payment.reference}/complete`, { outcome: 'success' });
    return order as { id: string; reference: string };
  }

  function socketFor(token: string): Promise<Socket> {
    return new Promise((resolve, reject) => {
      const socket = connect(url, {
        path: '/realtime',
        auth: { token },
        transports: ['websocket'],
        reconnection: false,
      });
      socket.on('connect', () => resolve(socket));
      socket.on('connect_error', (err) => reject(err));
    });
  }

  it('advances a paid order through every stage, one per tick, with honest history', async () => {
    const order = await paidOrder();
    const stages: string[] = [];
    for (let i = 0; i < 6; i++) {
      // Pretend each stage has lasted long enough.
      await prisma.order.update({ where: { id: order.id }, data: { statusChangedAt: new Date(Date.now() - 60_000) } });
      await advanceDemoOrders(new Date(), 30);
      stages.push((await prisma.order.findUniqueOrThrow({ where: { id: order.id } })).status);
    }
    expect(stages).toEqual(['accepted', 'preparing', 'ready_for_pickup', 'out_for_delivery', 'delivered', 'delivered']);

    const detail = (await alice.get(`/orders/${order.id}`)).body.data;
    const simulated = detail.history.filter((h: { actor: string }) => h.actor === 'restaurant');
    expect(simulated).toHaveLength(5);
    expect(simulated.every((h: { note: string }) => h.note === SIMULATOR_NOTE)).toBe(true);
    expect(detail.isActive).toBe(false);

    const titles = (await alice.get('/notifications')).body.data.map((n: { title: string }) => n.title);
    expect(titles).toEqual(['Delivered', 'On the way', 'Being prepared', 'Order confirmed']);
  });

  it('does not advance orders before the stage time has passed, or unpaid orders at all', async () => {
    const paid = await paidOrder();
    expect(await advanceDemoOrders(new Date(), 30)).toBe(0);
    await alice.put('/cart', { restaurantId: cat.kitchen.id, items: [{ menuItemId: cat.zobo.id, quantity: 2 }] });
    const unpaid = (await alice.post('/orders', { idempotencyKey: randomUUID(), addressId, expectedTotal: '3700.00' }))
      .body.data;
    await prisma.order.updateMany({ data: { statusChangedAt: new Date(Date.now() - 60_000) } });
    await advanceDemoOrders(new Date(), 30);
    expect((await prisma.order.findUniqueOrThrow({ where: { id: paid.id } })).status).toBe('accepted');
    expect((await prisma.order.findUniqueOrThrow({ where: { id: unpaid.id } })).status).toBe('pending_payment');
  });

  it('rejects realtime connections without a valid token', async () => {
    await expect(socketFor('not-a-valid-token-at-all-000')).rejects.toThrow('UNAUTHENTICATED');
  });

  it("pushes status changes to the order's owner only", async () => {
    const aliceSocket = await socketFor(alice.token);
    const bobSocket = await socketFor(bob.token);
    const aliceEvents: Array<{ status: string; reference: string }> = [];
    const bobEvents: unknown[] = [];
    aliceSocket.on('order:status', (e) => aliceEvents.push(e));
    bobSocket.on('order:status', (e) => bobEvents.push(e));

    try {
      const order = await paidOrder();
      await prisma.order.update({ where: { id: order.id }, data: { statusChangedAt: new Date(Date.now() - 60_000) } });
      await advanceDemoOrders(new Date(), 30);
      await expect.poll(() => aliceEvents.map((e) => e.status), { timeout: 3000 }).toEqual(['confirmed', 'accepted']);
      expect(aliceEvents[0]?.reference).toBe(order.reference);
      expect(bobEvents).toEqual([]);
    } finally {
      aliceSocket.close();
      bobSocket.close();
    }
  });
});
