import type { OrderStatus, StatusActor } from '@prisma/client';
import { describe, expect, it } from 'vitest';
import { allowedNext, canTransition, nextProgressStatus } from '../../src/modules/orders/stateMachine';

const ALL: OrderStatus[] = [
  'pending_payment',
  'confirmed',
  'accepted',
  'preparing',
  'ready_for_pickup',
  'out_for_delivery',
  'delivered',
  'cancelled',
  'payment_failed',
];

describe('order state machine', () => {
  it('walks the happy path with the right actors', () => {
    expect(canTransition('pending_payment', 'confirmed', 'payment_provider')).toBe(true);
    expect(canTransition('confirmed', 'accepted', 'restaurant')).toBe(true);
    expect(canTransition('accepted', 'preparing', 'restaurant')).toBe(true);
    expect(canTransition('preparing', 'ready_for_pickup', 'restaurant')).toBe(true);
    expect(canTransition('ready_for_pickup', 'out_for_delivery', 'restaurant')).toBe(true);
    expect(canTransition('out_for_delivery', 'delivered', 'restaurant')).toBe(true);
  });

  it('never lets a customer mark an order delivered or advance it', () => {
    for (const from of ALL) {
      expect(canTransition(from, 'delivered', 'customer')).toBe(false);
      expect(canTransition(from, 'confirmed', 'customer')).toBe(false);
    }
    expect(allowedNext('pending_payment', 'customer')).toEqual(['cancelled']);
    expect(allowedNext('confirmed', 'customer')).toEqual([]);
  });

  it('only lets the payment provider confirm payment', () => {
    const actors: StatusActor[] = ['customer', 'system', 'restaurant'];
    for (const actor of actors) expect(canTransition('pending_payment', 'confirmed', actor)).toBe(false);
  });

  it('defines retry after a failed payment', () => {
    expect(canTransition('pending_payment', 'payment_failed', 'payment_provider')).toBe(true);
    expect(canTransition('payment_failed', 'pending_payment', 'customer')).toBe(true);
    expect(canTransition('payment_failed', 'cancelled', 'customer')).toBe(true);
  });

  it('does not allow skipping stages or moving backwards', () => {
    expect(canTransition('confirmed', 'preparing', 'restaurant')).toBe(false);
    expect(canTransition('preparing', 'delivered', 'restaurant')).toBe(false);
    expect(canTransition('preparing', 'accepted', 'restaurant')).toBe(false);
  });

  it('treats delivered and cancelled as terminal', () => {
    const actors: StatusActor[] = ['customer', 'system', 'restaurant', 'payment_provider'];
    for (const to of ALL) {
      for (const actor of actors) {
        expect(canTransition('delivered', to, actor)).toBe(false);
        expect(canTransition('cancelled', to, actor)).toBe(false);
      }
    }
  });

  it('stops customer cancellation once the kitchen has the order', () => {
    expect(canTransition('confirmed', 'cancelled', 'customer')).toBe(false);
    expect(canTransition('preparing', 'cancelled', 'restaurant')).toBe(false);
  });

  it('knows the next progress stage', () => {
    expect(nextProgressStatus('confirmed')).toBe('accepted');
    expect(nextProgressStatus('out_for_delivery')).toBe('delivered');
    expect(nextProgressStatus('delivered')).toBeNull();
    expect(nextProgressStatus('pending_payment')).toBeNull();
  });
});
