import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Withdrawal request. Withdrawable = balance − minimum balance.
/// The admin pays manually; the request holds the amount until paid
/// or rejected (see FirebaseService.requestWithdrawal).
class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key});

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  final _formKey = GlobalKey<FormState>();
  final _bankController = TextEditingController();
  final _accountNameController = TextEditingController();
  final _accountNumberController = TextEditingController();
  final _amountController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _bankController.dispose();
    _accountNameController.dispose();
    _accountNumberController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit(int withdrawable) async {
    if (!_formKey.currentState!.validate()) return;
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0 || amount > withdrawable) {
      showError(
        context,
        'Amount must be more than Rs 0 and at most Rs $withdrawable.',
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
      await appState.firebase.requestWithdrawal(
        driverId: uid,
        bank: _bankController.text.trim(),
        accountName: _accountNameController.text.trim(),
        accountNumber: _accountNumberController.text.trim(),
        amount: amount,
      );
      if (mounted) {
        showMessage(
          context,
          'Withdrawal request submitted. Admin pays manually within 24 hours.',
        );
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
    final uid = appState.user?.uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Withdraw')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Withdraw')),
      body: FutureBuilder<int>(
        future: appState.firebase.walletBalance(uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return EmptyState(message: 'Error: ${snapshot.error}');
          }
          final balance = snapshot.data ?? 0;
          final vehicleType = appState.driver?.vehicleType;
          final minBalance = vehicleType == null
              ? appState.settings.minWalletBalanceCar
              : appState.settings.minBalanceFor(vehicleType);
          final withdrawable = balance - minBalance;
          final withdrawableShown = withdrawable > 0 ? withdrawable : 0;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Balance', style: AppText.label),
                          Text('Rs $balance', style: AppText.price),
                          const SizedBox(height: 8),
                          InfoRow(
                            label: 'Withdrawable',
                            value: 'Rs $withdrawableShown',
                            valueColor: AppColors.green,
                          ),
                          InfoRow(
                            label: 'Minimum balance kept',
                            value: 'Rs $minBalance',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (withdrawable <= 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'Your balance is at or below the minimum — '
                        'deposit first to withdraw.',
                        style: AppText.subtitle,
                      ),
                    ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _bankController,
                    decoration: const InputDecoration(labelText: 'Bank'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Bank is required.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _accountNameController,
                    decoration: const InputDecoration(
                      labelText: 'Account Holder Name',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Account holder name is required.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _accountNumberController,
                    decoration: const InputDecoration(
                      labelText: 'Bank Account Number',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Account number is required.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Amount (Rs)'),
                    validator: (v) {
                      final amount = int.tryParse((v ?? '').trim());
                      if (amount == null) return 'Enter a valid amount.';
                      if (amount <= 0) {
                        return 'Amount must be more than Rs 0.';
                      }
                      if (amount > withdrawableShown) {
                        return 'Amount exceeds withdrawable balance '
                            '(Rs $withdrawableShown).';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  YellowButton(
                    label: _submitting
                        ? 'Submitting…'
                        : 'Submit Withdrawal Request',
                    onPressed: _submitting || withdrawable <= 0
                        ? null
                        : () => _submit(withdrawable),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
