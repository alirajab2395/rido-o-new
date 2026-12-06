# Firebase setup for Rido-O (real backend)

The app is fully wired for Firebase. What is still missing is the
Firebase project itself, because creating it needs a click in the
Firebase Console signed in as Rajab Ali (**dailyurducorner@gmail.com**).
Do these steps in order. Nothing here needs a password from the
developer — the client enters them personally.

## 1. Create the Firebase project

1. Open https://console.firebase.google.com/ (signed in as
   dailyurducorner@gmail.com).
2. Click **Add project** (or **Create a project**).
3. Project name: `Rido-O`. Click Continue.
4. Google Analytics: **OFF** (not needed). Click Create project.
5. Wait for "Your new project is ready", click Continue.
6. Note the **Project ID** (Project settings, e.g. `rido-o-xxxxx`).

## 2. Enable Phone Authentication (real SMS OTP)

1. Left menu **Build → Authentication → Get started**.
2. Tab **Sign-in method** → **Phone** → **Enable** → Save.
3. ⚠️ **Blaze / billing:** Phone Auth on new Firebase projects asks
   for the Blaze (pay-as-you-go) plan. Do NOT enable billing by
   yourself — Blaze is the service Aji named for paying Google for
   Maps + OTP. If Firebase asks for Blaze, stop and tell Aji: the
   OTP step needs his Blaze setup before real SMS codes can be sent.
   Until then the app refuses to fake a login (no demo code).

## 3. Create the Cloud Firestore database

1. Left menu **Build → Firestore Database → Create database**.
2. Start in **production mode**. Location: `asia-south1`
   (Mumbai — closest to Pakistan). Click Enable.
3. No collections needed yet — the app creates `users`, `drivers`,
   `rides`, `rideRequests`, `wallets`, `complaints`, `depositRequests`,
   `withdrawalRequests`, `sosEvents`, `notifications`, `settings`,
   `fuelPrices`, `referrals`, `auditLogs` itself.

## 4. Register the Android app and download the config

1. Project home → **Add app → Android** (the `</>` icon).
2. Android package name: `com.ridoo.app`. App nickname: `Rido-O`.
   (SHA-1 is not needed for Phone Auth in this setup.)
3. Click **Register app**, then **Download google-services.json**.
4. Put the file at `android/app/google-services.json` in the repo
   (it is git-ignored — never commit it anywhere public).
5. Click Next through the SDK steps (already in the app) → Continue.

## 5. Switch the app to real Firebase

1. In `android/app/build.gradle.kts`, uncomment:
   `id("com.google.gms.google-services")`
2. In `android/settings.gradle.kts`, uncomment the matching line in
   the `plugins` block.
3. In `lib/services/firebase_service.dart`, set `kUseFirebase = true`.
4. Commit + push to `main`. GitHub Actions builds a new release APK
   automatically — the OTP screen then sends real SMS codes
   (6-digit, Firebase Phone Auth).

## 6. Google Maps API key (real map instead of "Maps key needed")

1. Google Cloud Console → create/select the project → enable
   **Maps SDK for Android**, **Directions API**, **Geocoding API**.
2. Create an API key, restrict it to Android apps with package
   `com.ridoo.app` and to those three APIs.
3. Put the key in `android/app/src/main/AndroidManifest.xml`
   (meta-data `com.google.android.geo.API_KEY`).
4. Add it as the GitHub repository secret `GOOGLE_MAPS_API_KEY`
   (the workflow passes it as `--dart-define` for Directions).
5. Billing for Maps is paid via Blaze — only with Aji's approval.

## 7. Still missing after this (not part of Firebase)

- **Cloud Functions deploy** (`functions/`, Blaze plan required):
  `firebase deploy --only functions`.
- **Play Store upload** — Google Play Console developer account
  ($25 one-time) + release keystore + AAB (see BUILD_NOTES.md).
- **Admin account**: create the first admin in Firebase Auth
  (email + password) and set their `users/{uid}.role` to `admin`.
