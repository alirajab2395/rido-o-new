# Rido-O Admin

Separate admin-only Flutter app for the Rido-O ride service (Chakwal
district). This is NOT the passenger/driver app — it contains only the
admin system, so it can be installed on the owner's and managers'
phones only.

- **Package:** `com.ridoo.admin` — display name **Rido-O Admin**
- **Login:** email + password only. No anonymous sign-in, no
  passenger/driver buttons. After sign-in the Firestore document
  `users/{uid}` is fetched and the role must be `admin`; anyone else
  is signed straight back out ("This account is not an admin.").
- **Who can use it:** only users whose Firestore `users/{uid}.role`
  is `admin`. To appoint a manager: create their email/password
  account in Firebase Auth and set their `users/{uid}` document
  `role` to `admin`. To remove one, set the role back to `rider`
  or `driver`.
- **Backend:** same Firebase project `rido-o` and Firestore as the
  main app. Same rules apply — the admin screens read/write through
  the same `FirebaseService`.

## Admin features (copied from the main app's admin screens)

- **Dashboard** (`lib/screens/admin_dashboard.dart`): live stats,
  7-day rides chart, recent rides; review queues for deposits,
  withdrawals, SOS alerts and wallet adjustments.
- **Drivers** (`admin_drivers.dart`): Pending / Approved / Suspended /
  Rejected tabs; open a driver to see documents and correct vehicle
  category or gender (admin correction only), then approve, reject,
  suspend or reinstate.
- **Rides** (`admin_rides.dart`): full ride history with state and
  date filters, search by ride / passenger / driver, export the
  filtered list as CSV to the clipboard.
- **Settings** (`admin_settings.dart`): every business setting —
  commission, surge, min wallet balance (Bike / Car), request and
  offer expiry, search and radar radius.
- **Complaints** (`admin_complaints.dart`): complaint inbox with
  status filter; open a complaint, read the full text, change its
  status and leave admin notes.

No passenger or driver screens are included (no booking, radar,
offers, registration or wallet screens).

## Before the first APK build

1. **Firebase:** register the Android app `com.ridoo.admin` in the
   Firebase project `rido-o` and download the NEW
   `google-services.json` that includes it.
2. **GitHub secret:** replace the repo secret `GOOGLE_SERVICES_JSON`
   with the new file (base64-encoded). The current secret only
   covers `com.ridoo.app` and will NOT work for this app.
3. **Workflow:** upload `.github/workflows/build-admin-apk.yml` to
   the repo via the GitHub web UI (workflow files cannot be pushed
   via the API).
4. The build is debug-signed for testing (same as the main app).
   A real release keystore is still needed before any Play Store
   upload.

## Local checks

```sh
cd rido-o-admin
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
```

Local `flutter build apk` does not run in this sandbox (Gradle is
blocked there); the APK is built by the GitHub Actions workflow.
