import { createHash, randomBytes } from 'node:crypto';
import type { User } from '@prisma/client';
import { env } from '../../config/env';
import { prisma } from '../../lib/prisma';

/** Opaque bearer tokens: 32 random bytes, base64url. Only SHA-256 hashes reach the database. */
export function newToken(): string {
  return randomBytes(32).toString('base64url');
}

export function hashToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

export interface TokenPair {
  accessToken: string;
  accessExpiresAt: Date;
  refreshToken: string;
  refreshExpiresAt: Date;
}

function expiries(now = new Date()) {
  return {
    accessExpiresAt: new Date(now.getTime() + env.ACCESS_TOKEN_TTL_MINUTES * 60_000),
    refreshExpiresAt: new Date(now.getTime() + env.REFRESH_TOKEN_TTL_DAYS * 86_400_000),
  };
}

export async function createSession(userId: string): Promise<TokenPair> {
  const accessToken = newToken();
  const refreshToken = newToken();
  const { accessExpiresAt, refreshExpiresAt } = expiries();
  await prisma.session.create({
    data: {
      userId,
      accessTokenHash: hashToken(accessToken),
      accessExpiresAt,
      refreshTokenHash: hashToken(refreshToken),
      refreshExpiresAt,
    },
  });
  return { accessToken, accessExpiresAt, refreshToken, refreshExpiresAt };
}

export async function resolveAccessToken(
  token: string,
): Promise<{ sessionId: string; user: User } | { expired: true } | null> {
  const session = await prisma.session.findUnique({
    where: { accessTokenHash: hashToken(token) },
    include: { user: true },
  });
  if (!session || session.revokedAt) return null;
  if (session.accessExpiresAt <= new Date()) return { expired: true };
  return { sessionId: session.id, user: session.user };
}

export type RefreshResult =
  { ok: true; tokens: TokenPair; userId: string } | { ok: false; reason: 'invalid' | 'reused' };

/**
 * Rotates a refresh token. A token that was already rotated away is treated as stolen: the whole
 * session is revoked so neither the attacker nor the victim can keep using it.
 */
export async function rotateRefreshToken(refreshToken: string): Promise<RefreshResult> {
  const hash = hashToken(refreshToken);
  const now = new Date();

  const reused = await prisma.session.findUnique({ where: { previousRefreshHash: hash } });
  if (reused) {
    await prisma.session.update({ where: { id: reused.id }, data: { revokedAt: reused.revokedAt ?? now } });
    return { ok: false, reason: 'reused' };
  }

  const session = await prisma.session.findUnique({ where: { refreshTokenHash: hash } });
  if (!session || session.revokedAt || session.refreshExpiresAt <= now) return { ok: false, reason: 'invalid' };

  const accessToken = newToken();
  const nextRefresh = newToken();
  const { accessExpiresAt, refreshExpiresAt } = expiries(now);
  // Guarded update: if two refreshes race with the same token, only one can win.
  const updated = await prisma.session.updateMany({
    where: { id: session.id, refreshTokenHash: hash, revokedAt: null },
    data: {
      accessTokenHash: hashToken(accessToken),
      accessExpiresAt,
      previousRefreshHash: hash,
      refreshTokenHash: hashToken(nextRefresh),
      refreshExpiresAt,
      lastUsedAt: now,
    },
  });
  if (updated.count !== 1) return { ok: false, reason: 'invalid' };
  return {
    ok: true,
    userId: session.userId,
    tokens: { accessToken, accessExpiresAt, refreshToken: nextRefresh, refreshExpiresAt },
  };
}

export async function revokeSession(sessionId: string) {
  await prisma.session.updateMany({ where: { id: sessionId, revokedAt: null }, data: { revokedAt: new Date() } });
}
