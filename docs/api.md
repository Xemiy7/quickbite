# API reference

Base URL: `http://localhost:4100/api/v1` (port from `PORT`). Food photos are served from `/static/food/<slug>.jpg`.

## Conventions

- **Auth**: send `Authorization: Bearer <accessToken>` on routes marked 🔒.
- **Successful responses** wrap their payload: `{ "data": ... }`.
- **Paginated lists** also return `meta: { page, pageSize, total, totalPages }`. Query with `?page=1&pageSize=20`; `pageSize` can be at most 50.
- **Money** is a decimal string in naira with two places (`"4500.00"`). The server computes in integer kobo.
- **Errors** have one shape:

  ```json
  { "error": { "code": "PRICE_CHANGED", "message": "Human-readable text", "details": {}, "requestId": "…" } }
  ```

  Unexpected failures return `INTERNAL_ERROR` with a generic message. Stack traces, SQL and file paths are never sent.

| Status | Codes                                                                                                                                                                                                                 |
| ------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 400    | `VALIDATION_ERROR` (`details` holds field errors)                                                                                                                                                                     |
| 401    | `UNAUTHENTICATED`, `INVALID_CREDENTIALS`, `SESSION_EXPIRED`, `INVALID_SIGNATURE`                                                                                                                                      |
| 403    | `FORBIDDEN`                                                                                                                                                                                                           |
| 404    | `NOT_FOUND` (also returned for another customer's order, so ids can't be probed)                                                                                                                                      |
| 409    | `EMAIL_TAKEN`, `CART_EMPTY`, `CART_RESTAURANT_MISMATCH`, `ITEM_UNAVAILABLE`, `RESTAURANT_UNAVAILABLE`, `MIN_ORDER_NOT_MET`, `PROMO_INVALID`, `PRICE_CHANGED`, `INVALID_TRANSITION`, `PAYMENT_NOT_ALLOWED`, `CONFLICT` |
| 413    | `PAYLOAD_TOO_LARGE`                                                                                                                                                                                                   |
| 429    | `RATE_LIMITED`                                                                                                                                                                                                        |

## Rate limits (per client IP)

| Scope                 | Window | Max                   |
| --------------------- | ------ | --------------------- |
| Register / login      | 15 min | `AUTH_RATE_LIMIT_MAX` |
| Search                | 1 min  | 60                    |
| Payments and webhooks | 15 min | 60                    |
| Everything else       | 15 min | 3000                  |

## Health

| Method | Path      | Notes                                                   |
| ------ | --------- | ------------------------------------------------------- |
| GET    | `/health` | Liveness plus a database ping (503 when the DB is down) |

## Auth

| Method | Path             |     | Notes                                                                                            |
| ------ | ---------------- | --- | ------------------------------------------------------------------------------------------------ |
| POST   | `/auth/register` |     | `{ name, email, password, phone? }`, returns 201 with `{ user, accessToken, refreshToken, ... }` |
| POST   | `/auth/login`    |     | `{ email, password }`                                                                            |
| POST   | `/auth/refresh`  |     | `{ refreshToken }` rotates both tokens. Reusing an old refresh token revokes the session         |
| POST   | `/auth/logout`   | 🔒  | 204                                                                                              |
| GET    | `/auth/me`       | 🔒  | Current profile                                                                                  |
| PATCH  | `/auth/me`       | 🔒  | `{ name?, phone? }`                                                                              |

## Catalog (public; signed-in callers get personalised extras)

| Method | Path               | Notes                                                                            |
| ------ | ------------------ | -------------------------------------------------------------------------------- |
| GET    | `/config`          | Currency, fee rules and whether payments are simulated                           |
| GET    | `/cuisines`        |                                                                                  |
| GET    | `/home`            | Featured restaurants, popular dishes, active offer; "order again" when signed in |
| GET    | `/restaurants`     | Paginated. `?cuisine=<slug>&q=<text>`                                            |
| GET    | `/restaurants/:id` | Restaurant with categorised menu                                                 |
| GET    | `/menu-items/:id`  | Dish with option groups (single/multiple, min/max, defaults, availability)       |
| GET    | `/search`          | Paginated restaurants and dishes. `?q=<text>`                                    |

## Addresses 🔒

| Method | Path             | Notes                                      |
| ------ | ---------------- | ------------------------------------------ |
| GET    | `/addresses`     |                                            |
| POST   | `/addresses`     | 201. The first address becomes the default |
| PATCH  | `/addresses/:id` | Any field, including `isDefault: true`     |
| DELETE | `/addresses/:id` | 204                                        |

## Favourites 🔒

| Method | Path                                | Notes                                                        |
| ------ | ----------------------------------- | ------------------------------------------------------------ |
| GET    | `/favourites`                       | Saved restaurants and dishes with their current details      |
| GET    | `/favourites/ids`                   | Lightweight id sets, used to draw heart states               |
| POST   | `/favourites`                       | `{ targetType: "restaurant" \| "menu_item", targetId }`, 201 |
| DELETE | `/favourites/:targetType/:targetId` | 204                                                          |

