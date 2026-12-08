# QuickBite

A motion-rich, cross-platform Flutter food-ordering app (Android, iOS, web, Windows, macOS and Linux from one codebase) backed by a Node.js + MySQL API. You can discover restaurants, customise dishes, build a cart, check out with a clearly simulated payment, and track the order live.

[![CI](https://github.com/Xemiy7/quickbite/actions/workflows/ci.yml/badge.svg)](https://github.com/Xemiy7/quickbite/actions/workflows/ci.yml)

> **This is a portfolio demo.**
>
> - **Payments are simulated**: no money moves and no card details are collected. The app says so on every payment screen.
> - **Kitchen and delivery steps are simulated**: a server-side simulator advances paid orders, labelled in the app as "Demo".
> - **No courier GPS**: the app shows no map or live courier location, because there is no courier data to show.
> - **The data is fictional**: all restaurants, people and addresses are made up.

## Screenshots

These are real captures of the Flutter web build running against the local API, at phone size.

|                              Onboarding                               |                      Discover                       |                           Restaurant                            |                     Dish options                      |
| :-------------------------------------------------------------------: | :-------------------------------------------------: | :-------------------------------------------------------------: | :---------------------------------------------------: |
|           ![Onboarding](docs/screenshots/01-onboarding.png)           |    ![Discover](docs/screenshots/02-discover.png)    |     ![Restaurant menu](docs/screenshots/03-restaurant.png)      |  ![Dish with options](docs/screenshots/04-dish.png)   |
|                             **Cart bar**                              |                      **Cart**                       |                          **Checkout**                           |                 **Simulated payment**                 |
| ![Restaurant with cart](docs/screenshots/05-restaurant-with-cart.png) |        ![Cart](docs/screenshots/06-cart.png)        |          ![Checkout](docs/screenshots/07-checkout.png)          | ![Simulated payment](docs/screenshots/08-payment.png) |
|                         **Payment confirmed**                         |                    **Tracking**                     |                       **Tracking, later**                       |                                                       |
|    ![Payment confirmed](docs/screenshots/09-payment-confirmed.png)    | ![Order tracking](docs/screenshots/10-tracking.png) | ![Tracking progress](docs/screenshots/11-tracking-progress.png) |                                                       |

### Tablet and desktop

The same app adapts to the window. Phones get a bottom navigation bar, tablets a navigation rail, and desktop windows an extended rail. Content stays at a readable width, and lists become grids.

|                     Desktop: discover                      |                           Desktop: restaurants grid                           |
| :--------------------------------------------------------: | :---------------------------------------------------------------------------: |
| ![Desktop discover](docs/screenshots/desktop-discover.png) | ![Desktop restaurant grid](docs/screenshots/desktop-discover-restaurants.png) |
|              **Desktop: menu in two columns**              |                               **Desktop: dish**                               |
|  ![Desktop menu](docs/screenshots/desktop-restaurant.png)  |              ![Desktop dish](docs/screenshots/desktop-dish.png)               |

|                         Tablet: navigation rail and two-column grid                          |
| :------------------------------------------------------------------------------------------: |
| <img src="docs/screenshots/tablet-discover-restaurants.png" alt="Tablet layout" width="420"> |

## Features

**App (Flutter: Android, iOS, web, Windows, macOS, Linux)**

- **Adaptive layout.** The navigation bar, rail and extended rail switch by window size. Readable content widths and responsive grids give tablets and desktop windows a real layout, not a stretched phone screen.

- **Discovery.** Home feed with the active offer, cuisines with a gliding filter, popular dishes, "order again", and full-text search.
- **Menus.** Category chips follow the menu as you scroll. Dishes have required and optional choices, min/max rules, sold-out handling and a live price.
- **Cart.** One restaurant per cart, with a confirmation before replacing it. Totals come from the server, with promo codes and clear issue messages (sold out, closed, below the minimum). Guests get a server quote before signing in.
- **Checkout.**
  - Saved addresses and delivery instructions.
  - Retry-safe submission with an idempotency key.
  - If prices changed since the customer reviewed the total, the app explains and asks them to confirm again.
- **Payment.** A labelled simulated payment that can succeed, fail or be cancelled. Failed payments can be retried. Success is shown only after the server has verified the payment.
- **Tracking.** A timeline with real timestamps for the stages that have happened, and a progress bar. Updates arrive over Socket.IO, with polling as a fallback. Unpaid orders can be cancelled.
- **Account.** Sign-up and sign-in with token refresh, plus saved restaurants and dishes, addresses, in-app notifications and a profile.
- **Motion.** A token-based motion system: staggered entrances, a dish hero, the add-to-cart flight, a spring badge, rolling numbers and a painted success mark. All of it respects the OS reduce-motion setting and an in-app switch. See [docs/motion-system.md](docs/motion-system.md).
- **States.** Every screen has skeleton loading, empty and error states with retry.

**API (Node.js + TypeScript)**

- **Pricing on the server.** All arithmetic is in integer kobo, and line items are itemised (subtotal, delivery, service fee, discount, VAT). Prices sent by the client are ignored.
- **Orders.** Idempotent creation, enforced by a database unique key and safe under races. Item, option and address snapshots keep history correct after later edits.
- **Order states.** A state machine that checks which actor may make each transition, with a full timestamped history.
- **Payments.** A provider adapter. Orders are confirmed only by server-side verification or an HMAC-SHA512-signed, deduplicated webhook. A success with the wrong amount is recorded as a failure.
- **Security.**
  - Argon2id password hashing.
  - Hashed, rotating refresh tokens with reuse detection.
  - Helmet, a CORS allow-list, rate limits and Zod validation.
  - pino logging with redaction, and uniform error bodies that never leak internals.

## Stack

| Layer    | Technology                                                                                                                              |
| -------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Mobile   | Flutter 3.50 / Dart, Riverpod 3, go_router, Dio, flutter_secure_storage                                                                 |
| API      | Node.js 20+, TypeScript, Express 5, Zod                                                                                                 |
| Database | MySQL 8.4 via Prisma ORM and migrations                                                                                                 |
| Realtime | Socket.IO (private room per customer), with polling as the fallback                                                                     |
| Tests    | Vitest + Supertest against real MySQL; flutter_test with fake repositories                                                              |
| CI       | GitHub Actions: API checks; Flutter format, analyze and test; release builds for web, Android, iOS (unsigned), Windows, macOS and Linux |

## Getting started

Prerequisites: Node.js 20.19+, Docker Desktop and Flutter 3.50+.

### 1. API

```bash
cp .env.example .env          # then replace every "replace-with-..." value
npm install
npm run db:up                 # MySQL 8.4 on 127.0.0.1:3308 (+ quickbite_test database)
npm run db:deploy             # apply migrations
npm run db:seed               # 7 fictional restaurants, menus, photos, demo customer
npm run dev                   # API on http://localhost:4100/api/v1
```

### 2. App

```bash
cd mobile
flutter pub get
flutter run -d chrome --web-port 5180                                    # web
flutter run -d windows                                                   # Windows desktop
flutter run -d macos                                                     # macOS desktop
flutter run -d linux                                                     # Linux desktop
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:4100   # Android emulator
flutter run -d ios                                                       # iOS simulator
```

Each platform needs its usual Flutter toolchain. See [mobile/README.md](mobile/README.md) for per-platform prerequisites and release notes.

### Try it

1. Sign in as `demo@quickbite.test`, using the `SEED_DEMO_PASSWORD` you set in `.env`. You can also create a new account.
2. Open a restaurant, choose a dish's options and add it to the cart.
3. In the cart, try the promo code `WELCOME10`.
4. Check out and choose **Simulate successful payment**. You can also try **Simulate a declined payment**, then retry.
5. Watch the order move through the kitchen and delivery stages. Each stage lasts `DEMO_STAGE_SECONDS`.

## Quality checks

```bash
npm run check                 # prettier, eslint, tsc, 96 API tests, production build

cd mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test                  # 35 widget and unit tests
```

The API tests use a separate `quickbite_test` database and never touch development data. CI runs both suites on every push. See [docs/testing.md](docs/testing.md).

## Documentation

- [Architecture](docs/architecture.md): structure, the payment adapter, realtime, and the demo simulator
- [API reference](docs/api.md): endpoints, error codes, rate limits and the order state machine
- [Database](docs/database.md): schema and design decisions
- [Motion system](docs/motion-system.md): tokens, the motion inventory and reduced motion
- [Testing](docs/testing.md): what each test suite covers, and what isn't automated

## Known limitations

- **Simulated payments only.** A real provider would implement the existing `PaymentProvider` interface. That provider is not built.
- **Customer app only.** There is no restaurant or courier app. Order progress after payment comes from the demo simulator.
- **One API instance.** Realtime events use an in-process bus. Scaling out would need a shared Socket.IO adapter (for example Redis).
- **No push notifications.** Notifications are in-app only.
- **Limited device testing.** CI builds every platform: web, an Android APK, an unsigned iOS build, and Windows, macOS and Linux desktop. The builds are not run on devices there. The full ordering flow was verified in a browser at phone size. The browsing screens (discover, menu, dish) were also checked at tablet and desktop sizes. Store signing and packaging (MSIX, DMG, AppImage, App Store, Play Store) are not set up.
- **Fixed delivery details.** Delivery fees are fixed per restaurant, with no distance-based pricing. Delivery times are each restaurant's configured window, labelled "(est.)", not live estimates.

## Credits and license

Food photos are openly licensed images from Wikimedia Commons. See [server/public/food/CREDITS.md](server/public/food/CREDITS.md); some dishes use representative photos.

MIT. See [LICENSE](LICENSE).
