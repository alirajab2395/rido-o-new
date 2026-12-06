import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

String _formatDate(DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.day}/${date.month}/${date.year} '
      '${two(date.hour)}:${two(date.minute)}';
}

/// Ride history for the signed-in user — as a rider, or as a
/// driver when the signed-in role is driver. Rides older than the
/// retention setting are not shown.
class RideHistoryScreen extends StatefulWidget {
  const RideHistoryScreen({super.key});

  @override
  State<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends State<RideHistoryScreen> {
  Stream<List<Ride>>? _ridesStream;

  @override
  void initState() {
    super.initState();
    final uid = appState.user?.uid;
    if (uid != null) {
      _ridesStream = appState.firebase.ridesForUser(
        uid: uid,
        asDriver: appState.role == 'driver',
      );
    }
  }

  Future<void> _showDetails(Ride ride) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ride details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InfoRow(label: 'Driver', value: ride.driverName),
            InfoRow(label: 'Vehicle', value: ride.vehicleLabel),
            InfoRow(label: 'Plate', value: ride.plate),
            InfoRow(
              label: 'Pickup',
              value: ride.pickup.address,
            ),
            InfoRow(
              label: 'Drop-off',
              value: ride.drop.address,
            ),
            InfoRow(
              label: 'Fare',
              value: 'Rs ${ride.agreedFare}',
            ),
            InfoRow(
              label: 'Commission',
              value: 'Rs ${ride.commission}',
            ),
            InfoRow(
              label: 'Driver keeps',
              value: 'Rs ${ride.driverKeeps}',
            ),
            InfoRow(label: 'Status', value: ride.state),
            if (ride.passengerRating != null)
              InfoRow(
                label: 'Your rating',
                value: '${ride.passengerRating} / 5',
              ),
            if (ride.driverRating != null)
              InfoRow(
                label: 'Driver’s rating',
                value: '${ride.driverRating} / 5',
              ),
            if (ride.createdAt != null)
              InfoRow(
                label: 'Date',
                value: _formatDate(ride.createdAt!),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_ridesStream == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ride history')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    final cutoff = DateTime.now().subtract(
      Duration(days: appState.settings.rideHistoryRetentionDays),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Ride history')),
      body: StreamBuilder<List<Ride>>(
        stream: _ridesStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  snapshot.error.toString(),
                  style: AppText.subtitle,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          final rides = (snapshot.data ?? [])
              .where(
                (ride) =>
                    ride.createdAt == null ||
                    !ride.createdAt!.isBefore(cutoff),
              )
              .toList();
          if (rides.isEmpty) {
            return const EmptyState(message: 'No rides yet.');
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rides.length,
            itemBuilder: (context, i) {
              final ride = rides[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  title: Text(
                    '${ride.pickup.address}  →  ${ride.drop.address}',
                    style: AppText.body,
                  ),
                  subtitle: Text(
                    '${ride.createdAt == null ? '' : '${_formatDate(ride.createdAt!)}  •  '}'
                    '${ride.state}',
                    style: AppText.subtitle,
                  ),
                  trailing: Text(
                    'Rs ${ride.agreedFare}',
                    style: AppText.body.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.yellow,
                    ),
                  ),
                  onTap: () => _showDetails(ride),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
