import 'package:flutter/material.dart';

import 'screens/admin_dashboard.dart';
import 'screens/admin_login.dart';
import 'state.dart';
import 'theme.dart';

/// Rido-O Admin — separate admin-only app.
///
/// Email + password login only. The admin role is decided by
/// Firestore users/{uid}.role == 'admin' (checked at sign-in and
/// re-checked from the saved session on launch). Passengers and
/// drivers cannot use this app at all.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await appState.init();
  } catch (e) {
    // Never leave the user on a black screen: start the UI anyway
    // and let the login screen show the error.
    debugPrint('Rido-O Admin init failed: $e');
  }
  runApp(const RidoAdminApp());
}

class RidoAdminApp extends StatelessWidget {
  const RidoAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        return MaterialApp(
          title: 'Rido-O Admin',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: const _AdminGate(),
        );
      },
    );
  }
}

/// Routes a restored session straight to the dashboard when the
/// saved role is admin; everyone else lands on the login screen.
class _AdminGate extends StatelessWidget {
  const _AdminGate();

  @override
  Widget build(BuildContext context) {
    if (appState.role == 'admin' && appState.user != null) {
      return const AdminDashboardScreen();
    }
    return const AdminLoginScreen();
  }
}
