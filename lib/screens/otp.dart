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

/// Six-box OTP entry for Firebase Phone Auth. No code is ever
/// hardcoded — the code comes only from the SMS Firebase sends.
class OtpScreen extends StatefulWidget {
  final String verificationId;
  final String phone;
  final String role;
  final String name;
  final String gender;

  const OtpScreen({
    super.key,
    required this.verificationId,
    required this.phone,
    required this.role,
    required this.name,
    required this.gender,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  late String _verificationId;
  bool _busy = false;

  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes =
      List.generate(6, (_) => FocusNode());

  @override
  void initState() {
    super.initState();
    _verificationId = widget.verificationId;
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _code => _controllers.map((c) => c.text).join();

  void _onBoxChanged(int index, String value) {
    if (value.length == 1 && index < 5) {
      _focusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  Future<void> _verify() async {
    final code = _code;
    if (code.length != 6) {
      showError(context, 'Enter the full 6-digit code.');
      return;
    }
    setState(() => _busy = true);
    try {
      final credential = await appState.firebase.confirmOtp(
        verificationId: _verificationId,
        smsCode: code,
      );
      final uid = credential.user?.uid;
      if (uid == null) {
        throw StateError('Verification failed — no user returned.');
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
        role: widget.role,
        phone: widget.phone,
        name: widget.name,
        gender: widget.gender,
        status: 'active',
      );
      await appState.firebase.saveUser(user);
      appState.user = user;
      await appState.saveSession(uid: uid, role: widget.role, name: user.name);
      if (!mounted) return;
      if (widget.role == 'driver') {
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

  Future<void> _resend() async {
    try {
      await appState.firebase.sendOtp(
        phone: widget.phone,
        onCodeSent: (verificationId) {
          if (!mounted) return;
          setState(() => _verificationId = verificationId);
          showMessage(context, 'A new code was sent.');
        },
        onError: (e) {
          if (mounted) showError(context, e);
        },
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter code')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'We sent a 6-digit code to ${widget.phone}',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(6, (i) {
                return SizedBox(
                  width: 48,
                  child: TextField(
                    controller: _controllers[i],
                    focusNode: _focusNodes[i],
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: 1,
                    style: AppText.title,
                    decoration: const InputDecoration(
                      counterText: '',
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    onChanged: (value) => _onBoxChanged(i, value),
                  ),
                );
              }),
            ),
            const SizedBox(height: 24),
            YellowButton(
              label: _busy ? 'Verifying…' : 'Verify',
              onPressed: _busy ? null : _verify,
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _busy ? null : _resend,
              child: Text(
                'Resend code',
                style: AppText.body.copyWith(color: AppColors.yellow),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
