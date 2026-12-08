import { Router } from 'express';
import { z } from 'zod';
import { notFound } from '../../lib/errors';
import { pageArgs, pageMeta, paginationSchema } from '../../lib/pagination';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';

const idParam = z.object({ id: z.string().min(1).max(40) });

export const notificationsRouter = Router();

notificationsRouter.get('/', async (req, res) => {
  const userId = req.auth!.user.id;
  const query = parse(paginationSchema, req.query);
  const [total, unread, rows] = await Promise.all([
    prisma.notification.count({ where: { userId } }),
    prisma.notification.count({ where: { userId, readAt: null } }),
    prisma.notification.findMany({
      where: { userId },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      ...pageArgs(query),
    }),
  ]);
  res.json({
    data: rows.map((n) => ({
      id: n.id,
      orderId: n.orderId,
      type: n.type,
      title: n.title,
      body: n.body,
      readAt: n.readAt,
      createdAt: n.createdAt,
    })),
    meta: { ...pageMeta(query, total), unread },
  });
});

notificationsRouter.post('/:id/read', async (req, res) => {
  const { id } = parse(idParam, req.params);
  const updated = await prisma.notification.updateMany({
    where: { id, userId: req.auth!.user.id, readAt: null },
    data: { readAt: new Date() },
  });
  if (updated.count === 0 && !(await prisma.notification.count({ where: { id, userId: req.auth!.user.id } }))) {
    throw notFound('Notification not found.');
  }
  res.status(204).end();
});

notificationsRouter.post('/read-all', async (req, res) => {
  await prisma.notification.updateMany({
    where: { userId: req.auth!.user.id, readAt: null },
    data: { readAt: new Date() },
  });
  res.status(204).end();
});
