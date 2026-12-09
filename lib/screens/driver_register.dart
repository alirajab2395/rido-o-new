import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Driver registration: personal + vehicle details and the six
/// required documents. On submit the documents are uploaded to
/// Firebase Storage and the profile is saved with status 'pending'
/// for admin review.
///
/// Driver gender cannot be changed later (it drives women-only
/// request matching) — only an admin can correct it.
class DriverRegisterScreen extends StatefulWidget {
  const DriverRegisterScreen({super.key});

  @override
  State<DriverRegisterScreen> createState() => _DriverRegisterScreenState();
}

class _DriverRegisterScreenState extends State<DriverRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _plateController = TextEditingController();
  final _colourController = TextEditingController();
  final _picker = ImagePicker();

  String _gender = 'Male';
  VehicleType _vehicleType = VehicleType.bike;

  /// kind -> picked file. All six are required before submit.
  final Map<String, XFile?> _picked = {
    'cnic_front': null,
    'cnic_back': null,
    'licence': null,
    'driver_photo': null,
    'vehicle_book': null,
    'vehicle_photo': null,
  };

  bool _submitting = false;
  bool _loading = true;

  static const Map<String, String> _docLabels = {
    'cnic_front': 'CNIC Front',
    'cnic_back': 'CNIC Back',
    'licence': 'Driving Licence',
    'driver_photo': 'Driver Photo',
    'vehicle_book': 'Vehicle Book',
    'vehicle_photo': 'Vehicle Photo',
  };

  @override
  void initState() {
    super.initState();
    _nameController.text = appState.user?.name ?? '';
    final userGender = appState.user?.gender ?? '';
    if (userGender == 'Male' || userGender == 'Female') {
      _gender = userGender;
    }
    _load();
  }

  Future<void> _load() async {
    final uid = appState.user?.uid;
    if (uid != null) {
      try {
        await appState.loadDriver(uid);
      } catch (e) {
        if (mounted) showError(context, e);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _plateController.dispose();
    _colourController.dispose();
    super.dispose();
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
              onTap: () =>
                  Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () =>
                  Navigator.of(sheetContext).pop(ImageSource.gallery),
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final missing = _docLabels.keys.where((k) => _picked[k] == null).toList();
    if (missing.isNotEmpty) {
      showError(
        context,
        'Please upload all documents. Missing: '
            '${missing.map((k) => _docLabels[k]).join(', ')}.',
      );
      return;
    }
    final uid = appState.user?.uid;
    if (uid == null) {
      showError(context, 'You are not signed in. Please log in again.');
      return;
    }
    setState(() => _submitting = true);
    try {
      final urls = <String, String>{};
      for (final entry in _picked.entries) {
        final file = entry.value;
        if (file == null) continue;
        urls[entry.key] = await appState.firebase.uploadDocument(
          uid: uid,
          kind: entry.key,
          file: File(file.path),
        );
      }
      await appState.firebase.saveDriver(
        DriverProfile(
          uid: uid,
          status: 'pending',
          gender: _gender,
          vehicleType: _vehicleType,
          make: _makeController.text.trim(),
          model: _modelController.text.trim(),
          plate: _plateController.text.trim(),
          colour: _colourController.text.trim(),
          documents: urls,
        ),
      );
      await appState.loadDriver(uid);
      if (mounted) {
        showMessage(context, 'Application submitted. Pending admin approval.');
        setState(() {});
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _refresh() async {
    final uid = appState.user?.uid;
    if (uid == null) return;
    try {
      await appState.loadDriver(uid);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Driver Registration')),
        body: const LoadingView(),
      );
    }
    if (appState.driver?.status == 'pending') {
      return _buildPendingView();
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Driver Registration')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader(
                title: 'Become a Driver',
                subtitle: 'Fill in your details and upload your documents.',
              ),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required.' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _gender,
                decoration: const InputDecoration(labelText: 'Gender'),
                items: const [
                  DropdownMenuItem(value: 'Male', child: Text('Male')),
                  DropdownMenuItem(value: 'Female', child: Text('Female')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _gender = v);
                },
              ),
              const SizedBox(height: 4),
              const Text(
                'Gender cannot be changed later — the admin corrects it if needed.',
                style: AppText.subtitle,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<VehicleType>(
                value: _vehicleType,
                decoration:
                    const InputDecoration(labelText: 'Vehicle Type'),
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
                decoration:
                    const InputDecoration(labelText: 'Plate Number'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Plate number is required.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _colourController,
                decoration: const InputDecoration(labelText: 'Colour'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Colour is required.'
                    : null,
              ),
              const SectionHeader(title: 'Documents'),
              ..._docLabels.entries.map((e) => _buildDocTile(e.key, e.value)),
              const SizedBox(height: 20),
              YellowButton(
                label: _submitting ? 'Submitting…' : 'Submit Application',
                onPressed: _submitting ? null : _submit,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocTile(String kind, String label) {
    final picked = _picked[kind];
    return Card(
      child: ListTile(
        leading: Icon(
          picked != null ? Icons.check_circle : Icons.upload_file,
          color: picked != null ? AppColors.green : AppColors.yellow,
        ),
        title: Text(label, style: AppText.label),
        subtitle: picked != null
            ? Text(
                'Uploaded',
                style: AppText.subtitle.copyWith(color: AppColors.green),
              )
            : const Text('Tap to upload', style: AppText.subtitle),
        trailing: TextButton(
          onPressed: () => _pickDocument(kind),
          child: Text(picked != null ? 'Change' : 'Upload'),
        ),
      ),
    );
  }

  Widget _buildPendingView() {
    final driver = appState.driver!;
    return Scaffold(
      appBar: AppBar(title: const Text('Application Pending')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.hourglass_top,
              size: 64,
              color: AppColors.yellow,
            ),
            const SizedBox(height: 16),
            const Text(
              'Pending Approval',
              style: AppText.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Your application has been submitted. The admin will '
              'review your documents and approve your account.',
              style: AppText.subtitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            const SectionHeader(title: 'Submitted Details'),
            InfoRow(label: 'Name', value: appState.user?.name ?? ''),
            InfoRow(label: 'Gender', value: driver.gender),
            InfoRow(
              label: 'Vehicle',
              value: '${driver.vehicleType.label} — '
                  '${driver.make} ${driver.model}',
            ),
            InfoRow(label: 'Plate', value: driver.plate),
            InfoRow(label: 'Colour', value: driver.colour),
            InfoRow(label: 'Status', value: 'Pending'),
            const SizedBox(height: 8),
            const Text(
              'Uploaded documents: '
              'CNIC front, CNIC back, driving licence, driver photo, '
              'vehicle book, vehicle photo.',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 24),
            YellowButton(label: 'Refresh Status', onPressed: _refresh),
          ],
        ),
      ),
    );
  }
}
