import { rateLimit } from 'express-rate-limit';
import { env, isTest } from '../config/env';
import { AppError } from '../lib/errors';

function limiter(windowMinutes: number, limit: number, message: string) {
  return rateLimit({
    windowMs: windowMinutes * 60 * 1000,
    limit,
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    handler: (_req, _res, next) => next(new AppError(429, 'RATE_LIMITED', message)),
  });
}

const relaxed = (n: number) => (isTest ? 100_000 : n);

/** Sign-in, sign-up and token refresh attempts per client IP. */
export const authLimiter = limiter(
  15,
  env.AUTH_RATE_LIMIT_MAX,
  'Too many attempts. Please wait a few minutes and try again.',
);

/** Search runs LIKE queries across restaurants and dishes. */
export const searchLimiter = limiter(1, relaxed(60), 'You are searching very quickly. Please wait a moment.');

/** Order submission and payment calls. */
export const paymentLimiter = limiter(15, relaxed(60), 'Too many payment attempts. Please wait a few minutes.');

/** Broad ceiling for the whole API. */
export const apiLimiter = limiter(15, relaxed(3000), 'Too many requests. Please slow down.');
