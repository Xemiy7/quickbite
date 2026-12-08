# QuickBite

A motion-rich Flutter food ordering app with restaurant discovery, customisable menus, cart, checkout and order tracking, powered by a Node.js API and MySQL.

> **Status: in progress.** Milestone 1 (the API, database, payments flow and order tracking backend) is complete and tested. The Flutter mobile app is being built next; this README will be updated as each part lands. Nothing below describes a feature that is not implemented.

## What works today (API)

- **Accounts**: email/password sign-up and sign-in (Argon2id), short-lived access tokens and rotating refresh tokens. Replaying an old refresh token revokes the session.
- **Discovery**: cuisines, a one-call home feed (featured restaurants, popular dishes, the active offer, and recently ordered dishes for signed-in customers), paginated restaurant lists with cuisine and text filters, full menus, dish details with option groups, and paginated search over restaurants and dishes.
- **Cart**: a single-restaurant cart synced to the server. Every line is re-priced from the live menu, so prices sent by the app are ignored. Option rules (required, min/max, availability) are validated. Sold-out items, closed restaurants and minimum orders are reported.
- **Pricing**: subtotal, delivery fee, service fee (capped), promo discount and VAT are returned as separate line items. All arithmetic runs on integer kobo.
- **Orders**: created from the server-validated cart, with idempotency keys, so a double tap or a retried request creates one order. If prices changed since the customer reviewed the total, the order is refused and the refreshed cart comes back. Item, option and address snapshots keep order history correct after later menu edits. Customers can cancel unpaid orders and reorder past ones.
- **Payments**: a provider abstraction with a **clearly labelled simulated provider**; no real money moves and no card data is collected. Payments are confirmed only after server-side verification or a signed (HMAC-SHA512) webhook. Webhook processing is idempotent. A success with the wrong amount is recorded as a failure. Failed payments can be retried.
- **Order status**: a server-enforced state machine with timestamped history (actor and note). A customer can never mark an order delivered.
- **Tracking**: Socket.IO pushes status changes to the order's owner only. In-app notifications are stored and deduplicated.
- **Demo restaurant simulator**: there is no restaurant or courier app yet. In demo mode, a server-side simulator advances paid orders through the kitchen and delivery stages. Every simulated step is recorded as such in the order history.

## Stack

| Layer    | Technology                                                                                |
| -------- | ----------------------------------------------------------------------------------------- |
| API      | Node.js 20+, TypeScript, Express 5, Zod                                                   |
| Database | MySQL 8.4 via Prisma ORM and migrations                                                   |
| Realtime | Socket.IO (with polling of order details as the fallback)                                 |
| Security | Argon2id, hashed opaque tokens, Helmet, CORS allow-list, rate limits, pino with redaction |
| Tests    | Vitest + Supertest against a real MySQL test database                                     |
| Mobile   | Flutter + Dart (in progress)                                                              |

## Getting started (API)

Prerequisites: Node.js 20.19+, Docker Desktop.

```bash
cp .env.example .env          # then replace every "replace-with-..." value
npm install
npm run db:up                 # MySQL 8.4 on 127.0.0.1:3308 (+ quickbite_test database)
npm run db:deploy             # apply migrations
npm run db:seed               # fictional demo restaurants + demo customer
npm run dev                   # API on http://localhost:4100/api/v1
```

The seed creates the demo customer `demo@quickbite.test`, whose password is your `SEED_DEMO_PASSWORD`. It also creates the demo promo code `WELCOME10`.

## Quality checks

```bash
npm run check     # prettier, eslint, tsc, 95 API tests, production build
```

The tests run against the separate `quickbite_test` database and never touch development data.

## License

MIT. See [LICENSE](LICENSE). Restaurant names, people and addresses in the demo data are fictional.
