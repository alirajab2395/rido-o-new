import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Bank-transfer deposit (no JazzCash / Easypaisa).
/// Amount Rs 100–50,000, payment-slip upload required.
/// Bank details come from admin settings.
class DepositScreen extends StatefulWidget {
  const DepositScreen({super.key});

  @override
  State<DepositScreen> createState() => _DepositScreenState();
}

class _DepositScreenState extends State<DepositScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _picker = ImagePicker();
  XFile? _slip;
  bool _submitting = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickSlip() async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      setState(() => _slip = file);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_slip == null) {
      showError(context, 'Please upload the payment slip.');
      return;
    }
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null) {
      showError(context, 'Enter a valid amount.');
      return;
    }
    final uid = appState.user?.uid;
    if (uid == null) {
      showError(context, 'You are not signed in. Please log in again.');
      return;
    }
    setState(() => _submitting = true);
    try {
      await appState.firebase.requestDeposit(
        driverId: uid,
        amount: amount,
        slip: File(_slip!.path),
      );
      if (mounted) {
        showMessage(context, 'Deposit request sent. Admin will review it.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = appState.settings;
    final bankSet = settings.bankName.isNotEmpty ||
        settings.bankAccountTitle.isNotEmpty ||
        settings.bankAccountNumber.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Deposit')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Bank transfer only.', style: AppText.title),
              const SizedBox(height: 16),
              if (!bankSet)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Bank details are not set yet — please ask the admin '
                      'to add them.',
                      style: AppText.body,
                    ),
                  ),
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InfoRow(label: 'Bank', value: settings.bankName),
                        InfoRow(
                          label: 'Account Title',
                          value: settings.bankAccountTitle,
                        ),
                        InfoRow(
                          label: 'Account Number',
                          value: settings.bankAccountNumber,
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Amount (Rs 100–50,000)'),
                validator: (v) {
                  final amount = int.tryParse((v ?? '').trim());
                  if (amount == null) return 'Enter a valid amount.';
                  if (amount < 100 || amount > 50000) {
                    return 'Amount must be between Rs 100 and Rs 50,000.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: Icon(
                    _slip != null
                        ? Icons.check_circle
                        : Icons.upload_file,
                    color: _slip != null
                        ? AppColors.green
                        : AppColors.yellow,
                  ),
                  title: const Text('Payment Slip', style: AppText.label),
                  subtitle: _slip != null
                      ? Text(_slip!.name, style: AppText.subtitle)
                      : const Text(
                          'Upload the bank transfer slip (required)',
                          style: AppText.subtitle,
                        ),
                  trailing: TextButton(
                    onPressed: _pickSlip,
                    child: Text(_slip != null ? 'Change' : 'Upload'),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              YellowButton(
                label: _submitting ? 'Sending…' : 'Send Deposit Request',
                onPressed: _submitting ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
