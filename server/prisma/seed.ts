/**
 * Loads the fictional demo catalogue and a demo customer.
 * Re-running replaces the catalogue AND removes all orders and carts (development only).
 * Usage: npm run db:seed (needs SEED_DEMO_PASSWORD in .env).
 */
import { PrismaClient } from '@prisma/client';
import { hashPassword } from '../src/lib/password';
import { CUISINES, DEMO_CUSTOMER, PROMO, RESTAURANTS } from './seedData';

const prisma = new PrismaClient();

async function main() {
  if (process.env.NODE_ENV === 'production') throw new Error('Refusing to seed demo data in production.');
  const password = process.env.SEED_DEMO_PASSWORD;
  if (!password || password.length < 10) throw new Error('Set SEED_DEMO_PASSWORD (10+ characters) in .env first.');

  console.log('Clearing orders, carts and catalogue...');
  await prisma.$transaction([
    prisma.paymentEvent.deleteMany(),
    prisma.demoTransaction.deleteMany(),
    prisma.notification.deleteMany(),
    prisma.order.deleteMany(),
    prisma.cart.deleteMany(),
    prisma.favourite.deleteMany(),
    prisma.restaurant.deleteMany(),
    prisma.cuisine.deleteMany(),
    prisma.promoCode.deleteMany(),
  ]);

  const cuisineIds = new Map<string, string>();
  for (const [i, c] of CUISINES.entries()) {
    const row = await prisma.cuisine.create({ data: { ...c, sortOrder: i } });
    cuisineIds.set(c.slug, row.id);
  }

  let itemCount = 0;
  for (const [ri, r] of RESTAURANTS.entries()) {
    const restaurant = await prisma.restaurant.create({
      data: {
        slug: r.slug,
        name: r.name,
        description: r.description,
        imageUrl: r.image,
        area: r.area,
        deliveryFee: r.deliveryFee,
        minOrder: r.minOrder,
        etaMinMinutes: r.eta[0],
        etaMaxMinutes: r.eta[1],
        serviceStatus: r.status ?? 'open',
        featured: r.featured ?? false,
        sortOrder: ri,
        cuisines: { create: r.cuisines.map((slug) => ({ cuisineId: cuisineIds.get(slug)! })) },
      },
    });
    for (const [ci, category] of r.categories.entries()) {
      const cat = await prisma.menuCategory.create({
        data: { restaurantId: restaurant.id, name: category.name, sortOrder: ci },
      });
      for (const [ii, item] of category.items.entries()) {
        itemCount++;
        await prisma.menuItem.create({
          data: {
            restaurantId: restaurant.id,
            categoryId: cat.id,
            name: item.name,
            description: item.description,
            imageUrl: item.image,
            price: item.price,
            popular: item.popular ?? false,
            available: item.available ?? true,
            sortOrder: ii,
            optionGroups: {
              create: (item.groups ?? []).map((g, gi) => ({
                name: g.name,
                selectionType: g.type,
                required: g.required ?? false,
                minChoices: g.min ?? (g.required ? 1 : 0),
                maxChoices: g.type === 'single' ? 1 : (g.max ?? g.choices.length),
                sortOrder: gi,
                choices: {
                  create: g.choices.map((c, chi) => ({
                    name: c.name,
                    priceDelta: c.delta ?? '0.00',
                    isDefault: c.isDefault ?? false,
                    available: c.available ?? true,
                    sortOrder: chi,
                  })),
                },
              })),
            },
          },
        });
      }
    }
  }

  await prisma.promoCode.create({ data: PROMO });

  const passwordHash = await hashPassword(password);
  const user = await prisma.user.upsert({
    where: { email: DEMO_CUSTOMER.email },
    update: { passwordHash, name: DEMO_CUSTOMER.name, phone: DEMO_CUSTOMER.phone },
    create: { email: DEMO_CUSTOMER.email, name: DEMO_CUSTOMER.name, phone: DEMO_CUSTOMER.phone, passwordHash },
  });
  await prisma.address.deleteMany({ where: { userId: user.id } });
  await prisma.address.createMany({ data: DEMO_CUSTOMER.addresses.map((a) => ({ ...a, userId: user.id })) });

  console.log(
    `Seeded ${RESTAURANTS.length} restaurants, ${itemCount} dishes, promo ${PROMO.code} and demo customer ${DEMO_CUSTOMER.email}.`,
  );
}

main()
  .catch((err) => {
    console.error(err);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
