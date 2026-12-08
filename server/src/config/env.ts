import { z } from 'zod';

/**
 * Environment configuration, validated once at startup. The process refuses to boot with a
 * malformed configuration instead of failing later in a request.
 */
const booleanFromString = z.enum(['true', 'false', '1', '0']).transform((v) => v === 'true' || v === '1');
const moneyString = z.string().regex(/^\d{1,8}(\.\d{1,2})?$/, 'must be an amount such as 1000.00');

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().min(1).max(65535).default(4100),
  DATABASE_URL: z
    .string()
    .min(1, 'DATABASE_URL is required')
    .refine((v) => v.startsWith('mysql://'), 'DATABASE_URL must be a mysql:// connection string'),
  CLIENT_ORIGIN: z
    .string()
    .default('http://localhost:5180')
    .transform((v) =>
      v
        .split(',')
        .map((o) => o.trim().replace(/\/$/, ''))
        .filter(Boolean),
    ),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
  TRUST_PROXY: z.coerce.number().int().min(0).max(10).default(0),

  ACCESS_TOKEN_TTL_MINUTES: z.coerce.number().int().min(1).max(1440).default(30),
  REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().min(1).max(180).default(30),
  AUTH_RATE_LIMIT_MAX: z.coerce.number().int().min(1).default(20),

  CURRENCY: z
    .string()
    .regex(/^[A-Z]{3}$/)
    .default('NGN'),
  SERVICE_FEE_BPS: z.coerce.number().int().min(0).max(5000).default(500),
  SERVICE_FEE_CAP: moneyString.default('1000.00'),
  TAX_BPS: z.coerce.number().int().min(0).max(5000).default(750),

  PAYMENT_PROVIDER: z.enum(['demo']).default('demo'),
  DEMO_WEBHOOK_SECRET: z.string().min(32, 'DEMO_WEBHOOK_SECRET must be at least 32 characters'),

  DEMO_ORDER_SIMULATOR: booleanFromString.default('true'),
  DEMO_STAGE_SECONDS: z.coerce.number().int().min(1).max(3600).default(20),
});

export type Env = z.output<typeof envSchema>;

function loadEnv(): Env {
  const parsed = envSchema.safeParse(process.env);
  if (!parsed.success) {
    const issues = parsed.error.issues.map((i) => `  - ${i.path.join('.')}: ${i.message}`).join('\n');
    // Printed before the logger exists; contains field names only, never values.
    console.error(`Invalid environment configuration:\n${issues}`);
    process.exit(1);
  }
  return parsed.data;
}

export const env = loadEnv();

export const isProduction = env.NODE_ENV === 'production';
export const isTest = env.NODE_ENV === 'test';
