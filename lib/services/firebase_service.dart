import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models.dart';
import 'fare_service.dart';
import 'location_service.dart';

/// The ONLY class that talks to Firebase.
/// Every screen goes through here — no screen touches Firestore,
/// Auth, Storage or Messaging directly.
///
/// REAL backend, not a demo:
/// - OTP is Firebase Phone Auth (6-digit SMS codes). There is no
///   hardcoded code anywhere. If Firebase is not configured yet,
///   every call throws a clear error instead of faking success.
/// - All lists come from Firestore. Nothing is seeded.
/// - Accepting an offer and completing a ride (with commission)
///   run inside Firestore transactions so two drivers can never
///   win the same ride and the ledger always matches the balance.
class FirebaseService {
  /// Set to true only after google-services.json is in place
  /// (see FIREBASE_SETUP.md). Until then the app refuses to
  /// pretend Firebase works.
  static const bool kUseFirebase = true;

  // Lazy getters, NOT field initializers: Firebase*.instance calls
  // Firebase.app(), which throws before Firebase.initializeApp().
  // The service is constructed at app start (via top-level appState)
  // while Firebase is still unconfigured (kUseFirebase = false),
  // so eager fields crashed main() before runApp() ever ran and the
  // app showed only a black screen. Every use goes through
  // _requireFirebase() first, so these are only read when Firebase
  // is actually ready.
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseStorage get _storage => FirebaseStorage.instance;

