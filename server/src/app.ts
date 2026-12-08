import cors from 'cors';
import express, { Router } from 'express';
import helmet from 'helmet';
import { randomUUID } from 'node:crypto';
import type { IncomingMessage, ServerResponse } from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pinoHttp } from 'pino-http';
import { env } from './config/env';
import { logger } from './lib/logger';
import { prisma } from './lib/prisma';
import { authenticate } from './middleware/auth';
import { errorHandler, notFoundHandler } from './middleware/errorHandler';
import { apiLimiter } from './middleware/rateLimit';
import { addressesRouter } from './modules/addresses/addresses.routes';
import { authRouter } from './modules/auth/auth.routes';
import { cartRouter, quoteRouter } from './modules/cart/cart.routes';
import { catalogRouter } from './modules/catalog/catalog.routes';
import { favouritesRouter } from './modules/favourites/favourites.routes';
import { notificationsRouter } from './modules/notifications/notifications.routes';
import { ordersRouter } from './modules/orders/orders.routes';
import { paymentsRouter, webhooksRouter } from './modules/payments/payments.routes';

const VERSION = process.env.npm_package_version ?? '0.1.0';
const startedAt = Date.now();
const here = path.dirname(fileURLToPath(import.meta.url));
/** Seed food photography, served with long-lived caching. */
export const STATIC_DIR = path.resolve(here, '..', 'public');

export function createApp() {
  const app = express();

  app.disable('x-powered-by');
  app.set('trust proxy', env.TRUST_PROXY);

  app.use(
    pinoHttp<IncomingMessage, ServerResponse, never>({
      logger,
      genReqId: (_req, res) => {
        const id = randomUUID();
        res.setHeader('X-Request-Id', id);
        return id;
      },
      // Bodies are never logged; the Authorization header is redacted by the logger configuration.
      serializers: {
        req: (req: { id: string; method: string; url: string }) => ({ id: req.id, method: req.method, url: req.url }),
      },
      customLogLevel: (_req, res, err) =>
        err || res.statusCode >= 500 ? 'error' : res.statusCode >= 400 ? 'warn' : 'info',
      autoLogging: { ignore: (req) => req.url?.startsWith('/static/') ?? false },
    }),
  );
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(
    cors({
      // Native apps send no Origin; browsers (Flutter web) must be on the allow-list.
      origin: (origin, cb) => cb(null, !origin || env.CLIENT_ORIGIN.includes(origin)),
      allowedHeaders: ['Content-Type', 'Authorization'],
      exposedHeaders: ['X-Request-Id'],
      maxAge: 600,
    }),
  );

  app.use('/static', express.static(STATIC_DIR, { maxAge: '30d', immutable: true }));

  const api = Router();
  // Webhooks need the raw body for signature checks, so they are mounted before the JSON parser.
  api.use('/webhooks', webhooksRouter);
  api.use(express.json({ limit: '100kb' }));
  api.use(apiLimiter);

  api.get('/health', async (_req, res) => {
    let database: 'up' | 'down' = 'up';
    try {
      await prisma.$queryRaw`SELECT 1`;
    } catch {
      database = 'down';
    }
    res.status(database === 'up' ? 200 : 503).json({
      data: {
        status: database === 'up' ? 'ok' : 'degraded',
        database,
        uptimeSeconds: Math.round((Date.now() - startedAt) / 1000),
        version: VERSION,
        timestamp: new Date().toISOString(),
      },
    });
  });

  api.use('/auth', authRouter);
  api.use('/', catalogRouter);
  api.use('/favourites', authenticate, favouritesRouter);
  api.use('/addresses', authenticate, addressesRouter);
  api.use('/cart/quote', quoteRouter);
  api.use('/cart', authenticate, cartRouter);
  api.use('/orders', authenticate, ordersRouter);
  api.use('/payments', paymentsRouter);
  api.use('/notifications', authenticate, notificationsRouter);
  api.use(notFoundHandler);

  app.use('/api/v1', api);
  app.use(notFoundHandler);
  app.use(errorHandler);
  return app;
}
