import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/update_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'driver_home.dart';
import 'rider_home.dart';
import 'welcome.dart';

/// Launch screen: shows the brand logo professionally centred
/// with a small loading indicator, then routes to the saved
/// session's home (or the Welcome screen when nobody is signed
/// in). This app has no admin mode — the Admin app is separate.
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
        case 'rider':
          next = const RiderHomeScreen();
        default:
          // A saved admin session has no home in this app — the
          // Admin app is separate. Clear it and start at Welcome.
          await appState.clearSession();
          next = const WelcomeScreen();
      }
    } else {
      next = const WelcomeScreen();
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: const SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BrandLogo(maxWidth: 300),
              SizedBox(height: 36),
              Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.yellow,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
