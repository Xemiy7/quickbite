import type { Server as HttpServer } from 'node:http';
import { Server } from 'socket.io';
import { env } from '../config/env';
import { logger } from '../lib/logger';
import { resolveAccessToken } from '../modules/auth/tokens';
import { orderEvents, type OrderStatusEvent } from './events';

/**
 * Real-time order updates. Clients connect with `auth: { token: <access token> }` and are placed
 * in a private room for their account; they only ever receive events for their own orders.
 * The app also polls order details, so updates still arrive if the socket cannot connect.
 */
export function attachRealtime(httpServer: HttpServer) {
  const io = new Server(httpServer, {
    path: '/realtime',
    cors: { origin: env.CLIENT_ORIGIN },
    serveClient: false,
  });

  io.use(async (socket, next) => {
    const token: unknown = socket.handshake.auth?.token;
    if (typeof token !== 'string' || token.length < 20 || token.length > 200) return next(new Error('UNAUTHENTICATED'));
    const resolved = await resolveAccessToken(token).catch(() => null);
    if (!resolved || 'expired' in resolved) return next(new Error('UNAUTHENTICATED'));
    socket.data.userId = resolved.user.id;
    next();
  });

  io.on('connection', (socket) => {
    void socket.join(`user:${socket.data.userId as string}`);
  });

  const forward = (event: OrderStatusEvent) => {
    io.to(`user:${event.userId}`).emit('order:status', {
      orderId: event.orderId,
      reference: event.reference,
      status: event.status,
      at: event.at,
    });
  };
  orderEvents.on('order.status', forward);
  logger.info('Realtime order updates available at /realtime');

  return {
    io,
    close: async () => {
      orderEvents.off('order.status', forward);
      await io.close();
    },
  };
}
