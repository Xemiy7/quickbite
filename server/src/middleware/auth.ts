import type { RequestHandler } from 'express';
import { AppError, unauthenticated } from '../lib/errors';
import { resolveAccessToken } from '../modules/auth/tokens';

/** Extracts a well-formed bearer token from an Authorization header value. */
export function bearerToken(header: string | undefined): string | null {
  if (!header) return null;
  const match = /^Bearer ([A-Za-z0-9_-]{20,200})$/.exec(header);
  return match?.[1] ?? null;
}

/**
 * Requires a valid access token and attaches `req.auth`. An expired token gets a distinct
 * SESSION_EXPIRED code so the app knows to refresh rather than sign the customer out.
 */
export const authenticate: RequestHandler = async (req, _res, next) => {
  const token = bearerToken(req.get('authorization'));
  if (!token) return next(unauthenticated());
  const resolved = await resolveAccessToken(token);
  if (!resolved) return next(unauthenticated('Your session has ended. Please sign in again.'));
  if ('expired' in resolved) return next(new AppError(401, 'SESSION_EXPIRED', 'Your session has expired.'));
  req.auth = { sessionId: resolved.sessionId, user: resolved.user };
  next();
};

/** Attaches `req.auth` when a valid token is present; public routes still work without one. */
export const optionalAuth: RequestHandler = async (req, _res, next) => {
  const token = bearerToken(req.get('authorization'));
  if (token) {
    const resolved = await resolveAccessToken(token);
    if (resolved && !('expired' in resolved)) req.auth = { sessionId: resolved.sessionId, user: resolved.user };
  }
  next();
};
