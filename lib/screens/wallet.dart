import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'deposit.dart';
import 'withdraw.dart';

String _dateText(DateTime? d) {
  if (d == null) return '—';
  return '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// Driver wallet: current balance, held amount, minimum balance
/// and the full ledger from Firestore.
class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = appState.user?.uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Wallet')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FutureBuilder<List<int>>(
              future: Future.wait<int>([
                appState.firebase.walletBalance(uid),
                appState.firebase.walletHeld(uid),
              ]),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snapshot.hasError) {
                  return EmptyState(message: 'Error: ${snapshot.error}');
                }
                final balance = snapshot.data?[0] ?? 0;
                final held = snapshot.data?[1] ?? 0;
                final vehicleType = appState.driver?.vehicleType;
                final minBalance = vehicleType == null
                    ? appState.settings.minWalletBalanceCar
                    : appState.settings.minBalanceFor(vehicleType);
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Balance', style: AppText.label),
                        Text('Rs $balance', style: AppText.price),
                        const SizedBox(height: 12),
                        InfoRow(label: 'Held', value: 'Rs $held'),
                        InfoRow(
                          label: 'Minimum balance',
                          value: 'Rs $minBalance',
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            YellowButton(
              label: 'Deposit',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DepositScreen()),
                );
              },
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: 'Withdraw',
              outline: true,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WithdrawScreen()),
                );
              },
            ),
            const SizedBox(height: 12),
            const Text(
              'Commission is deducted automatically when a ride completes.',
              style: AppText.subtitle,
              textAlign: TextAlign.center,
            ),
            const SectionHeader(title: 'Transactions'),
            StreamBuilder<List<WalletTransaction>>(
              stream: appState.firebase.ledgerStream(uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snapshot.hasError) {
                  return EmptyState(message: 'Error: ${snapshot.error}');
                }
                final transactions = snapshot.data ?? [];
                if (transactions.isEmpty) {
                  return const EmptyState(
                    message: 'No transactions yet.',
                  );
                }
                return Column(
                  children: transactions.map((tx) {
                    final isCredit = tx.amount >= 0;
                    return Card(
                      child: ListTile(
                        title: Text(tx.type, style: AppText.label),
                        subtitle: Text(
                          '${tx.note ?? ''}\n${_dateText(tx.createdAt)}',
                          style: AppText.subtitle,
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${isCredit ? '+' : ''}Rs ${tx.amount}',
                              style: AppText.body.copyWith(
                                fontWeight: FontWeight.bold,
                                color:
                                    isCredit ? AppColors.green : AppColors.red,
                              ),
                            ),
                            Text(
                              'Bal Rs ${tx.balanceAfter}',
                              style: AppText.subtitle,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
