import request from 'supertest';
import { beforeEach, describe, expect, it } from 'vitest';
import { prisma } from '../../src/lib/prisma';
import { hashToken } from '../../src/modules/auth/tokens';
import { API, app, createUser, PASSWORD, resetDb, signIn } from '../helpers';

const register = (body: object) => request(app).post(`${API}/auth/register`).send(body);

describe('authentication', () => {
  beforeEach(resetDb);

  it('registers a customer, normalises the email and returns a token pair', async () => {
    const res = await register({ name: 'Ada Lovelace', email: '  Ada@Example.COM ', password: 'secure-pass-42' });
    expect(res.status).toBe(201);
    expect(res.body.data.user).toMatchObject({ name: 'Ada Lovelace', email: 'ada@example.com', phone: null });
    expect(res.body.data.accessToken).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(res.body.data.refreshToken).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(res.body.data.user).not.toHaveProperty('passwordHash');

    // Only hashes are stored.
    const session = await prisma.session.findFirstOrThrow();
    expect(session.accessTokenHash).toBe(hashToken(res.body.data.accessToken));
    const user = await prisma.user.findFirstOrThrow();
    expect(user.passwordHash).toMatch(/^\$argon2id\$/);
  });

  it('validates registration fields', async () => {
    const res = await register({ name: 'A', email: 'nope', password: 'short' });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(Object.keys(res.body.error.fieldErrors)).toEqual(expect.arrayContaining(['name', 'email', 'password']));
  });

  it('rejects a duplicate email with a field error', async () => {
    await createUser('taken@example.com');
    const res = await register({ name: 'Someone', email: 'TAKEN@example.com', password: 'secure-pass-42' });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('EMAIL_TAKEN');
    expect(res.body.error.fieldErrors.email).toBeDefined();
  });

  it('signs in and rejects wrong passwords and unknown emails with the same message', async () => {
    await createUser('user@example.com');
    const ok = await request(app).post(`${API}/auth/login`).send({ email: 'user@example.com', password: PASSWORD });
    expect(ok.status).toBe(200);

    const wrong = await request(app)
      .post(`${API}/auth/login`)
      .send({ email: 'user@example.com', password: 'nope-nope-1' });
    const unknown = await request(app)
      .post(`${API}/auth/login`)
      .send({ email: 'ghost@example.com', password: PASSWORD });
    expect(wrong.status).toBe(401);
    expect(unknown.status).toBe(401);
    expect(wrong.body.error.message).toBe(unknown.body.error.message);
    expect(wrong.body.error.code).toBe('INVALID_CREDENTIALS');
  });

  it('returns the current user and requires a bearer token', async () => {
    await createUser('me@example.com', 'Me Myself');
    const s = await signIn('me@example.com');
    const me = await s.get('/auth/me');
    expect(me.status).toBe(200);
    expect(me.body.data).toMatchObject({ email: 'me@example.com', name: 'Me Myself' });

    expect((await request(app).get(`${API}/auth/me`)).status).toBe(401);
    const bogus = await request(app).get(`${API}/auth/me`).set('Authorization', 'Bearer not-a-real-token-at-all-123');
    expect(bogus.status).toBe(401);
    expect(bogus.body.error.code).toBe('UNAUTHENTICATED');
  });

  it('reports SESSION_EXPIRED for an expired access token so the app can refresh', async () => {
    await createUser('exp@example.com');
    const s = await signIn('exp@example.com');
    await prisma.session.updateMany({ data: { accessExpiresAt: new Date(Date.now() - 1000) } });
    const res = await s.get('/auth/me');
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('SESSION_EXPIRED');
  });

  it('rotates refresh tokens and revokes the session when an old one is replayed', async () => {
    await createUser('rot@example.com');
    const s = await signIn('rot@example.com');

    const first = await request(app).post(`${API}/auth/refresh`).send({ refreshToken: s.refreshToken });
    expect(first.status).toBe(200);
    const next = first.body.data;
    expect(next.refreshToken).not.toBe(s.refreshToken);
    expect(next.accessToken).not.toBe(s.token);

    // The old access token no longer works; the new one does.
    expect((await s.get('/auth/me')).status).toBe(401);
    const me = await request(app).get(`${API}/auth/me`).set('Authorization', `Bearer ${next.accessToken}`);
    expect(me.status).toBe(200);

    // Replaying the superseded refresh token looks like theft: the whole session is revoked.
    const replay = await request(app).post(`${API}/auth/refresh`).send({ refreshToken: s.refreshToken });
    expect(replay.status).toBe(401);
    const after = await request(app).get(`${API}/auth/me`).set('Authorization', `Bearer ${next.accessToken}`);
    expect(after.status).toBe(401);
    const again = await request(app).post(`${API}/auth/refresh`).send({ refreshToken: next.refreshToken });
    expect(again.status).toBe(401);
  });

  it('signs out by revoking the session', async () => {
    await createUser('out@example.com');
    const s = await signIn('out@example.com');
    expect((await s.post('/auth/logout')).status).toBe(204);
    expect((await s.get('/auth/me')).status).toBe(401);
    const refresh = await request(app).post(`${API}/auth/refresh`).send({ refreshToken: s.refreshToken });
    expect(refresh.status).toBe(401);
  });

  it('updates the profile name and phone', async () => {
    await createUser('prof@example.com');
    const s = await signIn('prof@example.com');
    const res = await s.patch('/auth/me', { name: 'New Name', phone: '+234 801 234 5678' });
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ name: 'New Name', phone: '+234 801 234 5678' });
    expect((await s.patch('/auth/me', { phone: 'abc' })).status).toBe(400);
    expect((await s.patch('/auth/me', {})).status).toBe(400);
  });

  it('never exposes internals in errors', async () => {
    const res = await request(app).post(`${API}/auth/login`).set('Content-Type', 'application/json').send('{bad json');
    expect(res.status).toBe(400);
    expect(JSON.stringify(res.body)).not.toMatch(/stack|prisma|SELECT/i);
    expect(res.body.error.requestId).toBeTruthy();
  });
});
