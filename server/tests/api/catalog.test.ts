import request from 'supertest';
import { beforeAll, describe, expect, it } from 'vitest';
import { createCatalogue, type Catalogue } from '../fixtures';
import { API, app, newCustomer, resetDb } from '../helpers';

const get = (url: string) => request(app).get(`${API}${url}`);

describe('catalogue', () => {
  let cat: Catalogue;
  beforeAll(async () => {
    await resetDb();
    cat = await createCatalogue();
  });

  it('serves public pricing configuration', async () => {
    const res = await get('/config');
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({
      currency: 'NGN',
      serviceFeeBps: 500,
      serviceFeeCap: '1000.00',
      taxBps: 750,
      paymentProvider: 'demo',
      cartLimits: { maxLineQuantity: 20, maxCartItems: 50 },
    });
  });

  it('lists cuisines that have active restaurants', async () => {
    const res = await get('/cuisines');
    expect(res.body.data.map((c: { slug: string }) => c.slug)).toEqual(['nigerian', 'grill', 'desserts']);
  });

  it('builds the home feed with featured restaurants, popular dishes and the active offer', async () => {
    const res = await get('/home');
    expect(res.status).toBe(200);
    const { featuredRestaurants, popularDishes, offer, recentlyOrdered } = res.body.data;
    expect(featuredRestaurants.map((r: { name: string }) => r.name)).toEqual(['Test Kitchen']);
    expect(popularDishes.map((d: { name: string }) => d.name)).toEqual(['Jollof']);
    expect(popularDishes[0]).toMatchObject({ price: '4500.00', hasOptions: true, restaurantName: 'Test Kitchen' });
    expect(offer).toMatchObject({ code: 'WELCOME10', percentOff: 10, maxDiscount: '2000.00' });
    expect(recentlyOrdered).toEqual([]);
  });

  it('lists restaurants, open ones first, with pagination metadata', async () => {
    const res = await get('/restaurants?pageSize=2');
    expect(res.status).toBe(200);
    expect(res.body.meta).toEqual({ page: 1, pageSize: 2, total: 3, totalPages: 2 });
    expect(res.body.data[0]).toMatchObject({
      name: 'Test Kitchen',
      deliveryFee: '1000.00',
      minOrder: '2000.00',
      etaMinutes: { min: 30, max: 45 },
      isOrderable: true,
      cuisines: [{ slug: 'nigerian', name: 'Nigerian' }],
    });
    const page2 = await get('/restaurants?pageSize=2&page=2');
    expect(page2.body.data.map((r: { name: string }) => r.name)).toEqual(['Closed Cafe']);
    expect(page2.body.data[0]).toMatchObject({ serviceStatus: 'closed', isOrderable: false });
  });

  it('filters restaurants by cuisine and text', async () => {
    const byCuisine = await get('/restaurants?cuisine=grill');
    expect(byCuisine.body.data.map((r: { name: string }) => r.name)).toEqual(['Other Grill']);
    const byText = await get('/restaurants?q=kitchen');
    expect(byText.body.data.map((r: { name: string }) => r.name)).toEqual(['Test Kitchen']);
    expect((await get('/restaurants?cuisine=NOT VALID')).status).toBe(400);
    expect((await get('/restaurants?pageSize=500')).status).toBe(400);
  });

  it('returns a restaurant with its menu grouped by category (by id or slug)', async () => {
    const res = await get(`/restaurants/${cat.kitchen.id}`);
    expect(res.status).toBe(200);
    expect(res.body.data.categories).toHaveLength(1);
    const items = res.body.data.categories[0].items;
    expect(items.map((i: { name: string }) => i.name)).toEqual(['Jollof', 'Zobo', 'Moi Moi']);
    expect(items[2]).toMatchObject({ available: false });
    expect((await get('/restaurants/test-kitchen')).body.data.id).toBe(cat.kitchen.id);
    expect((await get('/restaurants/does-not-exist')).status).toBe(404);
  });

  it('returns a dish with its option groups and orderability', async () => {
    const res = await get(`/menu-items/${cat.jollof.id}`);
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ name: 'Jollof', price: '4500.00', orderable: true });
    const [protein, extras] = res.body.data.optionGroups;
    expect(protein).toMatchObject({
      name: 'Protein',
      selectionType: 'single',
      required: true,
      minChoices: 1,
      maxChoices: 1,
    });
    expect(protein.choices.map((c: { name: string; priceDelta: string }) => [c.name, c.priceDelta])).toEqual([
      ['Chicken', '0.00'],
      ['Turkey', '1500.00'],
    ]);
    expect(extras).toMatchObject({ selectionType: 'multiple', maxChoices: 2 });
    expect(extras.choices.find((c: { name: string }) => c.name === 'Egg').available).toBe(false);

    const closed = await get(`/menu-items/${cat.cake.id}`);
    expect(closed.body.data.orderable).toBe(false);
    expect((await get(`/menu-items/nope`)).status).toBe(404);
  });

  it('searches restaurants and dishes', async () => {
    const res = await get('/search?q=jollof');
    expect(res.status).toBe(200);
    expect(res.body.data.dishes.map((d: { name: string }) => d.name)).toEqual(['Jollof']);
    expect(res.body.data.restaurants).toEqual([]);
    expect(res.body.meta.total).toBe(1);

    const byCuisine = await get('/search?q=grill');
    expect(byCuisine.body.data.restaurants.map((r: { name: string }) => r.name)).toEqual(['Other Grill']);
  });

  it('treats search input literally and handles empty results', async () => {
    const pct = await get(`/search?q=${encodeURIComponent('100%')}`);
    expect(pct.status).toBe(200);
    expect(pct.body.data.dishes.map((d: { name: string }) => d.name)).toEqual(['Zobo']);
    const wildcard = await get(`/search?q=${encodeURIComponent('%')}`);
    expect(wildcard.body.data.dishes.map((d: { name: string }) => d.name)).toEqual(['Zobo']);
    const none = await get('/search?q=sushi');
    expect(none.body.data).toMatchObject({ restaurants: [], dishes: [] });
    expect(none.body.meta.total).toBe(0);
    expect((await get('/search?q=')).status).toBe(400);
  });

  it('includes recently ordered dishes for a signed-in customer only', async () => {
    const s = await newCustomer('recent@example.com');
    const anon = await get('/home');
    const signedIn = await s.get('/home');
    expect(anon.body.data.recentlyOrdered).toEqual([]);
    expect(signedIn.body.data.recentlyOrdered).toEqual([]); // no orders yet; filled in by orders tests
  });

  it('answers unknown routes with a JSON 404', async () => {
    const res = await get('/nope');
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('NOT_FOUND');
  });
});
