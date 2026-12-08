import { createServer } from 'node:http';
import { createApp } from './app';
import { env } from './config/env';
import { logger } from './lib/logger';
import { prisma } from './lib/prisma';
import { attachRealtime } from './realtime/socket';
import { startDemoSimulator } from './services/demoSimulator';

const httpServer = createServer(createApp());
const realtime = attachRealtime(httpServer);
const stopSimulator = env.DEMO_ORDER_SIMULATOR ? startDemoSimulator() : () => undefined;

httpServer.listen(env.PORT, () => {
  logger.info({ port: env.PORT, env: env.NODE_ENV }, `QuickBite API listening on http://localhost:${env.PORT}/api/v1`);
});

/** Stops accepting connections, lets in-flight requests finish, then closes the database pool. */
let shuttingDown = false;
function shutdown(signal: string) {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info({ signal }, 'Shutting down gracefully');
  stopSimulator();
  const force = setTimeout(() => {
    logger.error('Forced shutdown after timeout');
    process.exit(1);
  }, 10_000);
  force.unref();
  void realtime.close().finally(() => {
    httpServer.close(async (err) => {
      await prisma.$disconnect().catch(() => undefined);
      if (err && (err as NodeJS.ErrnoException).code !== 'ERR_SERVER_NOT_RUNNING') {
        logger.error({ err }, 'Error while closing the HTTP server');
        process.exit(1);
      }
      process.exit(0);
    });
  });
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
process.on('unhandledRejection', (reason) => {
  logger.error({ err: reason }, 'Unhandled promise rejection');
});
