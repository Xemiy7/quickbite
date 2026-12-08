import { pino } from 'pino';
import { env, isTest } from '../config/env';

/**
 * Structured logger. Secrets are redacted at the source: authorization headers, tokens
 * and any password-like fields never reach the log output.
 */
export const logger = pino({
  level: isTest ? 'silent' : env.LOG_LEVEL,
  base: { service: 'quickbite-api' },
  redact: {
    paths: ['req.headers.authorization', '*.password', '*.passwordHash', '*.token', '*.accessToken', '*.refreshToken'],
    censor: '[REDACTED]',
  },
  // ISO timestamps are easier to correlate across services than epoch millis.
  timestamp: pino.stdTimeFunctions.isoTime,
});
