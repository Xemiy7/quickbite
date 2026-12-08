import { defineConfig } from 'vitest/config';

/**
 * API tests run against a dedicated MySQL database (TEST_DATABASE_URL) brought up to date by the
 * global setup. Files run sequentially because they share that database.
 */
export default defineConfig({
  test: {
    environment: 'node',
    include: ['tests/**/*.test.ts'],
    globalSetup: ['tests/globalSetup.ts'],
    fileParallelism: false,
    hookTimeout: 120_000,
    testTimeout: 30_000,
    env: {
      NODE_ENV: 'test',
      DATABASE_URL: process.env.TEST_DATABASE_URL ?? '',
      CLIENT_ORIGIN: 'http://localhost:5180',
      AUTH_RATE_LIMIT_MAX: '10000',
      LOG_LEVEL: 'silent',
      CURRENCY: 'NGN',
      SERVICE_FEE_BPS: '500',
      SERVICE_FEE_CAP: '1000.00',
      TAX_BPS: '750',
      PAYMENT_PROVIDER: 'demo',
      DEMO_WEBHOOK_SECRET: process.env.DEMO_WEBHOOK_SECRET ?? 'test-webhook-secret-that-is-long-enough-0123456789',
      DEMO_ORDER_SIMULATOR: 'false',
      ACCESS_TOKEN_TTL_MINUTES: '30',
      REFRESH_TOKEN_TTL_DAYS: '30',
    },
  },
});
