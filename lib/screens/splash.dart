import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/update_service.dart';
import '../state.dart';
import '../theme.dart';
import 'admin_dashboard.dart';
import 'driver_home.dart';
import 'login.dart';
import 'rider_home.dart';

/// Launch screen: shows the brand, then routes to the saved
/// session's home (or the role login when nobody is signed in).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // main() already awaited appState.init(), so the saved session
    // (if any) is restored by the time this runs.
    WidgetsBinding.instance.addPostFrameCallback((_) => _route());
  }

  Future<void> _route() async {
    if (!mounted) return;
    // In-app update check (Drive version.json). Never blocks the app:
    // on any failure checkForUpdate returns null and we route at once.
    // The installed build number comes from package_info_plus, so it
    // always matches pubspec.yaml — no hand-kept constant to forget.
    try {
      final info = await PackageInfo.fromPlatform();
      final currentCode = int.tryParse(info.buildNumber) ?? 0;
      if (currentCode > 0) {
        final update = await UpdateService.checkForUpdate(
          currentVersionCode: currentCode,
        );
        if (!mounted) return;
        if (update != null) {
          // Shown once per launch; "Later" just dismisses it and the
          // app routes on — it is not shown again this session.
          await UpdateService.showUpdateDialog(context, update);
          if (!mounted) return;
        }
      }
    } catch (_) {
      // Update check unavailable — route normally, silently.
    }
    Widget next;
    if (appState.user != null) {
      switch (appState.role) {
        case 'driver':
          next = const DriverHomeScreen();
        case 'admin':
          next = const AdminDashboardScreen();
        default:
          next = const RiderHomeScreen();
      }
    } else {
      next = const RoleLoginScreen();
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/logo.png',
              width: 220,
              errorBuilder: (context, error, stackTrace) =>
                  const Text('Rido-O', style: AppText.price),
            ),
          ],
        ),
      ),
    );
  }
}
