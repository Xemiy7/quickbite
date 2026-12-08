import { env } from '../config/env';
import { AppError } from '../lib/errors';
import { logger } from '../lib/logger';
import { prisma } from '../lib/prisma';
import { transitionOrder } from '../modules/orders/orderStatus.service';
import { nextProgressStatus, PROGRESS_PATH } from '../modules/orders/stateMachine';
import { orderEvents } from '../realtime/events';

const SIMULATED_STATUSES = PROGRESS_PATH.filter((s) => s !== 'delivered');
export const SIMULATOR_NOTE = 'Demo restaurant simulator';

/**
 * DEMO ONLY. QuickBite has no restaurant or courier app yet, so this advances paid orders one
 * stage at a time once each stage has lasted DEMO_STAGE_SECONDS. Every step goes through the
 * normal state machine and is recorded with actor "restaurant" and a note naming the simulator,
 * so the history never pretends a real kitchen or driver was involved.
 * Driven by database state (not in-memory timers), so it resumes correctly after a restart.
 */
export async function advanceDemoOrders(now = new Date(), stageSeconds = env.DEMO_STAGE_SECONDS): Promise<number> {
  const due = await prisma.order.findMany({
    where: {
      status: { in: SIMULATED_STATUSES },
      statusChangedAt: { lte: new Date(now.getTime() - stageSeconds * 1000) },
    },
    select: { id: true, status: true },
    orderBy: { statusChangedAt: 'asc' },
    take: 50,
  });
  let advanced = 0;
  for (const order of due) {
    const next = nextProgressStatus(order.status);
    if (!next) continue;
    try {
      const event = await prisma.$transaction((tx) =>
        transitionOrder(tx, order.id, next, 'restaurant', SIMULATOR_NOTE),
      );
      orderEvents.publish([event]);
      advanced++;
    } catch (err) {
      // Another writer moved the order first; it will be picked up on the next tick if still due.
      if (!(err instanceof AppError)) throw err;
    }
  }
  return advanced;
}

export function startDemoSimulator(intervalMs = 3000): () => void {
  let running = false;
  const timer = setInterval(() => {
    if (running) return;
    running = true;
    advanceDemoOrders()
      .catch((err) => logger.error({ err }, 'Demo simulator tick failed'))
      .finally(() => {
        running = false;
      });
  }, intervalMs);
  timer.unref();
  logger.info({ stageSeconds: env.DEMO_STAGE_SECONDS }, 'Demo order simulator running');
  return () => clearInterval(timer);
}
