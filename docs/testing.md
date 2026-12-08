# Testing

There are three layers of tests:

- **API tests** run against a real MySQL database.
- **Flutter widget and unit tests** use fake repositories.
- **A manual browser walkthrough** of the full flow, run against the live API, is used before each release.

CI runs the first two on every push (`.github/workflows/ci.yml`).

## API: 96 tests (Vitest + Supertest)

```bash
npm run db:up          # once: MySQL with the quickbite_test database
npm test               # from the repository root
npm run check          # prettier + eslint + tsc + tests + production build
```

The tests use `TEST_DATABASE_URL`, a separate `quickbite_test` database. A global setup applies migrations, and each suite resets its tables, so development data is never touched.

| File                        | Covers                                                                                                                                                                                                                                                     |
| --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `unit/pricing.test.ts`      | Exact decimal-to-kobo conversion, rounding, option deltas, itemised fees and VAT, the service fee cap, promo minimum and cap, option-selection rules (required, single, max, unavailable, duplicates)                                                      |
| `unit/stateMachine.test.ts` | The happy path with the right actors. Customers can never advance or deliver an order. Only the provider confirms payment. Retry after a failure. No skipping or going backwards. Terminal states. No customer cancellation once the kitchen has the order |
| `api/auth.test.ts`          | Registration validation, duplicate email, uniform sign-in errors, `SESSION_EXPIRED`, refresh rotation and reuse revocation, sign-out, profile edits, no internals in errors                                                                                |
| `api/account.test.ts`       | Addresses (one default, kept through changes and deletes; validation), and favourites (idempotent, private, removable)                                                                                                                                     |
| `api/catalog.test.ts`       | Config, cuisines, the home feed, pagination, filters, menus by id or slug, dish options, literal search, signed-in "order again", JSON 404                                                                                                                 |
| `api/cart.test.ts`          | Server pricing that ignores client prices, sold-out items and invalid options, promos, one restaurant per cart, quantity validation, closed restaurants and minimum order, privacy, guest quotes                                                           |
| `api/orders.test.ts`        | Snapshots, idempotency (repeat and concurrent race), empty, unavailable and `PRICE_CHANGED` refusals, promos, validation, owner-only access (404), active and past filters, cancelling once, reorder                                                       |
| `api/payments.test.ts`      | Simulated initialise and reuse, no confirmation before verification, success, failure and retry, cancel, bad or missing signatures, replayed webhooks, amount mismatch, privacy, late success after cancel flagged for refund, notifications               |
| `api/tracking.test.ts`      | The demo simulator advances one stage per tick with honest history, never early and never for unpaid orders. Realtime events go only to the order's owner, and connections need a valid token                                                              |

## Mobile: 35 tests (flutter_test)

```bash
cd mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

`test/support/harness.dart` provides `TestApp`, which wraps a screen or a full router in a `ProviderScope`. Every repository is replaced by a fake from `support/`, using fictional data from `fixtures.dart`, so the tests need no network. Motion is reduced by default to keep them deterministic.

| File                                 | Tests | Covers                                                                                                                                                                                                                                  |
| ------------------------------------ | ----: | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `unit/money_and_selection_test.dart` |     7 | Kobo parsing and formatting, and `DishSelection`: no paid choice preselected without a default, price and label, single-choice rules, maximums and unavailable choices                                                                  |
| `unit/order_updates_test.dart`       |     2 | No socket is opened when the screen is disposed while the token is still being read, and no socket is opened without a session                                                                                                          |
| `widgets/auth_test.dart`             |     5 | Sign-in validation, the server error message, success, expired-session sign-out, new-password rules                                                                                                                                     |
| `widgets/discover_test.dart`         |     3 | Skeleton, then the feed; cuisine filter; error with a working retry                                                                                                                                                                     |
| `widgets/dish_and_cart_test.dart`    |     6 | A required choice before adding; unavailable extras and sold-out dishes; the replace-cart dialog; empty cart; quantity changes and server totals; checkout blocked with a retry when pricing fails                                      |
| `widgets/checkout_flow_test.dart`    |     1 | Cart → sign in → checkout, then back to the cart (regression test)                                                                                                                                                                      |
| `widgets/tracking_test.dart`         |     1 | Recorded stages only, the progress bar fill fraction and height, the simulated-steps label, a live update moving the bar                                                                                                                |
| `widgets/motion_test.dart`           |     4 | Entrances animate; reduced motion (in-app and OS) shows content at once; shimmer stands still                                                                                                                                           |
| `widgets/adaptive_layout_test.dart`  |     6 | Bottom bar on phones, labelled rail on tablets (with the content width beside it), extended rail on desktop; restaurant grid on desktop and list on phones (mutation-checked); `ResponsiveGrid` rows; centred padding and column counts |

Several of these tests were written for bugs found in real use and checked by mutation: the test was confirmed to fail with the fix reverted. Examples are the progress bar that never filled and sign-in staying open over the cart.

## Browser walkthrough

Before the screenshots in the README were taken, the release web build (`flutter build web`) was driven end to end against the live API with Playwright, through Flutter's semantics tree:

- onboarding
- discover
- restaurant
- dish options
- add to cart
- cart
- sign-in mid-checkout
- checkout
- simulated payment
- live tracking

The run checked for page errors and confirmed that Socket.IO frames arrived. The script isn't part of the repository because it depends on a local browser. The steps are in the README's "Try it" section.

## What isn't automated

- **Native devices.** CI builds every platform: web, a debug APK, an unsigned iOS build, and Windows, macOS and Linux release builds, which are uploaded as workflow artifacts for 7 days. None of them is launched on a device, emulator or desktop session there.
- **Visual regression.** There are no golden tests yet.
- **Load testing** of the API and the socket server.
