import type { Prisma } from '@prisma/client';
import { Router } from 'express';
import { z } from 'zod';
import { env } from '../../config/env';
import { notFound } from '../../lib/errors';
import { fromMinor, toMinor } from '../../lib/money';
import { likeLiteral, pageArgs, pageMeta, paginationSchema } from '../../lib/pagination';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';
import { optionalAuth } from '../../middleware/auth';
import { searchLimiter } from '../../middleware/rateLimit';
import { CART_LIMITS } from '../pricing/pricing';
import {
  isOrderable,
  menuItemSummaryDto,
  optionGroupsDto,
  RESTAURANT_CARD_INCLUDE,
  restaurantCardDto,
} from './catalog.dto';

const idParam = z.object({ id: z.string().trim().min(1).max(40) });
const searchText = z.string().trim().min(1, 'Enter something to search for.').max(60);

const restaurantsQuery = paginationSchema.extend({
  cuisine: z
    .string()
    .trim()
    .regex(/^[a-z0-9-]{1,40}$/)
    .optional(),
  q: searchText.optional(),
  featured: z.enum(['true', 'false']).optional(),
});

const activeRestaurant = { active: true } satisfies Prisma.RestaurantWhereInput;
const visibleItem = {
  restaurant: activeRestaurant,
  category: { active: true },
} satisfies Prisma.MenuItemWhereInput;

export const catalogRouter = Router();

/** Public pricing and limits so the app can explain fees without hard-coding them. */
catalogRouter.get('/config', (_req, res) => {
  res.json({
    data: {
      currency: env.CURRENCY,
      serviceFeeBps: env.SERVICE_FEE_BPS,
      serviceFeeCap: fromMinor(toMinor(env.SERVICE_FEE_CAP)),
      taxBps: env.TAX_BPS,
      cartLimits: CART_LIMITS,
      paymentProvider: env.PAYMENT_PROVIDER,
      demoOrderSimulator: env.DEMO_ORDER_SIMULATOR,
    },
  });
});

catalogRouter.get('/cuisines', async (_req, res) => {
  const cuisines = await prisma.cuisine.findMany({
    where: { restaurants: { some: { restaurant: activeRestaurant } } },
    orderBy: { sortOrder: 'asc' },
  });
  res.json({ data: cuisines.map((c) => ({ id: c.id, slug: c.slug, name: c.name })) });
});

/** Everything the Discover screen needs in one round trip. */
catalogRouter.get('/home', optionalAuth, async (req, res) => {
  const [cuisines, featured, popular, promo] = await Promise.all([
    prisma.cuisine.findMany({
      where: { restaurants: { some: { restaurant: activeRestaurant } } },
      orderBy: { sortOrder: 'asc' },
    }),
    prisma.restaurant.findMany({
      where: { ...activeRestaurant, featured: true },
      include: RESTAURANT_CARD_INCLUDE,
      orderBy: { sortOrder: 'asc' },
      take: 6,
    }),
    prisma.menuItem.findMany({
      where: { ...visibleItem, popular: true, available: true },
      include: { optionGroups: { select: { id: true } }, restaurant: { select: { name: true } } },
      orderBy: [{ restaurant: { sortOrder: 'asc' } }, { sortOrder: 'asc' }],
      take: 10,
    }),
    prisma.promoCode.findFirst({
      where: { active: true, OR: [{ expiresAt: null }, { expiresAt: { gt: new Date() } }] },
      orderBy: { code: 'asc' },
    }),
  ]);

  const recentlyOrdered: Array<ReturnType<typeof menuItemSummaryDto> & { restaurantName: string }> = [];
  if (req.auth) {
    const lines = await prisma.orderItem.findMany({
      where: {
        order: { userId: req.auth.user.id, status: { notIn: ['pending_payment', 'payment_failed', 'cancelled'] } },
        menuItem: { ...visibleItem, available: true },
      },
      include: {
        menuItem: { include: { optionGroups: { select: { id: true } }, restaurant: { select: { name: true } } } },
      },
      orderBy: { order: { createdAt: 'desc' } },
      take: 30,
    });
    const seen = new Set<string>();
    for (const line of lines) {
      if (!line.menuItem || seen.has(line.menuItem.id)) continue;
      seen.add(line.menuItem.id);
      recentlyOrdered.push({ ...menuItemSummaryDto(line.menuItem), restaurantName: line.menuItem.restaurant.name });
      if (recentlyOrdered.length === 6) break;
    }
  }

  res.json({
    data: {
      cuisines: cuisines.map((c) => ({ id: c.id, slug: c.slug, name: c.name })),
      featuredRestaurants: featured.map(restaurantCardDto),
      popularDishes: popular.map((item) => ({ ...menuItemSummaryDto(item), restaurantName: item.restaurant.name })),
      recentlyOrdered,
      offer: promo
        ? {
            code: promo.code,
            description: promo.description,
            percentOff: promo.percentOffBps / 100,
            maxDiscount: fromMinor(toMinor(promo.maxDiscount)),
            minSubtotal: fromMinor(toMinor(promo.minSubtotal)),
          }
        : null,
    },
  });
});

