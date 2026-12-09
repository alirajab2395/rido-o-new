import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_dashboard.dart';
import 'driver_home.dart';
import 'driver_register.dart';
import 'rider_home.dart';

/// Role picker + phone login. No OTP — Continue signs in
/// anonymously and goes straight in (OTP removed 7 Dec 2026).
/// Name and gender are only needed when the account is new.
/// Admin login (email + password) lives at the bottom of this screen.
class RoleLoginScreen extends StatefulWidget {
  const RoleLoginScreen({super.key});

  @override
  State<RoleLoginScreen> createState() => _RoleLoginScreenState();
}

class _RoleLoginScreenState extends State<RoleLoginScreen> {
  String _role = 'rider';
  String _gender = 'Male';
  bool _showAdmin = false;
  bool _busy = false;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _digits() {
    var digits = _phoneController.text.trim();
    if (digits.startsWith('0')) digits = digits.substring(1);
    return digits;
  }

  Future<void> _continue() async {
    final digits = _digits();
    if (digits.length != 10) {
      showError(
        context,
        'Enter a valid 10-digit mobile number (without the leading 0).',
      );
      return;
    }
    final phone = '+92$digits';
    final name = _nameController.text.trim();
    final gender = _gender;
    final role = _role;
    setState(() => _busy = true);
    try {
      // No OTP: anonymous sign-in, then straight in. The phone
      // number identifies the account; the uid is the Firestore key.
      final credential = await appState.firebase.signInAnonymously();
      final uid = credential.user?.uid;
      if (uid == null) {
        throw StateError('Sign-in failed — no user returned.');
      }
      final existing = await appState.firebase.fetchUser(uid);
      if (existing != null) {
        appState.user = existing;
        await appState.saveSession(
          uid: uid,
          role: existing.role,
          name: existing.name,
        );
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => _homeFor(existing.role)),
        );
        return;
      }
      final user = AppUser(
        uid: uid,
        role: role,
        phone: phone,
        name: name,
        gender: gender,
        status: 'active',
      );
      await appState.firebase.saveUser(user);
      appState.user = user;
      await appState.saveSession(uid: uid, role: role, name: user.name);
      if (!mounted) return;
      if (role == 'driver') {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const DriverRegisterScreen()),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const RiderHomeScreen()),
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  Future<void> _adminLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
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
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _roleButton(String role, String label) {
    final selected = _role == role;
    return Expanded(
      child: YellowButton(
        label: label,
        outline: !selected,
        onPressed: _busy ? null : () => setState(() => _role = role),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Image.asset('assets/logo.png', height: 32)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('I am a', style: AppText.title),
            const SizedBox(height: 12),
            Row(
              children: [
                _roleButton('rider', 'Passenger'),
                const SizedBox(width: 12),
                _roleButton('driver', 'Driver'),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Your name',
                hintText: 'e.g. Rajab Ali',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _gender,
              decoration: const InputDecoration(labelText: 'Gender'),
              items: const [
                DropdownMenuItem(value: 'Male', child: Text('Male')),
                DropdownMenuItem(value: 'Female', child: Text('Female')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _gender = value);
              },
            ),
            const SizedBox(height: 8),
            const Text(
              'For a new account',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Mobile number',
                hintText: '3007654321',
                prefixText: '+92 ',
              ),
            ),
            const SizedBox(height: 20),
            YellowButton(
              label: _busy ? 'Please wait…' : 'Continue',
              onPressed: _busy ? null : _continue,
            ),
            const SizedBox(height: 32),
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
                controller: _passwordController,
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
