# QuickBite mobile

The Flutter client for QuickBite: one codebase for Android, iOS, web, Windows, macOS and Linux. See the [project README](../README.md) for the full picture,
and [docs/motion-system.md](../docs/motion-system.md) for the animation system.

## Run

Start the API first (from the repository root: `npm run db:up && npm run db:deploy && npm run db:seed && npm run dev`).

```bash
cd mobile
flutter pub get

# Web (the API allows http://localhost:5180 by default)
flutter run -d chrome --web-port 5180

# Android emulator: the host machine is 10.0.2.2
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:4100

# iOS simulator
flutter run -d ios

# Desktop
flutter run -d windows   # needs Visual Studio with "Desktop development with C++"
flutter run -d macos     # needs Xcode
flutter run -d linux     # needs clang, cmake, ninja-build, pkg-config, libgtk-3-dev, libsecret-1-dev
```

Session tokens use each platform's secure store: Keychain (iOS and macOS), Android Keystore, Windows Credential Manager and libsecret on Linux. On the web they go to browser storage. The macOS app is sandboxed, with only the outgoing-network entitlement added.

`API_BASE_URL` defaults to `http://localhost:4100`. Plain HTTP is allowed only in Android debug builds and, on iOS and
macOS, only to local-network hosts. Point release builds at an HTTPS API.

## Layouts

`lib/core/layout/adaptive.dart` defines three window classes:

| Window class | Width        | Navigation                     |
| ------------ | ------------ | ------------------------------ |
| Compact      | under 600 px | Bottom navigation bar          |
| Medium       | 600–999 px   | Navigation rail with labels    |
| Expanded     | 1000 px and up | Extended rail with the brand |

Forms and order screens are centred at 680 px. Browsing screens go up to 1180 px and lay cards out in 340 px grid columns.
The page keeps its full width, so the whole window scrolls with a mouse wheel.

## Check

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Layout

```
lib/
  app.dart, main.dart       app root, ProviderScope (automatic retries off: screens own retry UX)
  core/                     theme tokens, motion system, networking, storage, routing, shared widgets
  features/<feature>/
    data/                   models and repositories (HTTP via ApiClient)
    application/            Riverpod providers and controllers
    presentation/           screens and widgets
test/
  support/                  fakes for every repository + fictional fixtures
  unit/, widgets/           unit and widget tests
```
