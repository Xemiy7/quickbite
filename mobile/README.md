# QuickBite mobile

The Flutter client for QuickBite (Android, iOS and web). See the [project README](../README.md) for the full picture,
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
```

`API_BASE_URL` defaults to `http://localhost:4100`. Plain HTTP is only allowed in Android debug builds and, on iOS, only
to local-network hosts; point release builds at an HTTPS API.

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
