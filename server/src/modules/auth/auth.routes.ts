import type { User } from '@prisma/client';
import { Router } from 'express';
import { z } from 'zod';
import { AppError, badRequest } from '../../lib/errors';
import { dummyHash, hashPassword, verifyPassword } from '../../lib/password';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';
import { authenticate } from '../../middleware/auth';
import { authLimiter } from '../../middleware/rateLimit';
import { createSession, revokeSession, rotateRefreshToken, type TokenPair } from './tokens';

const email = z.string().trim().toLowerCase().max(254).email('Enter a valid email address.');
const name = z.string().trim().min(2, 'Enter your name.').max(80);
const phone = z
  .string()
  .trim()
  .regex(/^\+?[0-9 ]{7,20}$/, 'Enter a valid phone number.');

const registerSchema = z.object({
  name,
  email,
  password: z
    .string()
    .min(10, 'Use at least 10 characters.')
    .max(128)
    .refine((v) => /[A-Za-z]/.test(v) && /\d/.test(v), 'Use at least one letter and one number.'),
  phone: phone.optional(),
});
const loginSchema = z.object({ email, password: z.string().min(1, 'Enter your password.').max(128) });
const refreshSchema = z.object({ refreshToken: z.string().min(20).max(200) });
const profileSchema = z.object({ name: name.optional(), phone: phone.nullable().optional() });

export function userDto(user: User) {
  return { id: user.id, name: user.name, email: user.email, phone: user.phone, createdAt: user.createdAt };
}

function sessionDto(user: User, tokens: TokenPair) {
  return {
    user: userDto(user),
    accessToken: tokens.accessToken,
    accessExpiresAt: tokens.accessExpiresAt,
    refreshToken: tokens.refreshToken,
    refreshExpiresAt: tokens.refreshExpiresAt,
  };
}

export const authRouter = Router();

authRouter.post('/register', authLimiter, async (req, res) => {
  const input = parse(registerSchema, req.body);
  const existing = await prisma.user.findUnique({ where: { email: input.email } });
  if (existing) {
    throw new AppError(409, 'EMAIL_TAKEN', 'An account with this email already exists.', {
      email: ['An account with this email already exists.'],
    });
  }
  const user = await prisma.user.create({
    data: {
      name: input.name,
      email: input.email,
      phone: input.phone ?? null,
      passwordHash: await hashPassword(input.password),
    },
  });
  res.status(201).json({ data: sessionDto(user, await createSession(user.id)) });
});

authRouter.post('/login', authLimiter, async (req, res) => {
  const input = parse(loginSchema, req.body);
  const user = await prisma.user.findUnique({ where: { email: input.email } });
  // Verify against a dummy hash for unknown emails so response time does not reveal accounts.
  const valid = await verifyPassword(user?.passwordHash ?? (await dummyHash()), input.password);
  if (!user || !valid) throw new AppError(401, 'INVALID_CREDENTIALS', 'The email or password is incorrect.');
  res.json({ data: sessionDto(user, await createSession(user.id)) });
});

authRouter.post('/refresh', authLimiter, async (req, res) => {
  const { refreshToken } = parse(refreshSchema, req.body);
  const result = await rotateRefreshToken(refreshToken);
  if (!result.ok) throw new AppError(401, 'UNAUTHENTICATED', 'Your session has ended. Please sign in again.');
  const user = await prisma.user.findUniqueOrThrow({ where: { id: result.userId } });
  res.json({ data: sessionDto(user, result.tokens) });
});

authRouter.post('/logout', authenticate, async (req, res) => {
  await revokeSession(req.auth!.sessionId);
  res.status(204).end();
});

authRouter.get('/me', authenticate, (req, res) => {
  res.json({ data: userDto(req.auth!.user) });
});

authRouter.patch('/me', authenticate, async (req, res) => {
  const input = parse(profileSchema, req.body);
  if (input.name === undefined && input.phone === undefined) throw badRequest('Nothing to update.');
  const user = await prisma.user.update({
    where: { id: req.auth!.user.id },
    data: {
      ...(input.name !== undefined && { name: input.name }),
      ...(input.phone !== undefined && { phone: input.phone }),
    },
  });
  res.json({ data: userDto(user) });
});
