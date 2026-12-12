import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firebase_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// OTP verification step of sign-up (passenger and driver).
///
/// Sends a real 6-digit SMS code to the +92 number through
/// Firebase Phone Auth as soon as the screen opens. The account
/// is NOT created by sending the code: only after the user
/// enters the correct code does [completeSignup] run (it signs
/// in with the verified phone credential and links the password
/// credential), and the screen pops with the account uid.
/// Backing out pops with null and no account is created. A wrong
/// code keeps the user on this screen to retype it — no new SMS
/// is sent for a typo.
///
/// Android auto-verification is handled too: if Firebase verifies
/// the number by itself, the screen completes without typing.
/// Resend is available after a 60-second cooldown. Wrong or
/// expired codes and too-many-requests show clear English
/// errors; nothing retries in a loop.
class OtpVerifyScreen extends StatefulWidget {
  /// 10-digit mobile number without the +92 prefix.
  final String digits;

  /// Runs only after the OTP is entered/auto-verified: finishes
  /// creating or linking the password account and returns its
  /// uid. Throwing a [StateError] with a clear message (for
  /// example "already has an account") shows that message here.
  final Future<String> Function(PhoneAuthCredential credential) completeSignup;

  const OtpVerifyScreen({
    super.key,
    required this.digits,
    required this.completeSignup,
  });

  @override
  State<OtpVerifyScreen> createState() => _OtpVerifyScreenState();
}

class _OtpVerifyScreenState extends State<OtpVerifyScreen> {
  final _codeController = TextEditingController();
  String? _verificationId;
  int? _resendToken;
  bool _sending = true;
  bool _verifying = false;
  bool _done = false;
  String? _error;
  int _cooldown = 0;
  Timer? _cooldownTimer;

  String get _phoneNumber => '+92${widget.digits}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendCode());
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _cooldown--);
      if (_cooldown <= 0) timer.cancel();
    });
  }

  Future<void> _sendCode({bool isResend = false}) async {
    if (_done) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await appState.firebase.sendOtp(
        phoneNumber: _phoneNumber,
        forceResendingToken: isResend ? _resendToken : null,
        verificationCompleted: (credential) {
          // Android auto-verified the number — no typing needed.
          _finish(credential);
        },
        verificationFailed: (error) {
          if (!mounted || _done) return;
          setState(() {
            _sending = false;
            _error = FirebaseService.friendlyAuthError(error);
          });
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted || _done) return;
          setState(() {
            _verificationId = verificationId;
            _resendToken = resendToken;
            _sending = false;
          });
          _startCooldown();
          showMessage(context, 'Code sent to $_phoneNumber.');
        },
        codeAutoRetrievalTimeout: (verificationId) {
          if (!mounted || _done) return;
          setState(() {
            _verificationId = verificationId;
            _sending = false;
          });
        },
      );
    } catch (e) {
      if (!mounted || _done) return;
      setState(() {
        _sending = false;
        _error = FirebaseService.friendlyAuthError(e);
      });
    }
  }

  /// Hands the verified credential to the sign-up completion
  /// step. Wrong/expired codes stay on this screen so the user
  /// can retype without a new SMS; other clear errors (already
  /// has an account, too many requests) are shown here too.
  Future<void> _finish(PhoneAuthCredential credential) async {
    if (_done || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final uid = await widget.completeSignup(credential);
      if (!mounted) return;
      _done = true;
      Navigator.of(context).pop(uid);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = FirebaseService.friendlyAuthError(e);
      });
      _codeController.clear();
    }
  }

  void _verify() {
    final code = _codeController.text.trim();
    if (_verificationId == null) {
      setState(
        () => _error = 'Please wait for the SMS code, or tap Resend code.',
      );
      return;
    }
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the SMS.');
      return;
    }
    _finish(
      FirebaseService.phoneCredential(
        verificationId: _verificationId!,
        smsCode: code,
      ),
    );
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
            const Text('Verify your number', style: AppText.title),
            const SizedBox(height: 8),
            Text(
              'We sent a 6-digit code by SMS to $_phoneNumber. '
              'Enter it below to create your account.',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 24),
            if (_sending) ...[
              const Center(
                child: CircularProgressIndicator(
                  color: AppColors.yellow,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Sending code…',
                style: AppText.subtitle,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
            ],
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              autofocus: true,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
                color: AppColors.text,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'SMS code',
                hintText: '------',
              ),
              onSubmitted: (_) => _verify(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.red,
                  fontSize: 15,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 20),
            YellowButton(
              label: _verifying ? 'Please wait…' : 'Verify and continue',
              onPressed: (_sending || _verifying) ? null : _verify,
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: (_sending || _cooldown > 0)
                  ? null
                  : () => _sendCode(isResend: true),
              child: Text(
                _cooldown > 0
                    ? 'Resend code in $_cooldown seconds'
                    : 'Resend code',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
