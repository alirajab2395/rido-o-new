# Rido-O — BUILD NOTES (brand-new app, from scratch)

Built 6 December 2026 in `~/workspace/rido-o-new/`. This is a
COMPLETE REWRITE. Nothing was copied from the old app
(`~/workspace/rido-o`, repo `alirajab2395/rido-o`) — that code is
off limits and was not touched. Nothing here has been pushed,
committed to any remote, or deployed to any cloud project.

## What was built

A complete Flutter project (44 files, ~10,800 lines):

- `pubspec.yaml` — name `rido_o`, version 1.0.0+1, sdk ^3.5.0.
  Firebase deps match the versions already proven to resolve in CI
  (firebase_core ^5.2.0, firebase_auth ^7.1.0, cloud_firestore
  ^7.2.0); firebase_storage ^14.1.0 and firebase_messaging ^17.1.0
  were checked against pub.dev (both require firebase_core ^5.1.0).
  Also: google_maps_flutter ^2.20.1, geolocator ^14.1.2,
  shared_preferences, url_launcher, http, intl, image_picker.
- `lib/models.dart` (936 lines) — all Firestore data classes
  (users, drivers, rideRequests/offers, rides, wallet transactions,
  saved places, complaints, deposits, withdrawals, SOS, settings)
  plus `VehicleType` fares: Bike/Scooty 60+30, Rickshaw 80+40,
  Car Mini 120+60, Car Sedan 150+100.
- `lib/services/fare_service.dart` — the ONLY fare/commission
  logic: suggested = base + perKm x road distance, surge first
  (off by default), then minimum fare Rs 150, then round UP to
  nearest Rs 10; offer floor 70% of suggested (rounded up to
  Rs 10); commission = settings value, default **20%**.
- `lib/services/location_service.dart` — real GPS, Google
  Directions API (road distance/ETA/polyline), Geocoding search,
  geohash, polyline decoder. Key via
  `--dart-define=GOOGLE_MAPS_API_KEY=<key>`.
- `lib/services/firebase_service.dart` (1,057 lines) — the only
  class that talks to Firebase: Phone Auth, Firestore CRUD,
  Storage uploads, FCM, and transactions for atomic offer accept
  and ride completion with commission (ledger always matches
  balance). `kUseFirebase = false` until google-services.json
  exists; until then every call throws a clear error instead of
  faking success.
- `lib/screens/` (25 files, ~7,550 lines) — splash, login, OTP
  (6 boxes, real Firebase Phone Auth), rider home/offers/active
  ride/rating/history/profile/notifications/saved places/SOS/help/
  privacy, driver register/home/radar/trip/earnings/wallet/deposit/
  withdraw, admin dashboard/drivers/rides/complaints/settings
  (incl. deposit + withdrawal review, SOS alerts, wallet
  adjustments, audit log, CSV export).
- `lib/state.dart` — AppState + saved login session
  (SharedPreferences: role + uid restored on launch).
