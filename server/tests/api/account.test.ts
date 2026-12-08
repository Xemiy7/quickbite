import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createCatalogue, type Catalogue } from '../fixtures';
import { newCustomer, resetDb, type Session } from '../helpers';

const address = {
  label: 'Home',
  recipient: 'Ada Customer',
  phone: '+234 800 000 0001',
  addressLine: '12 Palmgrove Close',
  city: 'Lagos',
  instructions: 'Blue gate',
};

describe('addresses', () => {
  let alice: Session;
  let bob: Session;
  beforeEach(async () => {
    await resetDb();
    alice = await newCustomer('alice@example.com');
    bob = await newCustomer('bob@example.com');
  });

  it('creates addresses, making the first one the default', async () => {
    const first = await alice.post('/addresses', address);
    expect(first.status).toBe(201);
    expect(first.body.data).toMatchObject({ ...address, isDefault: true });
    const second = await alice.post('/addresses', { ...address, label: 'Work', instructions: '' });
    expect(second.body.data).toMatchObject({ label: 'Work', isDefault: false, instructions: null });

    const list = await alice.get('/addresses');
    expect(list.body.data.map((a: { label: string }) => a.label)).toEqual(['Home', 'Work']);
  });

  it('keeps exactly one default when another is chosen and after deleting the default', async () => {
    const home = (await alice.post('/addresses', address)).body.data;
    const work = (await alice.post('/addresses', { ...address, label: 'Work' })).body.data;
    await alice.patch(`/addresses/${work.id}`, { isDefault: true });
    let list = (await alice.get('/addresses')).body.data;
    expect(list.filter((a: { isDefault: boolean }) => a.isDefault).map((a: { id: string }) => a.id)).toEqual([work.id]);

    expect((await alice.del(`/addresses/${work.id}`)).status).toBe(204);
    list = (await alice.get('/addresses')).body.data;
    expect(list).toEqual([expect.objectContaining({ id: home.id, isDefault: true })]);
  });

  it('validates address fields', async () => {
    const res = await alice.post('/addresses', { ...address, phone: 'call me', addressLine: 'x', city: '' });
    expect(res.status).toBe(400);
    expect(Object.keys(res.body.error.fieldErrors)).toEqual(expect.arrayContaining(['phone', 'addressLine', 'city']));
  });

  it("does not let a customer read, change or delete another customer's address", async () => {
    const mine = (await alice.post('/addresses', address)).body.data;
    expect((await bob.get('/addresses')).body.data).toEqual([]);
    expect((await bob.patch(`/addresses/${mine.id}`, { label: 'Hacked' })).status).toBe(404);
    expect((await bob.del(`/addresses/${mine.id}`)).status).toBe(404);
    expect((await alice.get('/addresses')).body.data[0].label).toBe('Home');
  });
});

describe('favourites', () => {
  let cat: Catalogue;
  let alice: Session;
  let bob: Session;
  beforeAll(async () => {
    await resetDb();
    cat = await createCatalogue();
    alice = await newCustomer('alice@example.com');
    bob = await newCustomer('bob@example.com');
  });

  it('saves restaurants and dishes idempotently and lists them newest first', async () => {
    const r = await alice.post('/favourites', { targetType: 'restaurant', targetId: cat.kitchen.id });
    expect(r.status).toBe(201);
    const again = await alice.post('/favourites', { targetType: 'restaurant', targetId: cat.kitchen.id });
    expect(again.status).toBe(200);
    await alice.post('/favourites', { targetType: 'menu_item', targetId: cat.jollof.id });

    const list = await alice.get('/favourites');
    expect(list.body.data.restaurants.map((x: { name: string }) => x.name)).toEqual(['Test Kitchen']);
    expect(list.body.data.dishes.map((x: { name: string }) => x.name)).toEqual(['Jollof']);
    const ids = await alice.get('/favourites/ids');
    expect(ids.body.data).toHaveLength(2);
  });

  it('rejects unknown targets and keeps favourites private', async () => {
    expect((await alice.post('/favourites', { targetType: 'restaurant', targetId: 'nope' })).status).toBe(404);
    expect((await alice.post('/favourites', { targetType: 'user', targetId: cat.kitchen.id })).status).toBe(400);
    expect((await bob.get('/favourites')).body.data).toEqual({ restaurants: [], dishes: [] });
    // Bob deleting "his" favourite with Alice's target does not touch Alice's.
    await bob.del(`/favourites/restaurant/${cat.kitchen.id}`);
    expect((await alice.get('/favourites')).body.data.restaurants).toHaveLength(1);
  });

  it('removes a favourite', async () => {
    expect((await alice.del(`/favourites/menu_item/${cat.jollof.id}`)).status).toBe(204);
    expect((await alice.get('/favourites')).body.data.dishes).toEqual([]);
  });
});
