import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'rating.dart';

/// Active trip for the driver, driven by the live ride state:
/// accepted -> drive to pickup, arrived -> waiting timer,
/// in_progress -> complete the trip, then rate the passenger.
class DriverTripScreen extends StatefulWidget {
  final Ride ride;

  const DriverTripScreen({super.key, required this.ride});

  @override
  State<DriverTripScreen> createState() => _DriverTripScreenState();
}

class _DriverTripScreenState extends State<DriverTripScreen> {
  AppUser? _passenger;
  bool _passengerLoading = true;
  Timer? _waitingTimer;
  DateTime? _arrivedAt;
  String _lastSeenState = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _lastSeenState = widget.ride.state;
    _loadPassenger();
    _waitingTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        // Only ticks the waiting display while the ride is 'arrived'.
        if (_arrivedAt != null && mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _waitingTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPassenger() async {
    try {
      final passenger =
          await appState.firebase.fetchUser(widget.ride.passengerId);
      if (mounted) {
        setState(() {
          _passenger = passenger;
          _passengerLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
        setState(() => _passengerLoading = false);
      }
    }
  }

  void _noteState(Ride ride) {
    if (ride.state == 'arrived' && _arrivedAt == null) {
      // The waiting timer starts from the moment this screen
      // first saw the ride as 'arrived' (local state).
      _arrivedAt = DateTime.now();
    }
    _lastSeenState = ride.state;
  }

  String _waitingText() {
    final arrivedAt = _arrivedAt;
    if (arrivedAt == null) return 'Waiting…';
    final elapsed = DateTime.now().difference(arrivedAt);
    final m = elapsed.inMinutes;
    final s = elapsed.inSeconds % 60;
    return 'Waiting ${m}m ${s.toString().padLeft(2, '0')}s';
  }

  bool get _noShowAvailable {
    final arrivedAt = _arrivedAt;
    if (arrivedAt == null) return false;
    return DateTime.now().difference(arrivedAt).inMinutes >= 5;
  }

  Future<void> _updateState(
    String rideId,
    String state, {
    String? cancelReason,
    String? cancelledBy,
  }) async {
    setState(() => _busy = true);
    try {
      await appState.firebase.updateRideState(
        rideId,
        state,
        cancelReason: cancelReason,
        cancelledBy: cancelledBy,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeTrip(Ride ride) async {
    setState(() => _busy = true);
    try {
      await appState.firebase.completeRide(ride: ride);
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                RatingScreen(ride: ride, isPassenger: false),
          ),
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _callPassenger() async {
    final phone = _passenger?.phone ?? '';
    if (phone.isEmpty) {
      showError(context, 'Passenger phone number is not available.');
      return;
    }
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
      if (!ok && mounted) {
        showError(context, 'Could not open the phone app.');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trip')),
      body: StreamBuilder<Ride?>(
        stream: appState.firebase.rideStream(widget.ride.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return EmptyState(message: 'Error: ${snapshot.error}');
          }
          final ride = snapshot.data;
          if (ride == null) {
            return const EmptyState(message: 'This ride no longer exists.');
          }
          if (ride.state != _lastSeenState) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _noteState(ride));
            });
          } else if (ride.state == 'arrived' && _arrivedAt == null) {
            _arrivedAt = DateTime.now();
          }
          return _buildBody(ride);
        },
      ),
    );
  }

  Widget _buildBody(Ride ride) {
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('pickup'),
        position: LatLng(ride.pickup.lat, ride.pickup.lng),
        infoWindow: InfoWindow(title: 'Pickup: ${ride.pickup.address}'),
      ),
      Marker(
        markerId: const MarkerId('drop'),
        position: LatLng(ride.drop.lat, ride.drop.lng),
        infoWindow: InfoWindow(title: 'Drop: ${ride.drop.address}'),
      ),
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RealMap(
            center: LatLng(ride.pickup.lat, ride.pickup.lng),
            markers: markers,
          ),
          const SizedBox(height: 16),
          Text(_stateTitle(ride.state), style: AppText.title),
          const SizedBox(height: 8),
          InfoRow(label: 'Pickup', value: ride.pickup.address),
          InfoRow(label: 'Drop', value: ride.drop.address),
          InfoRow(label: 'Passenger', value: _passenger?.name ?? '—'),
          const SizedBox(height: 16),
          if (_passengerLoading)
            const LoadingView()
          else ...[
            YellowButton(
              label: 'Call Passenger',
              outline: true,
              onPressed: _callPassenger,
            ),
            const SizedBox(height: 12),
          ],
          if (ride.state == 'accepted' ||
              ride.state == 'driver_en_route') ...[
            const Text(
              'Drive to pickup',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: _busy ? 'Please wait…' : 'I Have Arrived',
              onPressed: _busy
                  ? null
                  : () => _updateState(ride.id, 'arrived'),
            ),
          ],
          if (ride.state == 'arrived') ...[
            Text(_waitingText(), style: AppText.price),
            const SizedBox(height: 4),
            const Text(
              'Waiting time counted from when this screen first saw '
              'the ride as arrived.',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: _busy ? 'Please wait…' : 'Start Ride',
              onPressed: _busy
                  ? null
                  : () => _updateState(ride.id, 'in_progress'),
            ),
            if (_noShowAvailable) ...[
              const SizedBox(height: 12),
              YellowButton(
                label: 'Passenger did not show up — Cancel as no-show',
                outline: true,
                onPressed: _busy
                    ? null
                    : () => _updateState(
                          ride.id,
                          'no_show',
                          cancelReason: 'Passenger did not show up',
                          cancelledBy: 'driver',
                        ),
              ),
            ],
          ],
          if (ride.state == 'in_progress') ...[
            const Text('Trip in progress', style: AppText.subtitle),
            const SizedBox(height: 12),
            YellowButton(
              label: _busy ? 'Please wait…' : 'Complete Trip',
              onPressed: _busy ? null : () => _completeTrip(ride),
            ),
          ],
          if (ride.state == 'completed') ...[
            const Text(
              'Trip completed. Please rate the passenger.',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: 'Rate Passenger',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        RatingScreen(ride: ride, isPassenger: false),
                  ),
                );
              },
            ),
          ],
          if (ride.state == 'no_show' ||
              ride.state == 'cancelled_by_driver' ||
              ride.state == 'cancelled_by_passenger' ||
              ride.state == 'expired') ...[
            Text(
              'Ride ${ride.state.replaceAll('_', ' ')}.'
              '${ride.cancelReason != null ? ' ${ride.cancelReason}' : ''}',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: 'Back',
              outline: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          const SizedBox(height: 20),
          const SectionHeader(title: 'Fare Summary'),
          InfoRow(label: 'Agreed fare', value: 'Rs ${ride.agreedFare}'),
          InfoRow(label: 'Commission', value: 'Rs ${ride.commission}'),
          InfoRow(
            label: 'You keep',
            value: 'Rs ${ride.driverKeeps}',
            valueColor: AppColors.green,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  String _stateTitle(String state) {
    switch (state) {
      case 'accepted':
      case 'driver_en_route':
        return 'Drive to Pickup';
      case 'arrived':
        return 'Arrived — Waiting for Passenger';
      case 'in_progress':
        return 'Trip in Progress';
      case 'completed':
        return 'Trip Completed';
      case 'no_show':
        return 'Passenger No-Show';
      default:
        return state.replaceAll('_', ' ');
    }
  }
}