- `lib/theme.dart`, `lib/widgets.dart` — black + yellow #FFC400,
  big tap targets, real Google Map widget (honest "Maps key
  needed" state when the key is missing — never a fake map).
- `android/` — applicationId `com.ridoo.app`, minSdk 21 (incl.
  32-bit phones), location/call/foreground-service permissions,
  Maps key placeholder in the manifest, google-services plugin
  commented until google-services.json exists.
- `.github/workflows/build-apk.yml` — cloud build: Java 17,
  Flutter 3.50.2, `flutter analyze`, `flutter build apk --release`
  (Maps key from the `GOOGLE_MAPS_API_KEY` repo secret),
  artifact `rido-o-release-apk`. Triggers: push to main,
  workflow_dispatch.
- `functions/` — minimal Cloud Functions: FCM push on new ride
  requests, weekly bonus job (Mondays, Asia/Karachi). NOT deployed.
- `FIREBASE_SETUP.md`, `README.md`, this file.

## Design decisions (deliberate)

- **Real, not demo:** no demo OTP code anywhere (OTP screen calls
  Firebase `verifyPhoneNumber`; without Firebase it errors
  honestly). No hardcoded drivers, rides, offers, balances,
  ratings, places or plates. Nothing is seeded.
- **One source of truth:** fares live in `VehicleType`, commission
  in `Settings.commissionPct` (default 20%), fare maths only in
  `FareService`. No duplicated constants.
- **Transactions:** accepting an offer and completing a ride run
  inside Firestore transactions (first valid acceptance wins;
  commission + ledger + ride state change atomically).
- **No composite indexes needed:** list queries that combine a
  `where` with ordering are sorted client-side instead.
- **Women-only:** gender captured at registration; female riders
  see the switch; requests go to female drivers first; 60-second
  male-fallback dialog with the three buttons; female-driver badge;
  driver toggle.
- **Driver online gate:** approved + not suspended + wallet >=
  minimum balance, else a message with a Deposit button.
- **Deposit is bank transfer only** (Rs 100–50,000, slip upload
  required). Withdrawal puts the amount on hold
  (balance minus minimum). Admin approve/reject with reasons;
  every money/admin action writes an audit log.

## Verification performed (this machine)

- All 44 files present; line counts checked.
- No duplicate class names; every import resolves; every screen
  class referenced by another file exists.
- Dart-aware brace/paren/bracket balance: clean in all files.
- Grep: no `1234`/`123456` OTP, no `TODO`, no "Map preview",
  no `* 0.9`, no `LEA-`/`GB-` plates, no hardcoded driver names,
  no `new FirebaseService()`. (One false positive: the geohash
  base32 alphabet `0123456789bcdefghjkmnpqrstuvwxyz` contains the
  substring "1234" — it is not an OTP code.)
- Cross-checked that every Firebase/Fare/Location method called
  from a screen is defined in its service.

## NOT verified — must happen before calling this done

- **The code has NEVER been compiled.** No Flutter/Dart/Java on
  this machine (`which flutter dart java` returns nothing).
  First compile must run in GitHub Actions (`flutter analyze` +
  `flutter build apk --release`). Fix whatever it flags.
- **Open check for the compile pass:** confirm `DriverHomeScreen`
  handles a signed-in driver with no driver profile yet by
  sending them to registration (splash routes role `driver`
  straight to the driver home).
- `assets/` is empty: **drop the real logo at
  `assets/logo.png`** (black square, yellow ride-o wheel) before
  building. The splash screen falls back to text if it is missing.

## Deliberately left for the user (cannot be done here)

- Firebase project "Rido-O" (Console, signed in as
  dailyurducorner@gmail.com), Phone Auth, Firestore `asia-south1`,
  Android app `com.ridoo.app`, `google-services.json`,
  then set `kUseFirebase = true` (see FIREBASE_SETUP.md).
- **Blaze billing approval** (Phone Auth / Functions / Maps cost
  money) and the Google Maps API key (manifest + repo secret
  `GOOGLE_MAPS_API_KEY`). Do NOT enable without his approval.
- Cloud Functions deploy: `firebase deploy --only functions`
  (Blaze required).
- First admin account: create in Firebase Auth (email + password),
  set `users/{uid}.role` to `admin`.
- Release keystore + signing config + AAB, Play Store developer
  account ($25), Play Store location declaration.
- Content still missing: company bank details, support phone +
  WhatsApp numbers, per-vehicle minimum fares (currently a flat
  Rs 150 for all vehicles), weekly bonus target/amount, surge
  windows, Punjab transport route-permit confirmation.
- Language: the UI is English in v1; the Profile language
  dropdown stores the preference, full Urdu strings are a
  follow-up.
- Trip sharing sends a WhatsApp ride summary (no invented URL);
  a public live-tracking page needs Firebase Hosting (follow-up).
- Radar offer ETA shows 5 minutes until the Directions-based ETA
  is wired (marked in code).

## Exact next steps to the first APK

1. Create a NEW GitHub repository for this app (do NOT reuse
   `alirajab2395/rido-o` — old code is off limits). Give the Muse
   GitHub App write access to the new repo (the old repo's
   installation returned 403 on push — fix repo selection first).
2. Push this directory to the new repo's `main` branch.
3. GitHub Actions builds the release APK automatically; download
   the `rido-o-release-apk` artifact.
4. Do the Firebase steps above, set `kUseFirebase = true`, add
   the Maps key, push again — the next APK has real OTP + live map.
5. Install on a real phone and run the acceptance flows (SRS §17):
   OTP login, driver registration + admin approval, full ride,
   commission, deposit/withdraw, women-only fallback, SOS.
6. Pilot with 10–20 real drivers in Chakwal before public launch.
