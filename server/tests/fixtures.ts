import { prisma } from '../src/lib/prisma';

/**
 * A small, fully known catalogue for API tests (prices chosen so totals are easy to check):
 *  - "Test Kitchen" (open, delivery 1000.00, min order 2000.00)
 *      Jollof 4500.00 with required Protein (Chicken +0 / Turkey +1500) and optional Extras
 *      (Dodo +800, Egg +400 [unavailable]; max 2), Zobo 1200.00, Moi Moi 1200.00 (sold out)
 *  - "Other Grill" (open, delivery 1500.00): Burger 6500.00
 *  - "Closed Cafe" (closed): Cake 3000.00
 *  - Promo WELCOME10: 10% off, cap 2000.00, min subtotal 5000.00
 */
export async function createCatalogue() {
  const nigerian = await prisma.cuisine.create({ data: { slug: 'nigerian', name: 'Nigerian', sortOrder: 0 } });
  const grill = await prisma.cuisine.create({ data: { slug: 'grill', name: 'Grill', sortOrder: 1 } });
  const desserts = await prisma.cuisine.create({ data: { slug: 'desserts', name: 'Desserts', sortOrder: 2 } });

  const base = {
    description: 'Test restaurant',
    imageUrl: '/static/food/test.jpg',
    area: 'Yaba',
    etaMinMinutes: 30,
    etaMaxMinutes: 45,
  };
  const kitchen = await prisma.restaurant.create({
    data: {
      ...base,
      slug: 'test-kitchen',
      name: 'Test Kitchen',
      deliveryFee: '1000.00',
      minOrder: '2000.00',
      featured: true,
      sortOrder: 0,
      cuisines: { create: [{ cuisineId: nigerian.id }] },
    },
  });
  const grillR = await prisma.restaurant.create({
    data: {
      ...base,
      slug: 'other-grill',
      name: 'Other Grill',
      deliveryFee: '1500.00',
      sortOrder: 1,
      cuisines: { create: [{ cuisineId: grill.id }] },
    },
  });
  const closed = await prisma.restaurant.create({
    data: {
      ...base,
      slug: 'closed-cafe',
      name: 'Closed Cafe',
      deliveryFee: '1000.00',
      serviceStatus: 'closed',
      sortOrder: 2,
      cuisines: { create: [{ cuisineId: desserts.id }] },
    },
  });

  const mains = await prisma.menuCategory.create({ data: { restaurantId: kitchen.id, name: 'Mains', sortOrder: 0 } });
  const jollof = await prisma.menuItem.create({
    data: {
      restaurantId: kitchen.id,
      categoryId: mains.id,
      name: 'Jollof',
      description: 'Smoky jollof rice',
      imageUrl: '/static/food/jollof.jpg',
      price: '4500.00',
      popular: true,
      optionGroups: {
        create: [
          {
            name: 'Protein',
            selectionType: 'single',
            required: true,
            minChoices: 1,
            maxChoices: 1,
            sortOrder: 0,
            choices: {
              create: [
                { name: 'Chicken', priceDelta: '0.00', isDefault: true, sortOrder: 0 },
                { name: 'Turkey', priceDelta: '1500.00', sortOrder: 1 },
              ],
            },
          },
          {
            name: 'Extras',
            selectionType: 'multiple',
            required: false,
            minChoices: 0,
            maxChoices: 2,
            sortOrder: 1,
            choices: {
              create: [
                { name: 'Dodo', priceDelta: '800.00', sortOrder: 0 },
                { name: 'Egg', priceDelta: '400.00', available: false, sortOrder: 1 },
                { name: 'Coleslaw', priceDelta: '300.00', sortOrder: 2 },
              ],
            },
          },
        ],
      },
    },
    include: { optionGroups: { include: { choices: true } } },
  });
  const zobo = await prisma.menuItem.create({
    data: {
      restaurantId: kitchen.id,
      categoryId: mains.id,
      name: 'Zobo',
      description: 'Hibiscus drink 100% fresh',
      imageUrl: '/static/food/zobo.jpg',
      price: '1200.00',
      sortOrder: 1,
    },
  });
  const moimoi = await prisma.menuItem.create({
    data: {
      restaurantId: kitchen.id,
      categoryId: mains.id,
      name: 'Moi Moi',
      description: 'Bean pudding',
      imageUrl: '/static/food/moimoi.jpg',
      price: '1200.00',
      available: false,
      sortOrder: 2,
    },
  });

  const grillCat = await prisma.menuCategory.create({ data: { restaurantId: grillR.id, name: 'Burgers' } });
  const burger = await prisma.menuItem.create({
    data: {
      restaurantId: grillR.id,
      categoryId: grillCat.id,
      name: 'Burger',
      description: 'Smash burger',
      imageUrl: '/static/food/burger.jpg',
      price: '6500.00',
    },
  });
  const cafeCat = await prisma.menuCategory.create({ data: { restaurantId: closed.id, name: 'Cakes' } });
  const cake = await prisma.menuItem.create({
    data: {
      restaurantId: closed.id,
      categoryId: cafeCat.id,
      name: 'Cake',
      description: 'Chocolate cake',
      imageUrl: '/static/food/cake.jpg',
      price: '3000.00',
    },
  });

  await prisma.promoCode.create({
    data: {
      code: 'WELCOME10',
      description: '10% off',
      percentOffBps: 1000,
      maxDiscount: '2000.00',
      minSubtotal: '5000.00',
    },
  });

  const choice = (group: string, name: string) =>
    jollof.optionGroups.find((g) => g.name === group)!.choices.find((c) => c.name === name)!.id;

  return {
    kitchen,
    grill: grillR,
    closed,
    jollof,
    zobo,
    moimoi,
    burger,
    cake,
    choices: {
      chicken: choice('Protein', 'Chicken'),
      turkey: choice('Protein', 'Turkey'),
      dodo: choice('Extras', 'Dodo'),
      egg: choice('Extras', 'Egg'),
      coleslaw: choice('Extras', 'Coleslaw'),
    },
  };
}

export type Catalogue = Awaited<ReturnType<typeof createCatalogue>>;
