import { Router } from 'express';
import { z } from 'zod';
import { notFound } from '../../lib/errors';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';
import { menuItemSummaryDto, RESTAURANT_CARD_INCLUDE, restaurantCardDto } from '../catalog/catalog.dto';

const targetSchema = z.object({
  targetType: z.enum(['restaurant', 'menu_item']),
  targetId: z.string().trim().min(1).max(30),
});

export const favouritesRouter = Router();

/** Saved restaurants and dishes that are still listed, newest first. */
favouritesRouter.get('/', async (req, res) => {
  const favourites = await prisma.favourite.findMany({
    where: { userId: req.auth!.user.id },
    orderBy: { createdAt: 'desc' },
  });
  const restaurantIds = favourites.filter((f) => f.targetType === 'restaurant').map((f) => f.targetId);
  const itemIds = favourites.filter((f) => f.targetType === 'menu_item').map((f) => f.targetId);
  const [restaurants, items] = await Promise.all([
    prisma.restaurant.findMany({
      where: { id: { in: restaurantIds }, active: true },
      include: RESTAURANT_CARD_INCLUDE,
    }),
    prisma.menuItem.findMany({
      where: { id: { in: itemIds }, restaurant: { active: true }, category: { active: true } },
      include: { optionGroups: { select: { id: true } }, restaurant: { select: { name: true } } },
    }),
  ]);
  const restaurantById = new Map(restaurants.map((r) => [r.id, r]));
  const itemById = new Map(items.map((i) => [i.id, i]));

  res.json({
    data: {
      restaurants: restaurantIds.flatMap((id) => {
        const r = restaurantById.get(id);
        return r ? [restaurantCardDto(r)] : [];
      }),
      dishes: itemIds.flatMap((id) => {
        const i = itemById.get(id);
        return i ? [{ ...menuItemSummaryDto(i), restaurantName: i.restaurant.name }] : [];
      }),
    },
  });
});

/** Just the saved ids, for heart states across the app. */
favouritesRouter.get('/ids', async (req, res) => {
  const favourites = await prisma.favourite.findMany({
    where: { userId: req.auth!.user.id },
    select: { targetType: true, targetId: true },
  });
  res.json({ data: favourites });
});

/** Idempotent: saving an already-saved target returns 200 with the existing record. */
favouritesRouter.post('/', async (req, res) => {
  const userId = req.auth!.user.id;
  const input = parse(targetSchema, req.body);
  const exists =
    input.targetType === 'restaurant'
      ? await prisma.restaurant.count({ where: { id: input.targetId, active: true } })
      : await prisma.menuItem.count({ where: { id: input.targetId, restaurant: { active: true } } });
  if (!exists) throw notFound('That restaurant or dish is not available.');

  const key = { userId_targetType_targetId: { userId, ...input } };
  const existing = await prisma.favourite.findUnique({ where: key });
  if (existing) {
    res.json({ data: { targetType: existing.targetType, targetId: existing.targetId } });
    return;
  }
  const created = await prisma.favourite.upsert({ where: key, update: {}, create: { userId, ...input } });
  res.status(201).json({ data: { targetType: created.targetType, targetId: created.targetId } });
});

/** DELETE /favourites/:targetType/:targetId - removes the user's own favourite (idempotent). */
favouritesRouter.delete('/:targetType/:targetId', async (req, res) => {
  const input = parse(targetSchema, req.params);
  await prisma.favourite.deleteMany({ where: { userId: req.auth!.user.id, ...input } });
  res.status(204).end();
});