  bool _initialized = false;

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    if (!kUseFirebase) return;
    await Firebase.initializeApp();
    _initialized = true;
  }

  void _requireFirebase() {
    if (!kUseFirebase || !_initialized) {
      throw StateError(
        'Firebase is not configured yet. Create the Firebase project '
        '"Rido-O", add google-services.json and set kUseFirebase = true '
        '(see FIREBASE_SETUP.md). Real SMS OTP needs the Firebase project.',
      );
    }
  }

  // ------------------------------------------------------------------
  // Auth — sign-up is OTP + password (12 Dec 2026): an SMS code is
  // sent to the +92 number and the account is only created after
  // the code is verified. The password stays, so login remains
  // phone + password. The phone credential and the email/password
  // credential are linked on ONE Auth user (see
  // [completeOtpSignup]), and accounts created before OTP existed
  // (synthetic email only) keep working.
  // ------------------------------------------------------------------

  /// OTP sign-up switch. TEMPORARILY OFF (12 Dec 2026, owner's
  /// instruction: "filhal OTP hata do, main baqi app check kar
  /// lun, iska baad mein laga lein ge"): Firebase Phone Auth
  /// currently fails with BILLING_NOT_ENABLED because Google
  /// payment-method verification is still pending, so sign-up
  /// goes straight to phone + password (synthetic email) with no
  /// SMS code. The whole OTP flow (otp_verify.dart, [sendOtp],
  /// [completeOtpSignup]) is kept intact — once billing
  /// verification is done, set this back to true to re-enable
  /// OTP sign-up with this one-line change.
  static const bool kOtpEnabled = false;

  User? get currentUser {
    _requireFirebase();
    return _auth.currentUser;
  }

  /// Anonymous sign-in (no SMS code). The uid identifies the user
  /// in Firestore; the phone number is stored on the user doc.
  Future<UserCredential> signInAnonymously() async {
    _requireFirebase();
    return _auth.signInAnonymously();
  }

  /// Email + password sign-in (passengers, drivers).
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _requireFirebase();
    return _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  /// Phone + password login for passengers and drivers. The app
  /// uses a synthetic email derived from the phone number
  /// (e.g. 923007654321@ridoo.app) for the password credential;
  /// sign-up additionally verifies the number with an SMS OTP.
  static String syntheticEmail(String digits10) => '92$digits10@ridoo.app';

  /// Sends a 6-digit SMS OTP to [phoneNumber] (full +92 number)
  /// through Firebase Phone Auth. Exactly one of the callbacks
  /// reports the outcome: [verificationCompleted] on Android
  /// auto-verification, [codeSent] when the SMS is on its way
  /// (with the verification id and a resend token), or
  /// [verificationFailed] with a clear error. There is no
  /// hardcoded code anywhere.
  Future<void> sendOtp({
    required String phoneNumber,
    required void Function(PhoneAuthCredential credential)
        verificationCompleted,
    required void Function(FirebaseAuthException error) verificationFailed,
    required void Function(String verificationId, int? resendToken) codeSent,
    required void Function(String verificationId) codeAutoRetrievalTimeout,
    int? forceResendingToken,
  }) async {
    _requireFirebase();
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      forceResendingToken: forceResendingToken,
      verificationCompleted: verificationCompleted,
      verificationFailed: verificationFailed,
      codeSent: codeSent,
      codeAutoRetrievalTimeout: codeAutoRetrievalTimeout,
    );
  }

  /// Builds the phone credential from the code the user typed.
  static PhoneAuthCredential phoneCredential({
    required String verificationId,
    required String smsCode,
  }) {
    return PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );
  }

  /// Clear English message for an Auth failure, so screens never
  /// show a raw Firebase code to the user.
  static String friendlyAuthError(Object error) {
    if (error is StateError) return error.message;
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-verification-code':
          return 'The code you entered is incorrect. '
              'Please check the SMS and try again.';
        case 'invalid-verification-id':
        case 'session-expired':
          return 'This code has expired. Please request a new code.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a while and '
              'try again later.';
        case 'invalid-phone-number':
          return 'This phone number is not valid. '
              'Please check the number and try again.';
        case 'quota-exceeded':
          return 'SMS limit reached for now. Please try again later.';
        case 'network-request-failed':
          return 'No internet connection. Please check your '
              'connection and try again.';
        case 'operation-not-allowed':
          return 'SMS sign-up is not enabled yet. '
              'Please contact Rido-O support.';
        case 'captcha-check-failed':
        case 'app-not-authorized':
        case 'missing-client-identifier':
          return 'Phone verification could not be completed on '
              'this device. Please try again later.';
        case 'wrong-password':
        case 'invalid-credential':
        case 'user-not-found':
          return 'This phone number already has an account. '
              'Please log in.';
        default:
          return error.message ?? 'Something went wrong. Please try again.';
      }
    }
    return error.toString();
  }

  /// Finishes sign-up AFTER the OTP has been verified: signs in
  /// with the verified phone credential, then makes sure the
  /// password credential (synthetic [email] + [password]) lives
  /// on the same Auth user, so phone + password login keeps
  /// working. Returns the account uid.
  ///
  /// Cases handled without breaking existing accounts:
  /// - New number: a fresh Auth user is created by the phone
  ///   sign-in and the password credential is linked to it.
  /// - Number already verified before (phone credential linked):
  ///   the same account signs in; the entered password is checked
  ///   against it and a wrong password is rejected with
  ///   "already has an account, please log in".
  /// - Legacy account (created before OTP, synthetic email only):
  ///   the phone sign-in briefly creates a separate phone-only
  ///   user; it is deleted again, the legacy account signs in
  ///   with the entered password, and the phone credential is
  ///   linked to the legacy account on a best-effort basis. A
  ///   wrong password cleans up and is rejected the same way, so
  ///   nobody can take over an existing number without its
  ///   password.
  Future<String> completeOtpSignup({
    required PhoneAuthCredential credential,
    required String email,
    required String password,
  }) async {
    _requireFirebase();
    final phoneResult = await _auth.signInWithCredential(credential);
    final phoneUser = phoneResult.user;
    if (phoneUser == null) {
      throw StateError('Sign-up failed — no user returned.');
    }
    final hasPassword =
        phoneUser.providerData.any((info) => info.providerId == 'password');
    if (hasPassword) {
      // Existing OTP-era account: the password entered on the
      // sign-up form must match this account.
      try {
        await phoneUser.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: email, password: password),
        );
      } on FirebaseAuthException {
        await _auth.signOut();
        throw StateError(
          'This phone number already has an account. Please log in.',
        );
      }
      return phoneUser.uid;
    }
    try {
      await phoneUser.linkWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
      return phoneUser.uid;
    } on FirebaseAuthException catch (e) {
      if (e.code != 'email-already-in-use' &&
          e.code != 'credential-already-in-use') {
        rethrow;
      }
      // The synthetic email already belongs to a legacy account.
      final phoneDoc = await fetchUser(phoneUser.uid);
      if (phoneDoc != null) {
        // The phone credential already belongs to an account with
        // its own profile — never delete or merge it silently.
        await _auth.signOut();
        throw StateError(
          'This phone number already has an account. Please log in.',
        );
      }
      // Remove the temporary phone-only user created above so no
      // duplicate account is left behind, then sign in to the
      // legacy account with the entered password.
      await phoneUser.delete();
      UserCredential legacy;
      try {
        legacy = await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException {
        throw StateError(
          'This phone number already has an account. Please log in.',
        );
      }
      final legacyUser = legacy.user;
      if (legacyUser == null) {
        throw StateError('Sign-up failed — no user returned.');
      }
      // Best effort: attach the verified phone credential to the
      // legacy account so future OTP sign-ups land on it directly.
      // If Firebase refuses to reuse the credential, the account
      // still works exactly as before (phone + password login).
      try {
        await legacyUser.linkWithCredential(credential);
      } catch (_) {
        // Phone stays unlinked; nothing else changes.
      }
      return legacyUser.uid;
    }
  }

  /// Links a verified phone credential to the currently signed-in
  /// account (a signed-in passenger adding the driver role, or
  /// the reverse). Best effort: if the number is already linked
  /// to this or another account, the OTP has still proved the
  /// user owns the number, so sign-up continues.
  Future<void> linkPhoneToCurrentUser(
    PhoneAuthCredential credential,
  ) async {
    _requireFirebase();
    final user = _auth.currentUser;
    if (user == null) return;
    final alreadyLinked =
        user.providerData.any((info) => info.providerId == 'phone');
    if (alreadyLinked) return;
    try {
      await user.linkWithCredential(credential);
    } catch (_) {
      // Already linked elsewhere or credential cannot be reused —
      // the verified OTP is what matters here.
    }
  }

  /// Creates the Auth account for [email], or signs in to the
  /// existing account when the email is already registered. One
  /// phone number = one Auth account, so a passenger signing up
  /// as a driver (or the reverse) lands on the same account
  /// instead of failing with email-already-in-use. Returns the
  /// credential and whether the account was just created.
  /// Throws a clear error when the existing account's password
  /// does not match the one entered.
  Future<({UserCredential credential, bool isNew})> signUpOrSignIn({
    required String email,
    required String password,
  }) async {
    _requireFirebase();
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return (credential: credential, isNew: true);
    } on FirebaseAuthException catch (e) {
      if (e.code != 'email-already-in-use') rethrow;
      try {
        final credential = await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        return (credential: credential, isNew: false);
      } on FirebaseAuthException catch (signInError) {
        if (signInError.code == 'wrong-password' ||
            signInError.code == 'invalid-credential' ||
            signInError.code == 'user-not-found') {
          throw StateError(
            'This phone number already has an account. '
            'Please log in.',
          );
        }
        rethrow;
      }
    }
  }

  Future<UserCredential> createUserWithEmail({
    required String email,
    required String password,
  }) async {
    _requireFirebase();
    return _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut() async {
    _requireFirebase();
    await _auth.signOut();
  }

  /// Deletes the Firebase Auth user and marks their records
  /// deleted (Play Store Delete Account rule). Admin review
  /// keeps the audit trail; ride history is retained per policy.
  Future<void> deleteAccount() async {
    _requireFirebase();
    final user = _auth.currentUser;
    if (user == null) return;
    await _db.collection('users').doc(user.uid).update({
      'status': 'deleted',
      'deletedAt': FieldValue.serverTimestamp(),
    });
    await user.delete();
  }

  // ------------------------------------------------------------------
  // Users and drivers.
  // ------------------------------------------------------------------

  Future<AppUser?> fetchUser(String uid) async {
    _requireFirebase();
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return AppUser.fromMap(uid, doc.data()!);
  }

  Future<void> saveUser(AppUser user) async {
    _requireFirebase();
    await _db.collection('users').doc(user.uid).set(user.toMap());
  }

  /// Attaches a new role to an existing account (one phone can be
  /// both passenger and driver): adds [role] to the `roles` list
  /// and makes it the active role.
  Future<void> attachRole(String uid, String role) async {
    _requireFirebase();
    await _db.collection('users').doc(uid).update({
      'roles': FieldValue.arrayUnion([role]),
      'role': role,
    });
  }

  /// Updates selected fields on a user document (used when an
  /// existing account gains a role or switches its active role).
  Future<void> updateUserFields(
    String uid,
    Map<String, dynamic> fields,
  ) async {
    _requireFirebase();
    await _db.collection('users').doc(uid).update(fields);
  }

  Future<void> setUserStatus(
    String uid,
    String status, {
    required String adminId,
  }) async {
    _requireFirebase();
    await _db.collection('users').doc(uid).update({'status': status});
    await writeAuditLog(
      adminId: adminId,
      action: 'user_$status',
      target: 'users/$uid',
    );
  }

  Future<List<AppUser>> fetchRiders() async {
    _requireFirebase();
    final snap = await _db
        .collection('users')
        .where('role', isEqualTo: 'rider')
        .limit(200)
        .get();
    final riders =
        snap.docs.map((d) => AppUser.fromMap(d.id, d.data())).toList();
    // Sorted client-side: where + orderBy would need a composite index.
    riders.sort((a, b) => (b.createdAt ?? DateTime(1970))
        .compareTo(a.createdAt ?? DateTime(1970)));
    return riders;
  }

  Future<DriverProfile?> fetchDriver(String uid) async {
    _requireFirebase();
    final doc = await _db.collection('drivers').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return DriverProfile.fromMap(uid, doc.data()!);
  }

  Future<void> saveDriver(DriverProfile driver) async {
    _requireFirebase();
    await _db.collection('drivers').doc(driver.uid).set(driver.toMap());
  }

  /// Uploads one of the six registration documents to Storage.
  /// Returns the download URL. Files are readable by admin only
  /// (see firestore.rules / storage.rules in BUILD_NOTES.md).
  Future<String> uploadDocument({
    required String uid,
    required String kind,
    required File file,
  }) async {
    _requireFirebase();
    final ref = _storage.ref('documents/$uid/$kind.jpg');
    await ref.putFile(file);
    return ref.getDownloadURL();
  }

  Future<void> setDriverOnline(String uid, bool online) async {
    _requireFirebase();
    await _db.collection('drivers').doc(uid).update({'isOnline': online});
  }

  Future<void> updateDriverLocation({
    required String uid,
    required double lat,
    required double lng,
  }) async {
    _requireFirebase();
    await _db.collection('drivers').doc(uid).update({
      'location': {
        'lat': lat,
        'lng': lng,
        'geohash': LocationService.geohash(lat, lng),
        'updatedAt': FieldValue.serverTimestamp(),
      },
    });
  }

  Stream<DriverProfile?> driverStream(String uid) {
    _requireFirebase();
    return _db.collection('drivers').doc(uid).snapshots().map((d) =>
        d.exists && d.data() != null
            ? DriverProfile.fromMap(uid, d.data()!)
            : null);
  }

  /// Online, approved drivers with the requested vehicle type,
  /// within the search radius. Women-only requests are filtered
  /// to female drivers first by the caller.
  Future<List<DriverProfile>> nearbyDrivers({
    required VehicleType vehicleType,
    required double lat,
    required double lng,
    required double radiusKm,
    bool womenOnly = false,
  }) async {
    _requireFirebase();
    final snap = await _db
        .collection('drivers')
        .where('status', isEqualTo: 'approved')
        .where('isOnline', isEqualTo: true)
        .where('vehicle.type', isEqualTo: vehicleType.name)
        .get();
    final out = <DriverProfile>[];
    for (final d in snap.docs) {
      final driver = DriverProfile.fromMap(d.id, d.data());
      if (womenOnly && driver.gender != 'Female') continue;
      if (driver.lat == null || driver.lng == null) continue;
      if (haversineKm(lat, lng, driver.lat!, driver.lng!) <= radiusKm) {
        out.add(driver);
      }
    }
    return out;
  }

  // ------------------------------------------------------------------
  // Settings.
  // ------------------------------------------------------------------

  Stream<Settings> settingsStream() {
    _requireFirebase();
    return _db.collection('settings').doc('app').snapshots().map((d) =>
        d.exists && d.data() != null
            ? Settings.fromMap(d.data()!)
            : const Settings());
  }

  Future<Settings> fetchSettings() async {
    _requireFirebase();
    final doc = await _db.collection('settings').doc('app').get();
    if (!doc.exists || doc.data() == null) return const Settings();
    return Settings.fromMap(doc.data()!);
  }

  Future<void> saveSettings(Settings settings,
      {required String adminId}) async {
    _requireFirebase();
    await _db.collection('settings').doc('app').set(settings.toMap());
    await writeAuditLog(
      adminId: adminId,
      action: 'settings_updated',
      target: 'settings/app',
    );
  }

  // ------------------------------------------------------------------
  // Ride requests, offers, rides.
  // ------------------------------------------------------------------

  Future<String> createRideRequest(RideRequest request) async {
    _requireFirebase();
    final ref = await _db.collection('rideRequests').add(request.toMap());
    return ref.id;
  }

  Stream<RideRequest?> rideRequestStream(String id) {
    _requireFirebase();
    return _db.collection('rideRequests').doc(id).snapshots().map((d) =>
        d.exists && d.data() != null
            ? RideRequest.fromMap(d.id, d.data()!)
            : null);
  }

  Stream<List<Offer>> offersStream(String requestId) {
    _requireFirebase();
    return _db
        .collection('rideRequests')
        .doc(requestId)
        .collection('offers')
        .where('status', isEqualTo: 'open')
        .snapshots()
        .map((s) {
      final offers = s.docs.map((d) => Offer.fromMap(d.id, d.data())).toList();
      // Sorted client-side: where + orderBy would need a composite index.
      offers.sort((a, b) => a.fare.compareTo(b.fare));
      return offers;
    });
  }

  Future<void> submitOffer(String requestId, Offer offer) async {
    _requireFirebase();
    await _db
        .collection('rideRequests')
        .doc(requestId)
        .collection('offers')
        .add(offer.toMap());
  }

  Future<void> declineOffer(String requestId, String offerId) async {
    _requireFirebase();
    await _db
        .collection('rideRequests')
        .doc(requestId)
        .collection('offers')
        .doc(offerId)
        .update({'status': 'cancelled'});
  }

  Future<void> updateRequestStatus(String id, String status) async {
    _requireFirebase();
    await _db.collection('rideRequests').doc(id).update({'status': status});
  }

  Future<void> setRequestMaleFallback(String id, bool allowed) async {
    _requireFirebase();
    await _db
        .collection('rideRequests')
        .doc(id)
        .update({'maleFallbackAllowed': allowed});
  }

  Future<void> updateOfferedFare(String id, int fare) async {
    _requireFirebase();
    await _db.collection('rideRequests').doc(id).update({'offeredFare': fare});
  }

  /// Latest fuel prices (typed in manually by admin, document
  /// fuelPrices/{yyyy-MM-dd} with petrol/diesel per litre).
  /// Returns null when no rates have been entered yet.
  Future<({int petrol, int diesel})?> fetchLatestFuelPrice() async {
    _requireFirebase();
    final snap = await _db
        .collection('fuelPrices')
        .orderBy(FieldPath.documentId, descending: true)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final d = snap.docs.first.data();
    return (
      petrol: (d['petrol'] as num?)?.toInt() ?? 0,
      diesel: (d['diesel'] as num?)?.toInt() ?? 0,
    );
  }

  Future<List<Map<String, dynamic>>> fetchFuelHistory() async {
    _requireFirebase();
    final snap = await _db
        .collection('fuelPrices')
        .orderBy(FieldPath.documentId, descending: true)
        .limit(30)
        .get();
    return snap.docs.map((d) => {'date': d.id, ...d.data()}).toList();
  }

  Stream<List<Map<String, dynamic>>> notificationsStream(String uid) {
    _requireFirebase();
    return _db
        .collection('notifications')
        .doc(uid)
        .collection('items')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((s) => s.docs.map((d) => {'id': d.id, ...d.data()}).toList());
  }

  Future<void> deletePlace(String uid, String id) async {
    _requireFirebase();
    await _db
        .collection('savedPlaces')
        .doc(uid)
        .collection('items')
        .doc(id)
        .delete();
  }

  /// Atomic accept: the first valid acceptance wins. The transaction
  /// checks the request is still open, creates the ride, marks the
  /// request accepted and cancels every other open offer.
  Future<Ride?> acceptOffer({
    required RideRequest request,
    required Offer offer,
  }) async {
    _requireFirebase();
    final settings = await fetchSettings();
    final requestRef = _db.collection('rideRequests').doc(request.id);
    final offersRef = requestRef.collection('offers');
    final rideRef = _db.collection('rides').doc();
    final ride = Ride(
      id: rideRef.id,
      requestId: request.id,
      passengerId: request.passengerId,
      driverId: offer.driverId,
      driverName: offer.driverName,
      vehicleLabel: offer.vehicleLabel,
      plate: offer.plate,
      agreedFare: offer.fare,
      commission: FareService.commissionFor(
        fare: offer.fare,
        settings: settings,
      ),
      state: 'accepted',
      pickup: request.pickup,
      drop: request.drop,
    );
    // The transaction API only reads single documents, so the
    // offers list is read just before it; the request-status
    // check inside the transaction still makes the first valid
    // acceptance win.
    final offersSnap = await offersRef.get();
    final accepted = await _db.runTransaction((tx) async {
      final reqSnap = await tx.get(requestRef);
      if (!reqSnap.exists) return false;
      final status = reqSnap.data()?['status'] as String?;
      if (status != 'requested' && status != 'offers_open') return false;
      tx.set(rideRef, ride.toMap());
      tx.update(requestRef, {'status': 'accepted'});
      for (final o in offersSnap.docs) {
        if (o.id == offer.id) {
          tx.update(o.reference, {'status': 'accepted'});
        } else if (o.data()['status'] == 'open') {
          tx.update(o.reference, {'status': 'cancelled'});
        }
      }
      return true;
    });
    return accepted ? ride : null;
  }

  Stream<Ride?> rideStream(String rideId) {
    _requireFirebase();
    return _db.collection('rides').doc(rideId).snapshots().map((d) =>
        d.exists && d.data() != null ? Ride.fromMap(d.id, d.data()!) : null);
  }

  Future<void> updateRideState(
    String rideId,
    String state, {
    String? cancelReason,
    String? cancelledBy,
  }) async {
    _requireFirebase();
    await _db.collection('rides').doc(rideId).update({
      'state': state,
      'cancelReason': cancelReason,
      'cancelledBy': cancelledBy,
    });
  }

  /// Completes the ride and deducts the commission from the
  /// driver's wallet in one transaction: the ledger always
  /// matches the balance. Also credits a referral reward when
  /// this was the passenger's first completed ride.
  Future<void> completeRide({required Ride ride}) async {
    _requireFirebase();
    final settings = await fetchSettings();
    final rideRef = _db.collection('rides').doc(ride.id);
    final walletRef = _db.collection('wallets').doc(ride.driverId);
    // The transaction API only reads single documents, so the
    // pending-referral lookup runs just before it.
    final refsSnap = await _db
        .collection('referrals')
        .where('referredId', isEqualTo: ride.passengerId)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    await _db.runTransaction((tx) async {
      final rideSnap = await tx.get(rideRef);
      if (!rideSnap.exists) return;
      if (rideSnap.data()?['state'] == 'completed') return;
      final walletSnap = await tx.get(walletRef);
      final balance = (walletSnap.data()?['balance'] as num?)?.toInt() ?? 0;
      final held = (walletSnap.data()?['held'] as num?)?.toInt() ?? 0;
      final newBalance = balance - ride.commission;
      tx.update(rideRef, {
        'state': 'completed',
        'completedAt': FieldValue.serverTimestamp(),
      });
      tx.set(walletRef, {'balance': newBalance, 'held': held},
          SetOptions(merge: true));
      tx.set(walletRef.collection('transactions').doc(), {
        'type': 'commission',
        'amount': -ride.commission,
        'balanceAfter': newBalance,
        'refId': ride.id,
        'note': 'Commission ${settings.commissionPct}% on ride ${ride.id}',
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(
        _db.collection('drivers').doc(ride.driverId),
        {'totalRides': FieldValue.increment(1)},
      );
      // Referral: first completed ride of a referred passenger
      // pays the referrer (settings.referralReward).
      // (refsSnap was read before the transaction: the
      // transaction API only reads single documents.)
      for (final ref in refsSnap.docs) {
        final referrerId = ref.data()['referrerId'] as String;
        final refWallet = _db.collection('wallets').doc(referrerId);
        final refSnap = await tx.get(refWallet);
        final refBalance = (refSnap.data()?['balance'] as num?)?.toInt() ?? 0;
        final refHeld = (refSnap.data()?['held'] as num?)?.toInt() ?? 0;
        final reward = settings.referralReward;
        tx.set(
            refWallet,
            {
              'balance': refBalance + reward,
              'held': refHeld,
            },
            SetOptions(merge: true));
        tx.set(refWallet.collection('transactions').doc(), {
          'type': 'referral',
          'amount': reward,
          'balanceAfter': refBalance + reward,
          'refId': ride.id,
          'note': 'Referral reward — friend completed first ride',
          'createdAt': FieldValue.serverTimestamp(),
        });
        tx.update(ref.reference, {'status': 'rewardPaid'});
      }
    });
  }

  /// Rates a ride in both directions. A driver whose average
  /// drops below the threshold after at least [Settings.minRatingsBeforeSuspension]
  /// ratings is suspended automatically.
  Future<void> rateRide({
    required String rideId,
    required bool byPassenger,
    required int stars,
    String? comment,
  }) async {
    _requireFirebase();
    final settings = await fetchSettings();
    final rideRef = _db.collection('rides').doc(rideId);
    await _db.runTransaction((tx) async {
      final rideSnap = await tx.get(rideRef);
      if (!rideSnap.exists) return;
      final data = rideSnap.data()!;
      if (byPassenger) {
        tx.update(rideRef, {
          'passengerRating': stars,
          'passengerComment': comment,
        });
        final driverRef = _db.collection('drivers').doc(data['driverId']);
        final driverSnap = await tx.get(driverRef);
        if (driverSnap.exists) {
          final d = driverSnap.data()!;
          final count = ((d['ratingCount'] as num?)?.toInt() ?? 0) + 1;
          final oldAvg = (d['rating'] as num?)?.toDouble() ?? 0;
          final oldCount = count - 1;
          final avg = oldCount <= 0
              ? stars.toDouble()
              : (oldAvg * oldCount + stars) / count;
          final updates = <String, dynamic>{
            'rating': avg,
            'ratingCount': count,
          };
          if (avg < settings.ratingThreshold &&
              count >= settings.minRatingsBeforeSuspension &&
              d['status'] == 'approved') {
            updates['status'] = 'suspended';
          }
          tx.update(driverRef, updates);
        }
      } else {
        tx.update(rideRef, {
          'driverRating': stars,
          'driverComment': comment,
        });
      }
    });
  }

  Stream<List<Ride>> ridesForUser({
    required String uid,
    required bool asDriver,
  }) {
    _requireFirebase();
    return _db
        .collection('rides')
        .where(asDriver ? 'driverId' : 'passengerId', isEqualTo: uid)
        .limit(100)
        .snapshots()
        .map((s) {
      final rides = s.docs.map((d) => Ride.fromMap(d.id, d.data())).toList();
      // Sorted client-side: where + orderBy would need a composite index.
      rides.sort((a, b) => (b.createdAt ?? DateTime(1970))
          .compareTo(a.createdAt ?? DateTime(1970)));
      return rides;
    });
  }

  Future<List<Ride>> fetchAllRides({
    DateTime? from,
    DateTime? to,
    String? status,
  }) async {
    _requireFirebase();
    final Query<Map<String, dynamic>> query =
        status != null && status.isNotEmpty
            ? _db.collection('rides').where('state', isEqualTo: status)
            : _db.collection('rides');
    final snap = await query.limit(200).get();
    var rides = snap.docs.map((d) => Ride.fromMap(d.id, d.data())).toList();
    // Sorted client-side: where + orderBy would need a composite index.
    rides.sort((a, b) => (b.createdAt ?? DateTime(1970))
        .compareTo(a.createdAt ?? DateTime(1970)));
    if (from != null) {
      rides = rides
          .where((r) => r.createdAt != null && !r.createdAt!.isBefore(from))
          .toList();
    }
    if (to != null) {
      rides = rides
          .where((r) => r.createdAt != null && !r.createdAt!.isAfter(to))
          .toList();
    }
    return rides;
  }

  /// Open ride requests (for the driver radar). Filtered by
  /// distance, vehicle type and women-only rules on the client.
  Future<List<RideRequest>> fetchOpenRequests() async {
    _requireFirebase();
    final snap = await _db
        .collection('rideRequests')
        .where('status', whereIn: ['requested', 'offers_open'])
        .limit(50)
        .get();
    return snap.docs.map((d) => RideRequest.fromMap(d.id, d.data())).toList();
  }

  // ------------------------------------------------------------------
  // Wallet, deposits, withdrawals.
  // ------------------------------------------------------------------

  Future<int> walletBalance(String uid) async {
    _requireFirebase();
    final doc = await _db.collection('wallets').doc(uid).get();
    return (doc.data()?['balance'] as num?)?.toInt() ?? 0;
  }

  Future<int> walletHeld(String uid) async {
    _requireFirebase();
    final doc = await _db.collection('wallets').doc(uid).get();
    return (doc.data()?['held'] as num?)?.toInt() ?? 0;
  }

  Stream<List<WalletTransaction>> ledgerStream(String uid) {
    _requireFirebase();
    return _db
        .collection('wallets')
        .doc(uid)
        .collection('transactions')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((s) => s.docs
            .map((d) => WalletTransaction.fromMap(d.id, d.data()))
            .toList());
  }

  /// Bank-transfer deposit only (no JazzCash / Easypaisa).
  /// Amount Rs 100–50,000, slip upload required.
  Future<void> requestDeposit({
    required String driverId,
    required int amount,
    required File slip,
  }) async {
    _requireFirebase();
    if (amount < 100 || amount > 50000) {
      throw ArgumentError('Deposit must be between Rs 100 and Rs 50,000.');
    }
    final slipRef = _storage
        .ref('deposits/$driverId/${DateTime.now().millisecondsSinceEpoch}.jpg');
    await slipRef.putFile(slip);
    final slipUrl = await slipRef.getDownloadURL();
    await _db.collection('depositRequests').add({
      'driverId': driverId,
      'amount': amount,
      'slipUrl': slipUrl,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> requestWithdrawal({
    required String driverId,
    required String bank,
    required String accountName,
    required String accountNumber,
    required int amount,
  }) async {
    _requireFirebase();
    final settings = await fetchSettings();
    final profile = await fetchDriver(driverId);
    // The minimum stays in the wallet, so it is per vehicle type;
    // unknown profile falls back to the higher (car) minimum.
    final minBalance = profile == null
        ? settings.minWalletBalanceCar
        : settings.minBalanceFor(profile.vehicleType);
    final walletRef = _db.collection('wallets').doc(driverId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(walletRef);
      final balance = (snap.data()?['balance'] as num?)?.toInt() ?? 0;
      final held = (snap.data()?['held'] as num?)?.toInt() ?? 0;
      final withdrawable = balance - minBalance;
      if (amount <= 0 || amount > withdrawable) {
        throw StateError(
          'Amount exceeds withdrawable balance (Rs $withdrawable).',
        );
      }
      tx.set(walletRef, {'balance': balance, 'held': held + amount},
          SetOptions(merge: true));
      tx.set(_db.collection('withdrawalRequests').doc(), {
        'driverId': driverId,
        'bank': bank,
        'accountName': accountName,
        'accountNumber': accountNumber,
        'amount': amount,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<List<DepositRequest>> fetchDeposits() async {
    _requireFirebase();
    final snap = await _db
        .collection('depositRequests')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    return snap.docs
        .map((d) => DepositRequest.fromMap(d.id, d.data()))
        .toList();
  }

  Future<void> setDepositStatus(
    String id,
    String status, {
    String? reason,
    required String adminId,
  }) async {
    _requireFirebase();
    await _db.runTransaction((tx) async {
      final ref = _db.collection('depositRequests').doc(id);
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      if (snap.data()?['status'] != 'pending') return;
      tx.update(ref, {'status': status, 'reason': reason});
      if (status == 'approved') {
        final driverId = snap.data()?['driverId'] as String;
        final amount = (snap.data()?['amount'] as num?)?.toInt() ?? 0;
        final walletRef = _db.collection('wallets').doc(driverId);
        final walletSnap = await tx.get(walletRef);
        final balance = (walletSnap.data()?['balance'] as num?)?.toInt() ?? 0;
        final held = (walletSnap.data()?['held'] as num?)?.toInt() ?? 0;
        tx.set(walletRef, {'balance': balance + amount, 'held': held},
            SetOptions(merge: true));
        tx.set(walletRef.collection('transactions').doc(), {
          'type': 'deposit',
          'amount': amount,
          'balanceAfter': balance + amount,
          'refId': id,
          'note': 'Deposit approved by admin',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
    await writeAuditLog(
      adminId: adminId,
      action: 'deposit_$status',
      target: 'depositRequests/$id',
    );
  }

  Future<List<WithdrawalRequest>> fetchWithdrawals() async {
    _requireFirebase();
    final snap = await _db
        .collection('withdrawalRequests')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    return snap.docs
        .map((d) => WithdrawalRequest.fromMap(d.id, d.data()))
        .toList();
  }

  Future<void> setWithdrawalStatus(
    String id,
    String status, {
    String? paidRef,
    String? reason,
    required String adminId,
  }) async {
    _requireFirebase();
    await _db.runTransaction((tx) async {
      final ref = _db.collection('withdrawalRequests').doc(id);
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      if (snap.data()?['status'] != 'pending') return;
      final driverId = snap.data()?['driverId'] as String;
      final amount = (snap.data()?['amount'] as num?)?.toInt() ?? 0;
      final walletRef = _db.collection('wallets').doc(driverId);
      final walletSnap = await tx.get(walletRef);
      final balance = (walletSnap.data()?['balance'] as num?)?.toInt() ?? 0;
      final held = (walletSnap.data()?['held'] as num?)?.toInt() ?? 0;
      if (status == 'paid') {
        tx.set(walletRef, {'balance': balance - amount, 'held': held - amount},
            SetOptions(merge: true));
        tx.set(walletRef.collection('transactions').doc(), {
          'type': 'withdrawal',
          'amount': -amount,
          'balanceAfter': balance - amount,
          'refId': id,
          'note': 'Withdrawal paid (ref: ${paidRef ?? ''})',
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else if (status == 'rejected') {
        // Release the hold.
        tx.set(walletRef, {'balance': balance, 'held': held - amount},
            SetOptions(merge: true));
      }
      tx.update(ref, {
        'status': status,
        'paidRef': paidRef,
        'reason': reason,
      });
    });
    await writeAuditLog(
      adminId: adminId,
      action: 'withdrawal_$status',
      target: 'withdrawalRequests/$id',
    );
  }

  /// Manual wallet credit/debit by admin. Requires a reason and
  /// is written to the audit log.
  Future<void> adjustWallet({
    required String uid,
    required int amount,
    required String note,
    required String adminId,
  }) async {
    _requireFirebase();
    if (note.trim().isEmpty) {
      throw ArgumentError('A reason is required for wallet adjustments.');
    }
    await _db.runTransaction((tx) async {
      final walletRef = _db.collection('wallets').doc(uid);
      final snap = await tx.get(walletRef);
      final balance = (snap.data()?['balance'] as num?)?.toInt() ?? 0;
      final held = (snap.data()?['held'] as num?)?.toInt() ?? 0;
      tx.set(walletRef, {'balance': balance + amount, 'held': held},
          SetOptions(merge: true));
      tx.set(walletRef.collection('transactions').doc(), {
        'type': 'adjustment',
        'amount': amount,
        'balanceAfter': balance + amount,
        'refId': null,
        'note': note,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    await writeAuditLog(
      adminId: adminId,
      action: 'wallet_adjustment',
      target: 'wallets/$uid',
      after: 'amount=$amount note=$note',
    );
  }

  // ------------------------------------------------------------------
  // Complaints, SOS, saved places, notifications.
  // ------------------------------------------------------------------

  Future<void> fileComplaint(Complaint complaint) async {
    _requireFirebase();
    await _db.collection('complaints').add(complaint.toMap());
  }

  Future<List<Complaint>> fetchComplaints() async {
    _requireFirebase();
    final snap = await _db
        .collection('complaints')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    return snap.docs.map((d) => Complaint.fromMap(d.id, d.data())).toList();
  }

  Future<void> setComplaintStatus(
    String id,
    String status,
    String notes, {
    required String adminId,
  }) async {
    _requireFirebase();
    await _db.collection('complaints').doc(id).update({
      'status': status,
      'adminNotes': notes,
    });
    await writeAuditLog(
      adminId: adminId,
      action: 'complaint_$status',
      target: 'complaints/$id',
    );
  }

  Future<void> createSosEvent({
    String? rideId,
    required String userId,
    required double lat,
    required double lng,
  }) async {
    _requireFirebase();
    await _db.collection('sosEvents').add({
      'rideId': rideId,
      'userId': userId,
      'location': {'lat': lat, 'lng': lng},
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<SosEvent>> fetchActiveSos() async {
    _requireFirebase();
    final snap = await _db
        .collection('sosEvents')
        .where('status', isEqualTo: 'active')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();
    return snap.docs.map((d) => SosEvent.fromMap(d.id, d.data())).toList();
  }

  Future<void> setSosResolved(String id) async {
    _requireFirebase();
    await _db.collection('sosEvents').doc(id).update({'status': 'resolved'});
  }

  Future<void> savePlace(String uid, SavedPlace place) async {
    _requireFirebase();
    await _db
        .collection('savedPlaces')
        .doc(uid)
        .collection('items')
        .doc(place.id)
        .set(place.toMap());
  }

  Stream<List<SavedPlace>> savedPlacesStream(String uid) {
    _requireFirebase();
    return _db
        .collection('savedPlaces')
        .doc(uid)
        .collection('items')
        .snapshots()
        .map((s) =>
            s.docs.map((d) => SavedPlace.fromMap(d.id, d.data())).toList());
  }

  // ------------------------------------------------------------------
  // Admin: drivers, audit log, messaging.
  // ------------------------------------------------------------------

  Future<List<DriverProfile>> fetchDriversByStatus(String status) async {
    _requireFirebase();
    final snap = await _db
        .collection('drivers')
        .where('status', isEqualTo: status)
        .limit(200)
        .get();
    return snap.docs.map((d) => DriverProfile.fromMap(d.id, d.data())).toList();
  }

  Future<void> setDriverStatus(
    String uid,
    String status, {
    String? reason,
    required String adminId,
  }) async {
    _requireFirebase();
    await _db.collection('drivers').doc(uid).update({
      'status': status,
      'rejectReason': reason,
    });
    await writeAuditLog(
      adminId: adminId,
      action: 'driver_$status',
      target: 'drivers/$uid',
      after: reason,
    );
  }

  Future<void> writeAuditLog({
    required String adminId,
    required String action,
    required String target,
    String? before,
    String? after,
  }) async {
    _requireFirebase();
    await _db.collection('auditLogs').add({
      'adminId': adminId,
      'action': action,
      'target': target,
      'before': before,
      'after': after,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// FCM: requests permission, stores the token on the user doc
  /// and subscribes to role topics. Ride-request pushes need
  /// Cloud Functions (see functions/index.js) — FCM alone cannot
  /// target nearby drivers.
  Future<void> initMessaging({
    required String uid,
    required String role,
  }) async {
    _requireFirebase();
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    final token = await messaging.getToken();
    if (token != null) {
      await _db.collection('users').doc(uid).update({'fcmToken': token});
    }
    await messaging.subscribeToTopic(role == 'driver' ? 'drivers' : 'riders');
    await messaging.subscribeToTopic('all');
  }
}
