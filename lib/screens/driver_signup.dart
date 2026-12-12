import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../services/firebase_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'driver_home.dart';
import 'otp_verify.dart';

/// Driver sign-up in 2 steps (Design 1).
///
/// Step 1 — Driver details: Name, Surname, Phone no, Email,
/// Gender, Password, Confirm password, 4-digit PIN code, plus
/// Live selfie, Driver photo, ID card front and ID card back —
/// all four documents are required. Yellow "Next" button.
///
/// Step 2 — Vehicle details: Vehicle type, Make, Model, Vehicle
/// registration number, Colour, Vehicle pic front, Vehicle pic
/// back, Driving license. Yellow "Submit account" button.
///
/// On submit the account is created AND opens straight to the
/// driver dashboard. The driver profile is saved with status
/// 'pending', so the menu shows "Approval Pending" on My Account
/// and the Go Live button stays off and locked until the admin
/// approves (the existing driverCanGoOnline gate).
///
/// On submit, when OTP is enabled (FirebaseService.kOtpEnabled),
/// an SMS OTP is sent to the +92 number and the account is only
/// created after the code is verified. OTP is temporarily OFF
/// (12 Dec 2026, billing verification pending — see
/// kOtpEnabled), so the account is created directly with
/// phone + password. Either way the password stays for
/// phone + password login. Documents upload to
/// Firebase Storage; if Storage is unavailable (Blaze not on
/// yet) the account is still created and the failed uploads are
/// reported instead of blocking the dashboard.
class DriverSignupScreen extends StatefulWidget {
  const DriverSignupScreen({super.key});

  @override
  State<DriverSignupScreen> createState() => _DriverSignupScreenState();
}

class _DriverSignupScreenState extends State<DriverSignupScreen> {
  final _formKeyStep1 = GlobalKey<FormState>();
  final _formKeyStep2 = GlobalKey<FormState>();
  final _picker = ImagePicker();

  int _step = 0;
  bool _busy = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  // True when opened while already signed in (a passenger adding
  // the driver role): details are pre-filled from that account
  // and no password is asked again.
  bool _prefilled = false;

  // Step 1 — personal details.
  final _nameController = TextEditingController();
  final _surnameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _pinController = TextEditingController();
  String _gender = 'Male';

  // Step 2 — vehicle details.
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _plateController = TextEditingController();
  final _colourController = TextEditingController();
  VehicleType _vehicleType = VehicleType.bike;

  /// kind -> picked file. Step 1 documents are all required.
  final Map<String, XFile?> _picked = {
    'live_selfie': null,
    'driver_photo': null,
    'id_front': null,
    'id_back': null,
    'vehicle_front': null,
    'vehicle_back': null,
    'licence': null,
  };

  static const Map<String, String> _docLabels = {
    'live_selfie': 'Live selfie',
    'driver_photo': 'Driver photo',
    'id_front': 'ID card — Front',
    'id_back': 'ID card — Back',
    'vehicle_front': 'Vehicle pic — Front',
    'vehicle_back': 'Vehicle pic — Back',
    'licence': 'Driving license',
  };

  static const List<String> _step1Docs = [
    'live_selfie',
    'driver_photo',
    'id_front',
    'id_back',
  ];

  static const List<String> _step2Docs = [
    'vehicle_front',
    'vehicle_back',
    'licence',
  ];

