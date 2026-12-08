import type { ZodError } from 'zod';

export type ErrorCode =
  | 'VALIDATION_ERROR'
  | 'UNAUTHENTICATED'
  | 'SESSION_EXPIRED'
  | 'FORBIDDEN'
  | 'NOT_FOUND'
  | 'CONFLICT'
  | 'EMAIL_TAKEN'
  | 'INVALID_CREDENTIALS'
  | 'CART_EMPTY'
  | 'CART_RESTAURANT_MISMATCH'
  | 'ITEM_UNAVAILABLE'
  | 'RESTAURANT_UNAVAILABLE'
  | 'PRICE_CHANGED'
  | 'MIN_ORDER_NOT_MET'
  | 'PROMO_INVALID'
  | 'INVALID_TRANSITION'
  | 'PAYMENT_NOT_ALLOWED'
  | 'INVALID_SIGNATURE'
  | 'RATE_LIMITED'
  | 'PAYLOAD_TOO_LARGE'
  | 'INTERNAL_ERROR';

/**
 * An error that is safe to show to API clients. Anything that is not an AppError is treated
 * as an internal failure and replaced with a generic message by the error handler.
 */
export class AppError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: ErrorCode,
    message: string,
    public readonly fieldErrors?: Record<string, string[]>,
    /** Extra machine-readable context (for example the refreshed quote after a price change). */
    public readonly details?: unknown,
  ) {
    super(message);
    this.name = 'AppError';
  }
}

export const badRequest = (message: string, fieldErrors?: Record<string, string[]>) =>
  new AppError(400, 'VALIDATION_ERROR', message, fieldErrors);
export const unauthenticated = (message = 'Sign in to continue.') => new AppError(401, 'UNAUTHENTICATED', message);
export const notFound = (message = 'The requested resource was not found.') => new AppError(404, 'NOT_FOUND', message);
export const conflict = (code: ErrorCode, message: string, details?: unknown) =>
  new AppError(409, code, message, undefined, details);

/** Converts a ZodError into `{ "field.path": ["message"] }`. */
export function zodFieldErrors(error: ZodError): Record<string, string[]> {
  const out: Record<string, string[]> = {};
  for (const issue of error.issues) {
    const key = issue.path.length ? issue.path.join('.') : '_root';
    (out[key] ??= []).push(issue.message);
  }
  return out;
}
