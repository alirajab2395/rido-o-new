import 'package:flutter/material.dart';

import '../state.dart';
import '../widgets.dart';
import 'admin_dashboard.dart';

/// Admin-only login: email + password, nothing else.
///
/// No anonymous sign-in, no passenger/driver role buttons. After
/// sign-in the users document is fetched and the role must be
/// 'admin' — anyone else is signed straight back out. Logic mirrors
/// the admin login that used to live in the main app's login screen.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Image.asset('assets/logo.png', height: 32),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            Center(
              child: Image.asset('assets/logo.png', width: 220),
            ),
            const SizedBox(height: 16),
            Text(
              'Rido-O Admin',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Admins and managers only. Sign in with your admin email and password.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Admin email'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility
                        : Icons.visibility_off,
                  ),
                  onPressed: () => setState(
                    () => _obscurePassword = !_obscurePassword,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            YellowButton(
              label: _busy ? 'Please wait…' : 'Sign in as admin',
              onPressed: _busy ? null : _adminLogin,
            ),
          ],
        ),
      ),
    );
  }
}
