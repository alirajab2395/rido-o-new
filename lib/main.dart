import 'package:flutter/material.dart';

import 'screens/splash.dart';
import 'state.dart';
import 'theme.dart';

/// Rido-O — Chakwal Ki Apni Ride.
/// One app, two roles (rider / driver), real Firebase
/// backend. No demo data anywhere: every screen reads Firestore.
/// The Admin app is a separate app (com.ridoo.admin).

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await appState.init();
  } catch (e) {
    // Never leave the user on a black screen: start the UI anyway
    // and let the login screen show the error.
    debugPrint('Rido-O init failed: $e');
  }
  runApp(const RidoApp());
}

class RidoApp extends StatelessWidget {
  const RidoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        return MaterialApp(
          title: 'Rido-O',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: const SplashScreen(),
        );
      },
    );
  }
}
