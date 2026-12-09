import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/firebase_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'rider_home.dart';

/// Passenger sign-up (single step): Name, Surname, Phone no,
/// Email, Gender, Password, Confirm password, 4-digit PIN code.
/// Creates a Firebase email/password account using the synthetic
/// email derived from the phone number (no OTP). The PIN is stored
/// on the user document in Firestore.
///
/// One phone number = one Auth account: if the phone already has
/// an account (e.g. a driver adding the passenger role), the
/// sign-up signs in to that account and attaches the rider role
/// instead of failing. When opened while already signed in, the
/// details are pre-filled and no password is asked again.
class PassengerRegisterScreen extends StatefulWidget {
  const PassengerRegisterScreen({super.key});

  @override
  State<PassengerRegisterScreen> createState() =>
      _PassengerRegisterScreenState();
}

class _PassengerRegisterScreenState extends State<PassengerRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _surnameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _pinController = TextEditingController();

  String _gender = 'Male';
  bool _busy = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  // True when opened while already signed in (a driver adding the
  // passenger role): details are pre-filled from that account.
  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    final existing = appState.user;
    if (existing != null) {
      _prefilled = true;
      _nameController.text = existing.name;
      _surnameController.text = existing.surname;
      _phoneController.text =
          existing.phone.replaceFirst('+92', '');
      _emailController.text = existing.email;
      _gender = existing.gender.isEmpty ? 'Male' : existing.gender;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _surnameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String _digits() {
    var digits = _phoneController.text.trim();
    if (digits.startsWith('0')) digits = digits.substring(1);
    return digits;
  }

  Future<void> _createAccount() async {
    if (!_formKey.currentState!.validate()) return;
    final digits = _digits();
    final name = _nameController.text.trim();
    final surname = _surnameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final pin = _pinController.text.trim();
    setState(() => _busy = true);
    try {
      final synthetic = FirebaseService.syntheticEmail(digits);
      String uid;
      final signedIn = appState.user;
      if (_prefilled &&
          signedIn != null &&
          signedIn.phone == '+92$digits') {
        // Already signed in as this account (a driver adding the
        // passenger role) — no Auth call is needed.
        uid = signedIn.uid;
      } else {
        final result = await appState.firebase.signUpOrSignIn(
          email: synthetic,
          password: password,
        );
        uid = result.credential.user?.uid ?? '';
        if (uid.isEmpty) {
          throw StateError('Sign-up failed — no user returned.');
        }
        if (result.isNew) {
          final user = AppUser(
            uid: uid,
            role: 'rider',
            phone: '+92$digits',
            name: name,
            surname: surname,
            email: email,
            gender: _gender,
            pin: pin,
            status: 'active',
          );
          await appState.firebase.saveUser(user);
          appState.user = user;
          await appState.saveSession(uid: uid, role: 'rider', name: name);
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const RiderHomeScreen()),
            (_) => false,
          );
          return;
        }
      }
      // Existing account: attach the rider role to the same
      // account instead of failing.
      final existing = await appState.firebase.fetchUser(uid);
      if (existing == null) {
        final user = AppUser(
          uid: uid,
          role: 'rider',
          phone: '+92$digits',
          name: name,
          surname: surname,
          email: email,
          gender: _gender,
          pin: pin,
          status: 'active',
        );
        await appState.firebase.saveUser(user);
        appState.user = user;
      } else {
        await appState.firebase.attachRole(uid, 'rider');
        await appState.firebase.updateUserFields(uid, {
          'name': name,
          'surname': surname,
          'email': email,
          'gender': _gender,
          'pin': pin,
        });
        appState.user = existing.copyWith(
          role: 'rider',
          roles: {...existing.roles, 'rider'}.toList(),
          name: name,
          surname: surname,
          email: email,
          gender: _gender,
          pin: pin,
        );
      }
      await appState.saveSession(uid: uid, role: 'rider', name: name);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RiderHomeScreen()),
        (_) => false,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _genderToggle() {
    return Row(
      children: [
        Expanded(
          child: YellowButton(
            label: 'Male',
            outline: _gender != 'Male',
            onPressed: _busy ? null : () => setState(() => _gender = 'Male'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: YellowButton(
            label: 'Female',
            outline: _gender != 'Female',
            onPressed:
                _busy ? null : () => setState(() => _gender = 'Female'),
          ),
        ),
      ],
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
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Create account', style: AppText.title),
              const SizedBox(height: 4),
              const Text('Passenger', style: AppText.subtitle),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Name is required.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _surnameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Surname'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Surname is required.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                readOnly: _prefilled,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Phone no',
                  hintText: '3007654321',
                  prefixText: '+92 ',
                ),
                validator: (v) {
                  var digits = (v ?? '').trim();
                  if (digits.startsWith('0')) {
                    digits = digits.substring(1);
                  }
                  return digits.length != 10
                      ? 'Enter a valid 10-digit mobile number.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) {
                  final value = (v ?? '').trim();
                  if (value.isEmpty) return 'Email is required.';
                  if (!value.contains('@') || !value.contains('.')) {
                    return 'Enter a valid email address.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const Text('Gender', style: AppText.label),
              const SizedBox(height: 8),
              _genderToggle(),
              if (!_prefilled) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'At least 6 characters.',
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
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Password must be at least 6 characters.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: 'Confirm password',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () => setState(
                        () => _obscureConfirmPassword =
                            !_obscureConfirmPassword,
                      ),
                    ),
                  ),
                  validator: (v) => v != _passwordController.text
                      ? 'Passwords do not match.'
                      : null,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  labelText: '4 digit Pin code',
                  hintText: '1234',
                ),
                validator: (v) => (v == null || v.trim().length != 4)
                    ? 'Enter a 4-digit PIN code.'
                    : null,
              ),
              const SizedBox(height: 20),
              YellowButton(
                label: _busy ? 'Please wait…' : 'Create account',
                onPressed: _busy ? null : _createAccount,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
