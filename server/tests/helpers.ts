import request from 'supertest';
import { createApp } from '../src/app';
import { prisma } from '../src/lib/prisma';
import { hashPassword } from '../src/lib/password';

export const app = createApp();
export const API = '/api/v1';
export const PASSWORD = 'test-password-123';

let passwordHash: string | undefined;

/** Removes all rows, children first, so each test file starts from an empty database. */
export async function resetDb() {
  await prisma.paymentEvent.deleteMany();
  await prisma.demoTransaction.deleteMany();
  await prisma.notification.deleteMany();
  await prisma.order.deleteMany();
  await prisma.cart.deleteMany();
  await prisma.favourite.deleteMany();
  await prisma.address.deleteMany();
  await prisma.session.deleteMany();
  await prisma.user.deleteMany();
  await prisma.restaurant.deleteMany();
  await prisma.cuisine.deleteMany();
  await prisma.promoCode.deleteMany();
}

export async function createUser(email: string, name = 'Test Customer') {
  passwordHash ??= await hashPassword(PASSWORD);
  return prisma.user.create({ data: { email, name, passwordHash } });
}

export interface Session {
  token: string;
  refreshToken: string;
  userId: string;
  /** Supertest helpers that send the bearer token. */
  get: (url: string) => request.Test;
  post: (url: string, body?: object) => request.Test;
  put: (url: string, body?: object) => request.Test;
  patch: (url: string, body?: object) => request.Test;
  del: (url: string) => request.Test;
}

export async function signIn(email: string): Promise<Session> {
  const res = await request(app).post(`${API}/auth/login`).send({ email, password: PASSWORD });
  if (res.status !== 200) throw new Error(`signIn failed: ${res.status} ${JSON.stringify(res.body)}`);
  const token: string = res.body.data.accessToken;
  const auth = { Authorization: `Bearer ${token}` };
  return {
    token,
    refreshToken: res.body.data.refreshToken,
    userId: res.body.data.user.id,
    get: (url) => request(app).get(`${API}${url}`).set(auth),
    post: (url, body) => request(app).post(`${API}${url}`).set(auth).send(body),
    put: (url, body) => request(app).put(`${API}${url}`).set(auth).send(body),
    patch: (url, body) => request(app).patch(`${API}${url}`).set(auth).send(body),
    del: (url) => request(app).delete(`${API}${url}`).set(auth),
  };
}

export async function newCustomer(email: string) {
  await createUser(email);
  return signIn(email);
}

export async function addAddress(session: Session) {
  const res = await session.post('/addresses', {
    label: 'Home',
    recipient: 'Test Customer',
    phone: '+234 800 000 0001',
    addressLine: '1 Test Street',
    city: 'Lagos',
  });
  if (res.status !== 201) throw new Error(`addAddress failed: ${JSON.stringify(res.body)}`);
  return res.body.data.id as string;
}
