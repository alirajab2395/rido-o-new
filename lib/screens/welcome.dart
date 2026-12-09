import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets.dart';
import 'login.dart';

/// First screen of the app (Design 1): the Rido-O logo on top and
/// two buttons below — Book a Ride and Become a Driver. Either
/// button opens the phone + password login. The tagline appears
/// once only, inside the logo image — no separate tagline text.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: Image.asset(
                  'assets/logo.png',
                  width: 320,
                  errorBuilder: (context, error, stackTrace) =>
                      const Text('Rido-O', style: AppText.price),
                ),
              ),
              const Spacer(),
              YellowButton(
                label: 'Book a Ride',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const LoginScreen(entryRole: 'rider'),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            const LoginScreen(entryRole: 'driver'),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.yellow,
                    side: const BorderSide(
                      color: AppColors.yellow,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  child: const Text('Become a Driver'),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Cash only  •  8am – 10pm',
                style: AppText.subtitle,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
