# Database

MySQL 8.4, managed with Prisma.

- The schema is in [`server/prisma/schema.prisma`](../server/prisma/schema.prisma).
- Migrations are in `server/prisma/migrations` (currently one, `init`).
- Tables use `snake_case` names and IDs are CUIDs.
- Money is stored as `DECIMAL(10,2)` naira and converted to integer kobo for all arithmetic (`server/src/lib/money.ts`).

```bash
npm run db:up        # Docker MySQL on 127.0.0.1:3308, plus the quickbite_test database
npm run db:deploy    # apply migrations
npm run db:seed      # resets and reloads the fictional demo data (clears orders)
```

## Entities

```
User ─┬─ Session            (hashed access/refresh tokens, rotation chain)
      ├─ Address            (one default per user)
      ├─ Favourite          (restaurant | menu_item, unique per user+target)
      ├─ Cart ── CartItem   (one cart per user, one restaurant per cart)
      ├─ Order ─┬─ OrderItem           (price + option snapshot)
      │         ├─ OrderStatusHistory  (every transition, actor, note)
      │         └─ Payment             (one per attempt)
      └─ Notification       (dedupe key)

Cuisine ── RestaurantCuisine ── Restaurant ── MenuCategory ── MenuItem ── OptionGroup ── OptionChoice
PromoCode   PaymentEvent (processed webhooks)   DemoTransaction (simulated provider's ledger)
```

## Design decisions

| Decision                                                                                            | Why                                                                                                                              |
| --------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Session tokens are stored only as SHA-256 hashes (`CHAR(64)`, unique)                               | A database leak doesn't leak usable tokens. `previousRefreshHash` detects refresh-token reuse.                                   |
| `Order` stores `subtotal`, `deliveryFee`, `serviceFee`, `discount`, `tax`, `total` separately       | Receipts show the exact breakdown that was charged, even after fees change.                                                      |
| `Order.addressSnapshot` (JSON)                                                                      | Editing or deleting an address doesn't rewrite order history.                                                                    |
| `OrderItem` copies name, image, unit price and chosen options; `menuItemId` is `SET NULL` on delete | Menu edits don't change past orders.                                                                                             |
| `@@unique([userId, idempotencyKey])` on `Order`                                                     | The database itself guarantees a retried checkout creates one order, even under a race.                                          |
| `OrderStatusHistory` with `fromStatus`, `toStatus`, `actor`, `note`                                 | Auditable timeline; the app shows real timestamps only for stages that happened.                                                 |
| `@@index([status, statusChangedAt])`                                                                | The demo simulator finds orders due for their next stage cheaply.                                                                |
| `PaymentEvent @@unique([provider, eventId])`                                                        | A replayed webhook is recognised and ignored.                                                                                    |
| `DemoTransaction`                                                                                   | The simulated provider keeps its own ledger, so verification reads "provider-side" state rather than trusting our `Payment` row. |
| `Notification.dedupeKey` unique                                                                     | The same status event can't notify twice.                                                                                        |
| `Restaurant` → `Order` is `onDelete: Restrict`                                                      | A restaurant with orders can't be hard-deleted; deactivate it instead (`active`).                                                |

## Enums

- `OrderStatus`:
  - `pending_payment`
  - `payment_failed`
  - `confirmed`
  - `accepted`
  - `preparing`
  - `ready_for_pickup`
  - `out_for_delivery`
  - `delivered`
  - `cancelled`
- `StatusActor`: `customer`, `system`, `payment_provider`, `restaurant`
- `PaymentStatus`: `initialized`, `succeeded`, `failed`, `cancelled`
- `SelectionType` (option groups): single or multiple choice
- `FavouriteType`: `restaurant`, `menu_item`
- `ServiceStatus` (restaurant): open, busy or closed

Allowed status transitions are listed in [api.md](api.md#order-status-machine).

## Seed data

`npm run db:seed` creates the following, all fictional:

- Restaurants, each with a categorised menu.
- Dishes with option groups and real food photos (see [server/public/food/CREDITS.md](../server/public/food/CREDITS.md)).
- The demo promo `WELCOME10` (10% off orders over ₦5,000, up to ₦2,000 off).
- The demo customer `demo@quickbite.test` with saved addresses. Their password comes from `SEED_DEMO_PASSWORD` in your `.env`; it is never hard-coded.

## Test database

API tests run against a separate `quickbite_test` database (`TEST_DATABASE_URL`), migrated and reset by the Vitest global setup, so they never touch development data.
