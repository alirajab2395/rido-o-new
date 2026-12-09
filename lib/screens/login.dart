import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firebase_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_dashboard.dart';
import 'driver_home.dart';
import 'driver_signup.dart';
import 'passenger_register.dart';
import 'rider_home.dart';

/// Phone + password login. No OTP. The phone number maps to a
/// synthetic email (92<10 digits>@ridoo.app) for Firebase
/// email/password auth. "Create account" opens the sign-up form
/// for the role the user entered with (Passenger or Driver).
/// Admin login (email + password) lives at the bottom of this
/// screen, unchanged.
class LoginScreen extends StatefulWidget {
  final String entryRole; // 'rider' | 'driver'

  const LoginScreen({super.key, required this.entryRole});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _showAdmin = false;
  bool _busy = false;
  bool _obscurePassword = true;

  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailController = TextEditingController();
  final _adminPasswordController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    _emailController.dispose();
    _adminPasswordController.dispose();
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
      case 'admin':
        return const AdminDashboardScreen();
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
      await appState.saveSession(uid: uid, role: user.role, name: user.name);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => _homeFor(user.role)),
        (_) => false,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _adminLogin() async {
    final email = _emailController.text.trim();
    final password = _adminPasswordController.text;
    if (email.isEmpty || password.isEmpty) {
      showError(context, 'Enter your admin email and password.');
      return;
    }
    setState(() => _busy = true);
    try {
      final credential = await appState.firebase.signInWithEmail(
        email: email,
        password: password,
      );
      final uid = credential.user?.uid;
      if (uid == null) {
        throw StateError('Sign-in failed — no user returned.');
      }
      final user = await appState.firebase.fetchUser(uid);
      if (user == null || user.role != 'admin') {
        try {
          await appState.firebase.signOut();
        } catch (_) {
          // Already signed out or Firebase unavailable; the error
          // below is the one that matters.
        }
        if (!mounted) return;
        showError(context, 'This account is not an admin.');
        return;
      }
      appState.user = user;
      await appState.saveSession(uid: uid, role: 'admin', name: user.name);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
        (_) => false,
      );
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
            const SizedBox(height: 24),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() => _showAdmin = !_showAdmin),
              child: Text(
                _showAdmin ? 'Hide admin login' : 'Admin login',
                style: AppText.body.copyWith(color: AppColors.yellow),
              ),
            ),
            if (_showAdmin) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Admin email',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _adminPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                ),
              ),
              const SizedBox(height: 16),
              YellowButton(
                label: _busy ? 'Please wait…' : 'Sign in as admin',
                onPressed: _busy ? null : _adminLogin,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