catalogRouter.get('/restaurants', async (req, res) => {
  const query = parse(restaurantsQuery, req.query);
  const where: Prisma.RestaurantWhereInput = {
    ...activeRestaurant,
    ...(query.cuisine && { cuisines: { some: { cuisine: { slug: query.cuisine } } } }),
    ...(query.featured && { featured: query.featured === 'true' }),
    ...(query.q && {
      OR: [
        { name: { contains: likeLiteral(query.q) } },
        { cuisines: { some: { cuisine: { name: { contains: likeLiteral(query.q) } } } } },
      ],
    }),
  };
  const [total, rows] = await Promise.all([
    prisma.restaurant.count({ where }),
    prisma.restaurant.findMany({
      where,
      include: RESTAURANT_CARD_INCLUDE,
      // Restaurants taking orders first, then the configured editorial order.
      orderBy: [{ serviceStatus: 'asc' }, { sortOrder: 'asc' }, { name: 'asc' }],
      ...pageArgs(query),
    }),
  ]);
  res.json({ data: rows.map(restaurantCardDto), meta: pageMeta(query, total) });
});

catalogRouter.get('/restaurants/:id', async (req, res) => {
  const { id } = parse(idParam, req.params);
  const restaurant = await prisma.restaurant.findFirst({
    where: { ...activeRestaurant, OR: [{ id }, { slug: id }] },
    include: {
      ...RESTAURANT_CARD_INCLUDE,
      categories: {
        where: { active: true },
        orderBy: { sortOrder: 'asc' },
        include: {
          items: { orderBy: { sortOrder: 'asc' }, include: { optionGroups: { select: { id: true } } } },
        },
      },
    },
  });
  if (!restaurant) throw notFound('This restaurant is not available.');
  res.json({
    data: {
      ...restaurantCardDto(restaurant),
      categories: restaurant.categories
        .filter((c) => c.items.length > 0)
        .map((c) => ({ id: c.id, name: c.name, items: c.items.map(menuItemSummaryDto) })),
    },
  });
});

catalogRouter.get('/menu-items/:id', async (req, res) => {
  const { id } = parse(idParam, req.params);
  const item = await prisma.menuItem.findFirst({
    where: { id, ...visibleItem },
    include: {
      optionGroups: { include: { choices: true } },
      restaurant: { include: RESTAURANT_CARD_INCLUDE },
    },
  });
  if (!item) throw notFound('This dish is not available.');
  res.json({
    data: {
      ...menuItemSummaryDto(item),
      // An item can only be added when both it and its restaurant are taking orders.
      orderable: item.available && isOrderable(item.restaurant),
      optionGroups: optionGroupsDto(item.optionGroups),
      restaurant: restaurantCardDto(item.restaurant),
    },
  });
});

const searchQuery = paginationSchema.extend({ q: searchText });

/** Restaurants (top matches) plus a paginated list of matching dishes. */
catalogRouter.get('/search', searchLimiter, async (req, res) => {
  const query = parse(searchQuery, req.query);
  const dishWhere: Prisma.MenuItemWhereInput = {
    ...visibleItem,
    OR: [{ name: { contains: likeLiteral(query.q) } }, { description: { contains: likeLiteral(query.q) } }],
  };
  const [restaurants, total, dishes] = await Promise.all([
    query.page === 1
      ? prisma.restaurant.findMany({
          where: {
            ...activeRestaurant,
            OR: [
              { name: { contains: likeLiteral(query.q) } },
              { cuisines: { some: { cuisine: { name: { contains: likeLiteral(query.q) } } } } },
            ],
          },
          include: RESTAURANT_CARD_INCLUDE,
          orderBy: [{ serviceStatus: 'asc' }, { sortOrder: 'asc' }],
          take: 5,
        })
      : Promise.resolve([]),
    prisma.menuItem.count({ where: dishWhere }),
    prisma.menuItem.findMany({
      where: dishWhere,
      include: { optionGroups: { select: { id: true } }, restaurant: { select: { name: true } } },
      orderBy: [{ available: 'desc' }, { popular: 'desc' }, { name: 'asc' }],
      ...pageArgs(query),
    }),
  ]);
  res.json({
    data: {
      query: query.q,
      restaurants: restaurants.map(restaurantCardDto),
      dishes: dishes.map((d) => ({ ...menuItemSummaryDto(d), restaurantName: d.restaurant.name })),
    },
    meta: pageMeta(query, total),
  });
});
