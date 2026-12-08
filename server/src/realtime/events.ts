import { EventEmitter } from 'node:events';
import type { OrderStatus } from '@prisma/client';

export interface OrderStatusEvent {
  userId: string;
  orderId: string;
  reference: string;
  status: OrderStatus;
  at: string;
}

/**
 * In-process bus for order updates. Services publish after their database transaction commits;
 * the Socket.IO layer (src/realtime/socket.ts) forwards events to the owning customer's room.
 */
class OrderEvents extends EventEmitter {
  publish(events: OrderStatusEvent[]) {
    for (const event of events) this.emit('order.status', event);
  }
}

export const orderEvents = new OrderEvents();
orderEvents.setMaxListeners(50);