  @override
  void initState() {
    super.initState();
    final existing = appState.user;
    if (existing != null) {
      _prefilled = true;
      _nameController.text = existing.name;
      _surnameController.text = existing.surname;
      _phoneController.text = existing.phone.replaceFirst('+92', '');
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
    _makeController.dispose();
    _modelController.dispose();
    _plateController.dispose();
    _colourController.dispose();
    super.dispose();
  }

  String _digits() {
    var digits = _phoneController.text.trim();
    if (digits.startsWith('0')) digits = digits.substring(1);
    return digits;
  }

  Future<void> _pickDocument(String kind) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await _picker.pickImage(source: source);
      if (file == null) return;
      setState(() => _picked[kind] = file);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _nextStep() {
    if (!_formKeyStep1.currentState!.validate()) return;
    final missing = _step1Docs.where((k) => _picked[k] == null).toList();
    if (missing.isNotEmpty) {
      showError(
        context,
        'Please upload all required documents. Missing: '
        '${missing.map((k) => _docLabels[k]).join(', ')}.',
      );
      return;
    }
    setState(() => _step = 1);
  }

  Future<void> _submit() async {
    if (!_formKeyStep2.currentState!.validate()) return;
    final missing = _step2Docs.where((k) => _picked[k] == null).toList();
    if (missing.isNotEmpty) {
      showError(
        context,
        'Please upload all required documents. Missing: '
        '${missing.map((k) => _docLabels[k]).join(', ')}.',
      );
      return;
    }
    final digits = _digits();
    final name = _nameController.text.trim();
    final surname = _surnameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final pin = _pinController.text.trim();
    final signedIn = appState.user;
    final prefilledSamePhone =
        _prefilled && signedIn != null && signedIn.phone == '+92$digits';
    String? uid;
    if (FirebaseService.kOtpEnabled) {
      // OTP first: the account is created only after the SMS code
      // is verified on the OTP screen. Backing out of that screen
      // creates nothing and keeps the filled form and documents.
      uid = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => OtpVerifyScreen(
            digits: digits,
            completeSignup: (credential) async {
              if (prefilledSamePhone) {
                await appState.firebase.linkPhoneToCurrentUser(credential);
                return signedIn.uid;
              }
              return appState.firebase.completeOtpSignup(
                credential: credential,
                email: FirebaseService.syntheticEmail(digits),
                password: password,
              );
            },
          ),
        ),
      );
    } else {
      // OTP temporarily off (billing verification pending, see
      // FirebaseService.kOtpEnabled): create/sign in the account
      // directly with phone + password, as before OTP existed.
      setState(() => _busy = true);
      try {
        if (prefilledSamePhone) {
          uid = signedIn.uid;
        } else {
          final result = await appState.firebase.signUpOrSignIn(
            email: FirebaseService.syntheticEmail(digits),
            password: password,
          );
          uid = result.credential.user?.uid;
          if (uid == null || uid.isEmpty) {
            throw StateError('Sign-up failed — no user returned.');
          }
        }
      } catch (e) {
        if (mounted) {
          showError(context, FirebaseService.friendlyAuthError(e));
        }
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    if (uid == null || uid.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final existing = await appState.firebase.fetchUser(uid);
      if (existing == null) {
        final user = AppUser(
          uid: uid,
          role: 'driver',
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
      } else if (existing.isDriver) {
        if (!prefilledSamePhone) {
          await appState.firebase.signOut();
        }
        throw StateError(
          'This phone number already has an account. Please log in.',
        );
      } else {
        // Existing passenger account: attach the driver role to
        // the same account instead of failing.
        await appState.firebase.attachRole(uid, 'driver');
        await appState.firebase.updateUserFields(uid, {
          'name': name,
          'surname': surname,
          'email': email,
          'gender': _gender,
          'pin': pin,
        });
        appState.user = existing.copyWith(
          role: 'driver',
          roles: {...existing.roles, 'driver'}.toList(),
          name: name,
          surname: surname,
          email: email,
          gender: _gender,
          pin: pin,
        );
      }
      // Save the profile first with no documents, then upload each
      // document and attach its URL. If Storage is unavailable
      // (Blaze not on yet) the uploads fail, but the account is
      // still created and opens the dashboard — the failed uploads
      // are reported below instead of blocking sign-up.
      final driver = DriverProfile(
        uid: uid,
        status: 'pending',
        gender: _gender,
        vehicleType: _vehicleType,
        make: _makeController.text.trim(),
        model: _modelController.text.trim(),
        plate: _plateController.text.trim(),
        colour: _colourController.text.trim(),
        documents: {},
      );
      await appState.firebase.saveDriver(driver);
      final urls = <String, String>{};
      final failed = <String>[];
      for (final entry in _picked.entries) {
        final file = entry.value;
        if (file == null) continue;
        try {
          urls[entry.key] = await appState.firebase.uploadDocument(
            uid: uid,
            kind: entry.key,
            file: File(file.path),
          );
        } catch (_) {
          failed.add(_docLabels[entry.key] ?? entry.key);
        }
      }
      if (urls.isNotEmpty) {
        await appState.firebase.saveDriver(
          driver.copyWith(documents: urls),
        );
      }
      await appState.loadDriver(uid);
      await appState.saveSession(uid: uid, role: 'driver', name: name);
      if (!mounted) return;
      if (failed.isNotEmpty) {
        showError(
          context,
          'Account created, but these documents could not be '
          'uploaded (Storage unavailable): ${failed.join(', ')}. '
          'Your application is pending admin approval.',
        );
      } else {
        showMessage(context, 'Application submitted. Pending admin approval.');
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const DriverHomeScreen()),
        (_) => false,
      );
    } catch (e) {
      if (mounted) {
        showError(context, FirebaseService.friendlyAuthError(e));
      }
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
            onPressed: _busy ? null : () => setState(() => _gender = 'Female'),
          ),
        ),
      ],
    );
  }

  Widget _stepIndicator() {
    Widget circle(int index, bool done, bool active) {
      return Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active || done ? AppColors.yellow : AppColors.surface2,
          border: Border.all(
            color: active ? AppColors.yellow : AppColors.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          done ? '✓' : '${index + 1}',
          style: TextStyle(
            color: active || done ? AppColors.black : AppColors.muted,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      );
    }

    return Row(
      children: [
        circle(0, _step > 0, _step == 0),
        const SizedBox(width: 8),
        Text(
          'Driver details',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: _step == 0 ? AppColors.yellow : AppColors.muted,
          ),
        ),
        const Expanded(child: Divider(color: AppColors.border)),
        circle(1, false, _step == 1),
        const SizedBox(width: 8),
        Text(
          'Vehicle details',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: _step == 1 ? AppColors.yellow : AppColors.muted,
          ),
        ),
      ],
    );
  }

  Widget _docTile(String kind) {
    final label = _docLabels[kind]!;
    final picked = _picked[kind];
    return Card(
      child: ListTile(
        leading: Icon(
          picked != null ? Icons.check_circle : Icons.upload_file,
          color: picked != null ? AppColors.green : AppColors.yellow,
        ),
        title: Row(
          children: [
            Expanded(child: Text(label, style: AppText.label)),
            const Text(
              'Required',
              style: TextStyle(
                color: AppColors.red,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        subtitle: picked != null
            ? Text(
                'Uploaded',
                style: AppText.subtitle.copyWith(color: AppColors.green),
              )
            : const Text('Tap to upload', style: AppText.subtitle),
        trailing: TextButton(
          onPressed: _busy ? null : () => _pickDocument(kind),
          child: Text(picked != null ? 'Change' : 'Upload'),
        ),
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
            const Text('Create account', style: AppText.title),
            const SizedBox(height: 4),
            Text(
              'Driver — Step ${_step + 1} of 2',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 16),
            _stepIndicator(),
            const SizedBox(height: 20),
            if (_step == 0) _buildStep1() else _buildStep2(),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _formKeyStep1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Name is required.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _surnameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Surname'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Surname is required.' : null,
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
              if (digits.startsWith('0')) digits = digits.substring(1);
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
                    _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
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
                    () => _obscureConfirmPassword = !_obscureConfirmPassword,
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
          const SectionHeader(title: 'Documents'),
          ..._step1Docs.map(_docTile),
          const SizedBox(height: 20),
          YellowButton(
            label: 'Next',
            onPressed: _busy ? null : _nextStep,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    return Form(
      key: _formKeyStep2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<VehicleType>(
            value: _vehicleType,
            decoration: const InputDecoration(labelText: 'Vehicle Type'),
            items: VehicleType.values.map((type) {
              return DropdownMenuItem(
                value: type,
                child: Text('${type.label} — ${type.examples}'),
              );
            }).toList(),
            onChanged: (v) {
              if (v != null) setState(() => _vehicleType = v);
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Fare: Rs ${_vehicleType.baseFare} + Rs ${_vehicleType.perKm}/km',
            style: AppText.subtitle,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _makeController,
            decoration: const InputDecoration(labelText: 'Make'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Make is required.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _modelController,
            decoration: const InputDecoration(labelText: 'Model'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Model is required.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _plateController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Vehicle registration number',
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Registration number is required.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _colourController,
            decoration: const InputDecoration(labelText: 'Colour'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Colour is required.' : null,
          ),
          const SectionHeader(title: 'Documents'),
          ..._step2Docs.map(_docTile),
          const SizedBox(height: 20),
          YellowButton(
            label: _busy ? 'Please wait…' : 'Submit account',
            onPressed: _busy ? null : _submit,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _step = 0),
            child: const Text('Back to driver details'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
