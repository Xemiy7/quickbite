# Motion system

QuickBite's motion should feel **quick, warm, and never in the way**. Every animation has a job: it shows where something came from, confirms an action, or keeps the user oriented while data loads. Nothing animates just to decorate, and no animation makes the user wait for content that is already available.

The code is in `mobile/lib/core/motion/`:

| File                  | Contents                                                                                                                       |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `motion.dart`         | Tokens (`QbDurations`, `QbCurves`, `QbSprings`), `MotionScope`, `context.reduceMotion`/`context.motion()`                      |
| `motion_widgets.dart` | `FadeSlideIn`, `StaggeredEntrance`, `Pressable`, `AnimatedNumberText`, `RollingCount`, `SpringBadge`, `Shimmer`, `SkeletonBox` |
| `cart_flight.dart`    | `CartFlight`: the add-to-cart thumbnail flight, plus `CartFlightAnchor` for the destination                                    |
| `success_mark.dart`   | `SuccessMark`: the painted payment-confirmed check mark                                                                        |

## Tokens

All durations, curves and springs come from these tokens. Screens don't hard-code timing.

| Duration token | ms  | Used for                                                     |
| -------------- | --- | ------------------------------------------------------------ |
| `quick`        | 140 | Taps, toggles, press feedback, colour changes                |
| `standard`     | 240 | Switchers, chips, number changes, tab changes, fades         |
| `emphasized`   | 420 | Entrances, the cart sheet rising                             |
| `flight`       | 620 | Add-to-cart flight                                           |
| `celebration`  | 900 | Payment success mark                                         |
| `launch`       | 750 | Brand reveal (runs while the session restores, adds no wait) |
| `staggerStep`  | 45  | Delay between list items; items after index 8 enter together |

| Curve        | Value                 | Used for                          |
| ------------ | --------------------- | --------------------------------- |
| `standard`   | `easeOutCubic`        | Default: fast start, soft landing |
| `emphasized` | `Cubic(0.2, 0, 0, 1)` | Entrances, hero moments, flight   |
| `exit`       | `easeInCubic`         | Things leaving the screen         |
| `progress`   | `easeInOutCubic`      | Progress fills                    |

| Spring  | Mass / stiffness / damping | Used for                                     |
| ------- | -------------------------- | -------------------------------------------- |
| `badge` | 1 / 520 / 16               | Cart badge pop: one small overshoot, settles |

## Motion inventory

| Moment                        | Where                                                 | What moves                                                                                                                              |
| ----------------------------- | ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Launch reveal                 | `launch_screen.dart`                                  | The brand mark scales from 0.6 to 1 and fades in while the stored session is checked                                                    |
| Onboarding and auth entrances | `onboarding_screen.dart`, `auth_screens.dart`         | Headline and form `FadeSlideIn`                                                                                                         |
| Skeleton loading              | Discover, Restaurant, Cart, shared `state_views.dart` | `Shimmer` sweeps over `SkeletonBox` shapes that match the real layout                                                                   |
| Staggered lists               | Discover, Search, Restaurant menu, Cart lines         | `StaggeredEntrance`: 45 ms steps, capped at 8 items so long lists never feel slow                                                       |
| Press feedback                | Restaurant and dish cards, the Discover search field  | `Pressable` scales to 0.97 in 140 ms                                                                                                    |
| Cuisine and category chips    | `gliding_chips.dart`                                  | The selected pill glides between chips (`AnimatedPositioned`)                                                                           |
| Menu category follow          | `restaurant_screen.dart`                              | Chips follow the menu as it scrolls; tapping a chip scrolls to the section                                                              |
| Dish hero                     | Card to `dish_screen.dart`                            | Shared-element `Hero` on the dish photo (tags are scoped by origin so two rails can't clash)                                            |
| Live price                    | Dish screen, cart, checkout (`PriceRow`)              | `AnimatedNumberText` counts to the new amount when options or quantity change                                                           |
| Quantity                      | `QuantityStepper`                                     | `RollingCount`: the digit rolls up or down                                                                                              |
| Add to cart                   | Dish screen to cart button                            | `CartFlight`: the photo arcs into the cart button in 620 ms, with a light haptic                                                        |
| Cart badge                    | `cart_button.dart`                                    | `SpringBadge` pops when the count increases. The badge subtracts items still in flight, so it ticks up when the photo lands, not before |
| Cart sheet                    | `/cart` route                                         | Rises 12% from below and fades in (`emphasized`); it is a layer over browsing, not a new place                                          |
| Other routes                  | Checkout, payment, tracking                           | Fade-through (`standard`)                                                                                                               |
| Tab bar                       | `app_shell.dart`                                      | The selected icon lifts with a scale; the indicator animates                                                                            |
| Favourite                     | `heart_button.dart`                                   | The heart pops to 1.25× and cross-fades between outline and filled                                                                      |
| Payment states                | `payment_screen.dart`                                 | `AnimatedSwitcher` between processing, success and failure                                                                              |
| Payment success               | `success_mark.dart`                                   | The disc springs in (`easeOutBack`), the ring sweeps, the check draws itself, and a small burst plays                                   |
| Tracking progress             | `order_tracking_screen.dart`                          | The progress bar fills to the reached stage over 900 ms (`emphasized`); stage dots change colour with `AnimatedContainer`               |
| Button busy                   | `PrimaryButton`                                       | The label cross-fades to a spinner, and the button is disabled while busy, which also blocks double taps                                |

## Reduced motion

`MotionScope` (above the whole app) combines two sources: the OS "remove animations" accessibility setting (`MediaQuery.disableAnimations`) and the in-app switch at **Profile → Reduce motion**, which is saved in preferences. When either is on:

- `context.motion(d)` returns `Duration.zero`, so implicit animations jump to their final state.
- `FadeSlideIn` and `StaggeredEntrance` show content immediately.
- `Shimmer` becomes a static placeholder.
- `CartFlight` is skipped and the item is added at once. `SpringBadge` doesn't pop.
- Page transitions and the launch reveal take zero time. The chip indicator jumps.
- `SuccessMark` shows its final frame without the burst.

State changes still happen. Only the movement is removed.

## Performance rules

- Animate transforms and opacity, not layout, wherever possible.
- Each `Shimmer` wraps a whole skeleton group with one controller and pauses off-screen through `TickerMode`.
- Entrance controllers run once and are disposed with their widgets.
- Staggers are capped, so a 50-item list starts as quickly as an 8-item one.
- Socket updates don't trigger animations directly. The screen re-renders from refreshed data, and implicit animations handle the change.

## Tests

`test/widgets/motion_test.dart` checks four behaviours:

1. Entrances animate when motion is allowed.
2. Content appears immediately with reduced motion.
3. The shimmer stands still with reduced motion.
4. The OS setting alone also reduces motion.

Other widget tests run with reduced motion on by default (`TestApp.pump(reduceMotion: true)`), so they are deterministic.

`tracking_test.dart` checks that the progress bar fills to the right fraction and moves forward when a new status arrives.
