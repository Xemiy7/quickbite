import express, { Router } from 'express';
import { z } from 'zod';
import { AppError, notFound } from '../../lib/errors';
import { fromMinor, toMinor } from '../../lib/money';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';
import { authenticate } from '../../middleware/auth';
import { paymentLimiter } from '../../middleware/rateLimit';
import { orderEvents } from '../../realtime/events';
import { findOwnedOrder } from '../orders/orders.routes';
import { transitionOrder } from '../orders/orderStatus.service';
import { applyPaymentResult, processProviderEvent } from './payments.service';
import { getProvider, newPaymentReference, type ProviderEvent } from './provider';

const initSchema = z.object({ orderId: z.string().trim().min(1).max(40) });
const referenceParam = z.object({ reference: z.string().regex(/^QBPAY_[a-f0-9]{20}$/, 'Unknown payment reference.') });
const demoCompleteSchema = z.object({ outcome: z.enum(['success', 'failed', 'cancelled']) });

const eventSchema = z.object({
  id: z.string().min(1).max(80),
  type: z.enum(['charge.success', 'charge.failed', 'charge.cancelled']),
  data: z.object({
    reference: z.string().min(1).max(40),
    amount: z.string().regex(/^\d{1,8}\.\d{2}$/),
    currency: z.string().regex(/^[A-Z]{3}$/),
  }),
});

async function findOwnedPayment(userId: string, reference: string) {
  const payment = await prisma.payment.findFirst({ where: { reference, order: { userId } } });
  if (!payment) throw notFound('Payment not found.');
  return payment;
}

function paymentDto(p: {
  reference: string;
  provider: string;
  status: string;
  amount: { toString(): string };
  currency: string;
}) {
  const provider = getProvider();
  return {
    reference: p.reference,
    provider: p.provider,
    simulated: provider.isSimulated,
    status: p.status,
    amount: fromMinor(toMinor(p.amount.toString())),
    currency: p.currency,
  };
}

export const paymentsRouter = Router();
paymentsRouter.use(authenticate, paymentLimiter);

/**
 * Opens a payment for an unpaid order. Repeated taps reuse the open payment instead of creating
 * another. Retrying after a failed payment moves the order back to pending_payment first.
 */
paymentsRouter.post('/initialize', async (req, res) => {
  const userId = req.auth!.user.id;
  const { orderId } = parse(initSchema, req.body);
  const order = await findOwnedOrder(userId, orderId);
  if (order.status !== 'pending_payment' && order.status !== 'payment_failed') {
    throw new AppError(409, 'PAYMENT_NOT_ALLOWED', 'This order does not need a payment.');
  }
  const open = order.payments.find((p) => p.status === 'initialized');
  if (open) {
    res.json({ data: paymentDto(open) });
    return;
  }

  const provider = getProvider();
  const reference = newPaymentReference();
  const amount = toMinor(order.total.toString());
  const { payment, events } = await prisma.$transaction(async (tx) => {
    const events = [];
    if (order.status === 'payment_failed') {
      events.push(await transitionOrder(tx, order.id, 'pending_payment', 'customer', 'Payment retried'));
    }
    const payment = await tx.payment.create({
      data: {
        orderId: order.id,
        provider: provider.name,
        reference,
        amount: fromMinor(amount),
        currency: order.currency,
      },
    });
    return { payment, events };
  });
  await provider.initialize({ reference, amount, currency: order.currency });
  orderEvents.publish(events);
  res.status(201).json({ data: paymentDto(payment) });
});

/**
 * Asks the provider for the payment's real state and applies it. The app calls this after the
 * customer returns from the payment step; a client-side "success" is never trusted on its own.
 */
paymentsRouter.get('/:reference/verify', async (req, res) => {
  const userId = req.auth!.user.id;
  const { reference } = parse(referenceParam, req.params);
  const payment = await findOwnedPayment(userId, reference);
  if (payment.status === 'initialized') {
    const result = await getProvider().verify(reference);
    if (result && result.outcome !== 'pending') {
      await applyPaymentResult({
        reference,
        outcome: result.outcome,
        amount: result.amount,
        currency: result.currency,
      });
    }
  }
  const fresh = await prisma.payment.findUniqueOrThrow({ where: { reference } });
  const order = await findOwnedOrder(userId, fresh.orderId);
  res.json({
    data: {
      ...paymentDto(fresh),
      status: fresh.status === 'initialized' ? 'pending' : fresh.status,
      failureReason: fresh.failureReason,
      orderStatus: order.status,
      orderId: order.id,
      orderReference: order.reference,
    },
  });
});

/**
 * DEMO ONLY. Plays the part of the customer completing (or abandoning) the simulated checkout:
 * the simulated provider settles the transaction and delivers a signed webhook through the same
 * code path a real provider would use. Unavailable when a real provider is configured.
 */
paymentsRouter.post('/demo/:reference/complete', async (req, res) => {
  const provider = getProvider();
  if (!provider.isSimulated) throw notFound();
  const userId = req.auth!.user.id;
  const { reference } = parse(referenceParam, req.params);
  const { outcome } = parse(demoCompleteSchema, req.body);
  const payment = await findOwnedPayment(userId, reference);
  if (payment.status !== 'initialized') {
    throw new AppError(409, 'PAYMENT_NOT_ALLOWED', 'This payment has already been completed.');
  }
  const event = await provider.settle(reference, outcome);
  const raw = Buffer.from(JSON.stringify(event));
  await handleWebhook(raw, provider.sign(raw));
  res.status(202).json({ data: { reference, submitted: outcome } });
});

async function handleWebhook(rawBody: Buffer, signature: string | undefined) {
  const provider = getProvider();
  if (!provider.verifySignature(rawBody, signature)) {
    throw new AppError(401, 'INVALID_SIGNATURE', 'Webhook signature is invalid.');
  }
  let json: unknown;
  try {
    json = JSON.parse(rawBody.toString('utf8'));
  } catch {
    throw new AppError(400, 'VALIDATION_ERROR', 'Webhook body is not valid JSON.');
  }
  const event = parse(eventSchema, json, 'Webhook event is malformed.') as ProviderEvent;
  return processProviderEvent(provider.name, event);
}

/** Provider webhooks: raw body (the signature covers the exact bytes), no user authentication. */
export const webhooksRouter = Router();
webhooksRouter.post('/payment', express.raw({ type: 'application/json', limit: '64kb' }), async (req, res) => {
  const provider = getProvider();
  const raw = Buffer.isBuffer(req.body) ? req.body : Buffer.alloc(0);
  const result = await handleWebhook(raw, req.get(provider.signatureHeader));
  res.json({ data: { received: true, duplicate: result === 'duplicate' } });
});
