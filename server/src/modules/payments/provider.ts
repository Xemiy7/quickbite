import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { env } from '../../config/env';
import { fromMinor, toMinor, type Minor } from '../../lib/money';
import { prisma } from '../../lib/prisma';

export type ProviderOutcome = 'success' | 'failed' | 'cancelled' | 'pending';

export interface ProviderEvent {
  id: string;
  type: 'charge.success' | 'charge.failed' | 'charge.cancelled';
  data: { reference: string; amount: string; currency: string };
}

/**
 * What QuickBite needs from a payment provider. A real provider (for example Paystack) would
 * implement the same interface: initialise on the server, verify by reference with the provider's
 * API, and authenticate webhooks with the provider's signature scheme.
 */
export interface PaymentProvider {
  readonly name: string;
  /** Shown to customers so a simulated charge can never be mistaken for a real one. */
  readonly isSimulated: boolean;
  initialize(input: { reference: string; amount: Minor; currency: string }): Promise<void>;
  verify(reference: string): Promise<{ outcome: ProviderOutcome; amount: Minor; currency: string } | null>;
  signatureHeader: string;
  verifySignature(rawBody: Buffer, signature: string | undefined): boolean;
}

export function newPaymentReference(): string {
  return `QBPAY_${randomBytes(10).toString('hex')}`;
}

function hmac(rawBody: Buffer | string): string {
  return createHmac('sha512', env.DEMO_WEBHOOK_SECRET).update(rawBody).digest('hex');
}

/**
 * The simulated provider. Its "servers" are the demo_transactions table: initialise opens a
 * transaction there, the customer's demo choice settles it, and verification reads it back.
 * No card data is ever requested or stored and no money moves.
 */
export const demoProvider: PaymentProvider & {
  settle(reference: string, outcome: Exclude<ProviderOutcome, 'pending'>): Promise<ProviderEvent>;
  sign(rawBody: Buffer | string): string;
} = {
  name: 'demo',
  isSimulated: true,
  signatureHeader: 'x-quickbite-signature',

  async initialize({ reference, amount, currency }) {
    await prisma.demoTransaction.create({ data: { reference, amount: fromMinor(amount), currency } });
  },

  async verify(reference) {
    const tx = await prisma.demoTransaction.findUnique({ where: { reference } });
    if (!tx) return null;
    const outcome = (tx.outcome as ProviderOutcome | null) ?? 'pending';
    return { outcome, amount: toMinor(tx.amount), currency: tx.currency };
  },

  verifySignature(rawBody, signature) {
    if (!signature || !/^[a-f0-9]{128}$/.test(signature)) return false;
    const expected = Buffer.from(hmac(rawBody), 'hex');
    return timingSafeEqual(expected, Buffer.from(signature, 'hex'));
  },

  sign(rawBody) {
    return hmac(rawBody);
  },

  /** Records the customer's simulated decision on the provider side and returns the webhook event it emits. */
  async settle(reference, outcome) {
    const tx = await prisma.demoTransaction.update({ where: { reference }, data: { outcome } });
    const type = outcome === 'success' ? 'charge.success' : outcome === 'failed' ? 'charge.failed' : 'charge.cancelled';
    return {
      id: `evt_${randomBytes(8).toString('hex')}`,
      type,
      data: { reference, amount: fromMinor(toMinor(tx.amount)), currency: tx.currency },
    };
  },
};

export function getProvider(): typeof demoProvider {
  return demoProvider;
}
