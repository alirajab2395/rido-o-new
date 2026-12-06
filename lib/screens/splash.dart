import 'package:flutter/material.dart';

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

  void _route() {
    if (!mounted) return;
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
              width: 180,
              errorBuilder: (context, error, stackTrace) =>
                  const Text('Rido-O', style: AppText.price),
            ),
            const SizedBox(height: 16),
            const Text(
              'Chakwal Ki Apni Ride',
              style: AppText.subtitle,
            ),
          ],
        ),
      ),
    );
  }
}