## Cart

| Method | Path          |     | Notes                                                                              |
| ------ | ------------- | --- | ---------------------------------------------------------------------------------- |
| GET    | `/cart`       | 🔒  | Server-priced cart with totals and any `issues`. `?promoCode=`                     |
| PUT    | `/cart`       | 🔒  | Replaces the cart (see below). Client prices are never accepted                    |
| DELETE | `/cart`       | 🔒  | 204                                                                                |
| POST   | `/cart/quote` |     | Same body as PUT and the same priced response, without saving. Used before sign-in |

```json
{
  "restaurantId": "…",
  "items": [{ "menuItemId": "…", "quantity": 2, "choiceIds": ["…"], "note": "No onions" }],
  "promoCode": "WELCOME10"
}
```

Totals come back as separate lines: `subtotal`, `deliveryFee`, `serviceFee` (basis points of the discounted subtotal, capped), `discount`, `tax` (VAT) and `total`.

## Orders 🔒

| Method | Path                  | Notes                                                                              |
| ------ | --------------------- | ---------------------------------------------------------------------------------- |
| POST   | `/orders`             | Creates a `pending_payment` order from the saved cart (see below)                  |
| GET    | `/orders`             | Paginated. `?scope=active\|past\|all`                                              |
| GET    | `/orders/:id`         | Items, totals, address snapshot, status history, payment, `canCancel`, `canPay`    |
| POST   | `/orders/:id/cancel`  | Only before payment succeeds. Otherwise 409 `INVALID_TRANSITION`                   |
| POST   | `/orders/:id/reorder` | Rebuilds the cart from a past order at today's prices, reporting unavailable items |

```json
{
  "idempotencyKey": "9b1f0c2e-6a3d-4f41-9a0e",
  "addressId": "…",
  "deliveryInstructions": "Gate code 4412",
  "promoCode": "WELCOME10",
  "expectedTotal": "6062.50"
}
```

- `idempotencyKey` must be 16 to 64 letters, digits or dashes. Repeating a request with the same key returns the original order with status 200, never a second order. This also holds for concurrent duplicates.
- If the server total differs from `expectedTotal`, nothing is created. The response is 409 `PRICE_CHANGED` and carries the refreshed cart.

### Order status machine

| From                                                                | To                             | Allowed actor                   |
| ------------------------------------------------------------------- | ------------------------------ | ------------------------------- |
| `pending_payment`                                                   | `confirmed` / `payment_failed` | payment_provider                |
| `pending_payment`                                                   | `cancelled`                    | customer, system                |
| `payment_failed`                                                    | `pending_payment`              | customer (retry)                |
| `payment_failed`                                                    | `confirmed`                    | payment_provider (late success) |
| `payment_failed`                                                    | `cancelled`                    | customer, system                |
| `confirmed`                                                         | `accepted`                     | restaurant                      |
| `accepted`                                                          | `preparing`                    | restaurant                      |
| `preparing` → `ready_for_pickup` → `out_for_delivery` → `delivered` |                                | restaurant                      |
| `confirmed` / `accepted`                                            | `cancelled`                    | restaurant, system              |

`delivered` and `cancelled` are terminal. Every transition is stored in `OrderStatusHistory` with its actor, note and timestamp.

## Payments

| Method | Path                                 |     | Notes                                                                                                                               |
| ------ | ------------------------------------ | --- | ----------------------------------------------------------------------------------------------------------------------------------- |
| POST   | `/payments/initialize`               | 🔒  | `{ orderId }`. 201 with `{ reference, provider: "demo", isSimulated: true, ... }`                                                   |
| GET    | `/payments/:reference/verify`        | 🔒  | Server-side verification with the provider. Confirms the order on success                                                           |
| POST   | `/payments/demo/:reference/complete` | 🔒  | **Demo only.** `{ outcome: "success" \| "failed" \| "cancelled" }`, returns 202. The provider then sends a signed webhook           |
| POST   | `/webhooks/payment`                  |     | Raw JSON body; `x-quickbite-signature` is HMAC-SHA512 (hex) over the raw body using `DEMO_WEBHOOK_SECRET`. Deduplicated by event id |

Payment references look like `QBPAY_` followed by 20 hex characters.

A success with a different amount or currency from the order is recorded as a failure.

## Notifications 🔒

| Method | Path                      | Notes                   |
| ------ | ------------------------- | ----------------------- |
| GET    | `/notifications`          | Paginated, newest first |
| POST   | `/notifications/:id/read` | 204                     |
| POST   | `/notifications/read-all` | 204                     |

## Realtime

Socket.IO at path `/realtime` on the API origin.

1. Connect with `auth: { token: <accessToken> }`. Connections with a missing or invalid token are refused.
2. The server emits `order:status` with `{ orderId, reference, status, at }`, only to the order's owner.
3. Treat each event as a signal to refetch `GET /orders/:id`.
