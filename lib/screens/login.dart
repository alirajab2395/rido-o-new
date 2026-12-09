import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firebase_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'driver_home.dart';
import 'driver_signup.dart';
import 'passenger_register.dart';
import 'rider_home.dart';

/// Phone + password login. No OTP. The phone number maps to a
/// synthetic email (92<10 digits>@ridoo.app) for Firebase
/// email/password auth. "Create account" opens the sign-up form
/// for the role the user entered with (Passenger or Driver).
/// There is no admin login in this app — the Admin app is a
/// separate app (com.ridoo.admin).
class LoginScreen extends StatefulWidget {
  final String entryRole; // 'rider' | 'driver'

  const LoginScreen({super.key, required this.entryRole});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;
  bool _obscurePassword = true;

  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _digits() {
    var digits = _phoneController.text.trim();
    if (digits.startsWith('0')) digits = digits.substring(1);
    return digits;
  }

  Widget _homeFor(String role) {
    switch (role) {
      case 'driver':
        return const DriverHomeScreen();
      default:
        return const RiderHomeScreen();
    }
  }

  Future<void> _login() async {
    final digits = _digits();
    if (digits.length != 10) {
      showError(
        context,
        'Enter a valid 10-digit mobile number (without the leading 0).',
      );
      return;
    }
    final password = _passwordController.text;
    if (password.isEmpty) {
      showError(context, 'Enter your password.');
      return;
    }
    setState(() => _busy = true);
    try {
      final email = FirebaseService.syntheticEmail(digits);
      final credential = await appState.firebase.signInWithEmail(
        email: email,
        password: password,
      );
      final uid = credential.user?.uid;
      if (uid == null) {
        throw StateError('Sign-in failed — no user returned.');
      }
      final user = await appState.firebase.fetchUser(uid);
      if (user == null) {
        try {
          await appState.firebase.signOut();
        } catch (_) {
          // Already signed out; the error below is the one that matters.
        }
        if (!mounted) return;
        showError(
          context,
          'No account found for this phone number. '
          'Please create an account.',
        );
        return;
      }
      appState.user = user;
      // One account can hold both roles. Default to the mode the
      // user came from (the Welcome button they tapped): if the
      // account has that role, open it; otherwise open the role
      // they already have. A passenger who tapped "Become a
      // Driver" but has no driver profile yet goes to driver
      // sign-up, pre-filled from their existing account.
      if (user.hasRole(widget.entryRole)) {
        final effectiveRole = widget.entryRole;
        if (effectiveRole != user.role) {
          appState.user = user.copyWith(role: effectiveRole);
          try {
            await appState.firebase
                .updateUserFields(uid, {'role': effectiveRole});
          } catch (_) {
            // The active role is kept in the local session below.
          }
        }
        await appState.saveSession(
          uid: uid,
          role: effectiveRole,
          name: user.name,
        );
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => _homeFor(effectiveRole)),
          (_) => false,
        );
      } else if (widget.entryRole == 'driver') {
        await appState.saveSession(
          uid: uid,
          role: user.role,
          name: user.name,
        );
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const DriverSignupScreen()),
        );
      } else {
        await appState.saveSession(
          uid: uid,
          role: user.role,
          name: user.name,
        );
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => _homeFor(user.role)),
          (_) => false,
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Image.asset('assets/logo.png', height: 32),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Login', style: AppText.title),
            const SizedBox(height: 20),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Phone no',
                hintText: '3007654321',
                prefixText: '+92 ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off
                        : Icons.visibility,
                  ),
                  onPressed: () => setState(
                    () => _obscurePassword = !_obscurePassword,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            YellowButton(
              label: _busy ? 'Please wait…' : 'Login',
              onPressed: _busy ? null : _login,
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Expanded(child: Divider(color: AppColors.border)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('or', style: AppText.subtitle),
                ),
                Expanded(child: Divider(color: AppColors.border)),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      final isDriver = widget.entryRole == 'driver';
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => isDriver
                              ? const DriverSignupScreen()
                              : const PassengerRegisterScreen(),
                        ),
                      );
                    },
              child: Text(
                'Create account',
                style: AppText.body.copyWith(
                  color: AppColors.yellow,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
