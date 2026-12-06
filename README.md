# Rido-O — Chakwal Ki Apni Ride

Brand-new Flutter app (v1) for Chakwal district, Pakistan. One app,
three roles: Rider, Driver, Admin. Real Firebase backend — no demo
data, no demo OTP, no placeholder map.

## What is inside

- `lib/main.dart` — entry point, role-based home.
- `lib/models.dart` — all Firestore data classes + vehicle fares.
- `lib/services/` — Firebase (auth/Firestore/Storage/FCM),
  fare engine, location + Directions.
- `lib/screens/` — splash, login, OTP, rider, driver and admin screens.
- `lib/state.dart` — app state + saved login session.
- `lib/theme.dart`, `lib/widgets.dart` — black + yellow #FFC400 brand.
- `functions/` — Cloud Functions (FCM on new requests, weekly bonus).
- `.github/workflows/build-apk.yml` — cloud release APK build.

## Logo

The app references `assets/logo.png` (the black square with the
yellow ride-o wheel logo). **Drop the real logo file there before
building** — no logo binary is committed here.

## Build

```sh
flutter pub get
flutter analyze
flutter build apk --release \
  --dart-define=GOOGLE_MAPS_API_KEY=<key>
```

The APK is also built automatically by GitHub Actions on every
push to `main` (artifact: `rido-o-release-apk`). The Maps key must
be stored as the repository secret `GOOGLE_MAPS_API_KEY`.

## First run checklist

See `FIREBASE_SETUP.md` (Firebase project, Phone Auth, Firestore,
google-services.json, Maps key) and `BUILD_NOTES.md` (what is done,
what still needs the user, and what was never compiled here).
