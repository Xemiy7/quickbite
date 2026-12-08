# Architecture

QuickBite is two applications in one repository:

```
quickbite/
  server/     Node.js + TypeScript API (Express 5, Prisma, MySQL 8.4, Socket.IO)
  mobile/     Flutter client (Android, iOS, web, Windows, macOS, Linux)
  docs/       this documentation and the screenshots
  docker/     MySQL init script (creates the separate test database)
```

## Guiding rule: the server is the source of truth

The app never decides a price, a total, a payment result or an order status. It shows what the API returns.

| Concern         | Where it is decided                                                                           |
| --------------- | --------------------------------------------------------------------------------------------- |
| Prices & totals | `server/src/modules/pricing`: every cart line is re-priced from the live menu in integer kobo |
| Option rules    | Cart service: required groups, min/max choices and availability are validated server-side     |
| Order creation  | Orders service: built from the server cart, protected by an idempotency key                   |
| Payment result  | Payments service: only after provider verification or an HMAC-signed webhook                  |
| Order status    | `orders/stateMachine.ts`: every transition is checked against the actor allowed to make it    |

## Server

```
server/src/
  app.ts            Express app: Helmet, CORS allow-list, JSON body limits, rate limits, routes, error handler
  server.ts         HTTP server, Socket.IO, demo simulator, graceful shutdown
  config/env.ts     Zod-validated environment (the process refuses to start on bad config)
  lib/              errors, logger (pino with redaction), money, pagination, password (Argon2id), prisma
  middleware/       auth (bearer access token), error handler, rate limits
  modules/<name>/   routes + service + schemas for auth, catalog, addresses, favourites, cart,
                    pricing, orders, payments, notifications
  realtime/         in-process order event bus + Socket.IO bridge
  services/         demoSimulator (advances paid orders in demo mode)
```

Each module keeps HTTP concerns (routes, Zod request schemas) apart from business logic (service). Errors are thrown as
typed `AppError`s with a stable `code` (for example `PRICE_CHANGED`, `CART_EMPTY`, `INVALID_TRANSITION`) and turned
into a consistent JSON body by one error handler. See [api.md](api.md).

### Sessions

Sign-in issues a short-lived opaque access token and a refresh token. Only SHA-256 hashes are stored. Refresh tokens
rotate on every use. Presenting an already-rotated refresh token is treated as theft and revokes the session.

### Payments: provider adapter

`modules/payments/provider.ts` defines the `PaymentProvider` interface:

- `initialize`
- `verify(reference)`
- `verifySignature(rawBody, signature)`
- `isSimulated`

The only implementation shipped is the **demo provider**. It moves no money and collects no card data, and the app labels it "Simulated payment" everywhere it appears.

A real provider (Paystack, Flutterwave, Stripe) would implement the same interface. The rest of the payment flow would not change:

1. `POST /payments/initialize` creates a `Payment` row and asks the provider to start a transaction.
2. The customer completes the payment with the provider. In the demo this step is `POST /payments/demo/:reference/complete`, which settles the simulated transaction and sends a signed webhook.
3. The order is confirmed by one of two paths:
   - `GET /payments/:reference/verify`, which re-checks with the provider on the server.
   - `POST /webhooks/payment`, whose raw body is verified with HMAC-SHA512 and deduplicated by `(provider, eventId)`.
4. A reported success with the wrong amount or currency is recorded as a failure, never as paid.

### Realtime: Socket.IO plus polling

1. Every status change goes through the state machine and emits an `order.status` event on an in-process bus (`realtime/events.ts`).
2. The Socket.IO bridge (`realtime/socket.ts`, path `/realtime`) authenticates each connection with the access token and joins it to a private `user:<id>` room. Customers therefore only ever receive their own orders' events.
3. The app treats socket messages as hints. On an `order:status` event it refetches the order from the REST API, which stays the source of truth.
4. The tracking screen also polls every 10 seconds, so tracking still works when WebSockets are blocked.

> The event bus is in-process. Running several API instances would need a shared adapter (for example the Socket.IO Redis adapter). See the limitations in the README.

### Demo restaurant simulator

QuickBite has no restaurant or courier app. With `DEMO_ORDER_SIMULATOR=true`, a timer advances each paid order by one stage every `DEMO_STAGE_SECONDS`:

`confirmed → accepted → preparing → ready_for_pickup → out_for_delivery → delivered`

Each step goes through the same state machine, with actor `restaurant` and the note "Demo restaurant simulator". The app shows "Demo: kitchen and delivery steps are simulated" on the tracking screen.

## Mobile

```
mobile/lib/
  main.dart, app.dart     ProviderScope (automatic retries off), MaterialApp.router, MotionScope
  core/
    theme/                colour, spacing, radius and type tokens
    motion/               motion tokens and reusable motion widgets (see motion-system.md)
    networking/           ApiClient (Dio), token refresh, typed ApiException
    storage/              secure token storage, preferences
    layout/               window size classes, centred content widths, responsive grid
    routing/              go_router config, auth redirects, adaptive navigation shell
    widgets/              shared UI: buttons, price rows, stepper, images, empty/error states
  features/<feature>/
    data/                 models + repository (the only layer that talks HTTP)
    application/          Riverpod providers / notifiers
    presentation/         screens and widgets
```

Features: `auth`, `catalog`, `cart`, `checkout`, `orders`, `favourites`, `profile`, `notifications`.

- **State**: Riverpod 3. Repositories are providers, so tests swap them for fakes.
- **Platforms**: one codebase for Android, iOS, web, Windows, macOS and Linux. The only platform-specific Dart is the macOS keychain option in `token_store.dart`. The other differences live in the runner projects:
  - App names and window titles.
  - The macOS sandbox network entitlement, and local-only HTTP on iOS and macOS.
  - Cleartext HTTP in Android debug builds only.
- **Adaptive layout** (`core/layout/adaptive.dart`): window size classes choose the navigation.
  - Compact windows get a bottom bar, medium windows a rail with labels, and expanded windows an extended rail with the brand.
  - The shell narrows the `MediaQuery` width beside the rail, so screens size themselves to the space they actually have.
  - Screens centre content by padding rather than by narrowing the scroll view, so the whole window scrolls with a mouse wheel.
  - Restaurant lists and menus become grids on wide windows.
- **Routing**: go_router 18 with a `StatefulShellRoute` for the five tabs:
  - The tabs are Discover, Search, Orders, Saved and Profile.
  - Protected routes redirect to `/sign-in?from=…`.
  - Flows that need an account mid-task (cart → checkout) push sign-in and continue once it returns.
- **Money**: amounts arrive as decimal strings and are parsed into integer kobo (`core/format/money.dart`), so the app never does floating-point arithmetic on money.
- **Errors**: every screen has loading, empty and error states, and errors offer a retry button. Network errors during checkout keep the same idempotency key, so a retry can never create a second order.
