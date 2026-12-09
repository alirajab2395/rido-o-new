import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'services/firebase_service.dart';

/// The single app-wide state instance. Screens import this from
/// state.dart (never from main.dart, to avoid import cycles).
final AppState appState = AppState();

/// App-wide state. Holds the signed-in user, the driver profile,
/// the live admin settings and the saved login session.
///
/// Login persistence: role + uid are stored in SharedPreferences
/// and restored on launch, so the app opens straight to home
/// after an OTP login. Logout clears them.
class AppState extends ChangeNotifier {
  final FirebaseService firebase = FirebaseService();

  Settings settings = const Settings();
  AppUser? user;
  DriverProfile? driver;
  String? role;
  bool initialized = false;
  bool firebaseReady = false;

  Future<void> init() async {
    await firebase.ensureInitialized();
    firebaseReady = FirebaseService.kUseFirebase;
    if (firebaseReady) {
      try {
        settings = await firebase.fetchSettings();
      } catch (_) {
        settings = const Settings();
      }
    }
    await restoreSession();
    initialized = true;
    notifyListeners();
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final loggedIn = prefs.getBool('ridoo_logged_in') ?? false;
    if (!loggedIn) return;
    role = prefs.getString('ridoo_role');
    final uid = prefs.getString('ridoo_uid');
    if (uid == null || role == null) return;
    if (!firebaseReady) return;
    try {
      user = await firebase.fetchUser(uid);
      if (user == null) {
        await clearSession();
        return;
      }
      if (role == 'driver') {
        driver = await firebase.fetchDriver(uid);
      }
    } catch (_) {
      await clearSession();
    }
  }

  Future<void> saveSession({
    required String uid,
    required String role,
    required String name,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ridoo_logged_in', true);
    await prefs.setString('ridoo_role', role);
    await prefs.setString('ridoo_uid', uid);
    await prefs.setString('ridoo_name', name);
    this.role = role;
    notifyListeners();
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('ridoo_logged_in');
    await prefs.remove('ridoo_role');
    await prefs.remove('ridoo_uid');
    await prefs.remove('ridoo_name');
    user = null;
    driver = null;
    role = null;
    notifyListeners();
  }

  Future<void> refreshSettings() async {
    if (!firebaseReady) return;
    settings = await firebase.fetchSettings();
    notifyListeners();
  }

  Future<void> loadDriver(String uid) async {
    if (!firebaseReady) return;
    driver = await firebase.fetchDriver(uid);
    notifyListeners();
  }

  /// Switches the active mode (Passenger <-> Driver) on an
  /// account that holds both roles: updates the saved session,
  /// loads the driver profile when switching to driver, and
  /// records the new active role on the user document.
  Future<void> switchRole(String newRole) async {
    final uid = user?.uid;
    if (uid == null) return;
    role = newRole;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ridoo_role', newRole);
    if (newRole == 'driver') {
      await loadDriver(uid);
    }
    if (user != null) {
      user = user!.copyWith(role: newRole);
    }
    try {
      await firebase.updateUserFields(uid, {'role': newRole});
    } catch (_) {
      // The active role is kept in the local session regardless.
    }
    notifyListeners();
  }

  /// Whether the signed-in driver may go online:
  /// approved + not suspended + wallet at or above the minimum
  /// for their vehicle type + no ride still incomplete.
  Future<bool> driverCanGoOnline(String uid) async {
    if (!firebaseReady) return false;
    final profile = await firebase.fetchDriver(uid);
    if (profile == null || profile.status != 'approved') return false;
    final balance = await firebase.walletBalance(uid);
    if (balance < settings.minBalanceFor(profile.vehicleType)) return false;
    // A driver with a ride still in progress cannot go online
    // for a new one until that ride is completed.
    final rides = await firebase.ridesForUser(uid: uid, asDriver: true).first;
    return !rides.any((ride) => const {
          'accepted',
          'driver_en_route',
          'arrived',
          'in_progress',
        }.contains(ride.state));
  }
}
