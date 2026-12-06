import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

String _dateText(DateTime? d) {
  if (d == null) return '—';
  return '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// Driver earnings: totals over completed rides plus a per-ride
/// breakdown. All figures come from Firestore rides.
class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = appState.user?.uid;
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Earnings')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Earnings')),
      body: StreamBuilder<List<Ride>>(
        stream: appState.firebase.ridesForUser(uid: uid, asDriver: true),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return EmptyState(message: 'Error: ${snapshot.error}');
          }
          final completed = (snapshot.data ?? [])
              .where((r) => r.state == 'completed')
              .toList();
          var totalEarned = 0;
          var totalCommission = 0;
          for (final ride in completed) {
            totalEarned += ride.driverKeeps;
            totalCommission += ride.commission;
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Earned', style: AppText.label),
                        Text('Rs $totalEarned', style: AppText.price),
                        const SizedBox(height: 12),
                        InfoRow(
                          label: 'Total commission paid',
                          value: 'Rs $totalCommission',
                        ),
                        InfoRow(
                          label: 'Completed rides',
                          value: '${completed.length}',
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionHeader(title: 'Ride History'),
                if (completed.isEmpty)
                  const EmptyState(
                    message: 'No completed rides yet.',
                  )
                else
                  ...completed.map(
                    (ride) => Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _dateText(ride.createdAt),
                              style: AppText.label,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ride.pickup.address} → ${ride.drop.address}',
                              style: AppText.subtitle,
                            ),
                            const SizedBox(height: 8),
                            InfoRow(
                              label: 'Fare',
                              value: 'Rs ${ride.agreedFare}',
                            ),
                            InfoRow(
                              label: 'Commission',
                              value: 'Rs ${ride.commission}',
                            ),
                            InfoRow(
                              label: 'You earned',
                              value: 'Rs ${ride.driverKeeps}',
                              valueColor: AppColors.green,
                            ),
                            if (ride.passengerRating != null)
                              InfoRow(
                                label: 'Passenger rating',
                                value: '${ride.passengerRating} / 5',
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
