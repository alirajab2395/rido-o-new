import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'rating.dart';
import 'sos.dart';

/// Live ride screen, shared by rider and driver (see [isPassenger]).
/// Streams the ride, shows the driver marker live, and handles
/// call / share / SOS / cancel / rating.
class ActiveRideScreen extends StatefulWidget {
  final Ride ride;
  final bool isPassenger;

  const ActiveRideScreen({
    super.key,
    required this.ride,
    required this.isPassenger,
  });

  @override
  State<ActiveRideScreen> createState() => _ActiveRideScreenState();
}

class _ActiveRideScreenState extends State<ActiveRideScreen> {
  DriverProfile? _driver;
  List<LatLng>? _routePolyline;

  Stream<Ride?>? _rideStream;
  Stream<DriverProfile?>? _driverStream;

  @override
  void initState() {
    super.initState();
    _rideStream = appState.firebase.rideStream(widget.ride.id);
    _driverStream = appState.firebase.driverStream(widget.ride.driverId);
    _loadDriver();
    _loadRoute();
  }

  Future<void> _loadDriver() async {
    try {
      final driver =
          await appState.firebase.fetchDriver(widget.ride.driverId);
      if (!mounted) return;
      setState(() => _driver = driver);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _loadRoute() async {
    try {
      final routeInfo = await LocationService.route(
        origin: LatLng(widget.ride.pickup.lat, widget.ride.pickup.lng),
        destination: LatLng(widget.ride.drop.lat, widget.ride.drop.lng),
      );
      if (!mounted) return;
      setState(() => _routePolyline = routeInfo.polyline);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _callDriver(Ride ride) async {
    try {
      final driverUser = await appState.firebase.fetchUser(ride.driverId);
      final phone = driverUser?.phone ?? '';
      if (!mounted) return;
      if (phone.isEmpty) {
        showError(context, 'Driver phone number is not available.');
        return;
      }
      final ok = await launchUrl(Uri.parse('tel:$phone'));
      if (!ok && mounted) {
        showError(context, 'Could not open the phone app.');
      }
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _shareTrip(Ride ride) async {
    final text =
        'Rido-O ride\nRide: ${ride.id}\nDriver: ${ride.driverName}\n'
        'Vehicle: ${ride.vehicleLabel} (${ride.plate})\n'
        'Fare: Rs ${ride.agreedFare}\n'
        'Pickup: ${ride.pickup.address}\nDrop: ${ride.drop.address}';
    // NOTE: there is no live tracking page yet — a public tracking
    // page needs Firebase Hosting. Only the plain-text summary above
    // is shared; no tracking URL is invented.
    final uri = Uri.parse(
      'https://wa.me/?text=${Uri.encodeComponent(text)}',
    );
    try {
      final ok = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        showError(context, 'Could not open WhatsApp.');
      }
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _cancelRide(Ride ride) async {
    if (widget.isPassenger) {
      const reasons = [
        'Driver is late',
        'Changed my plan',
        'Wrong pickup location',
        'Found another ride',
      ];
      final reason = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Why are you cancelling?'),
          children: reasons
              .map(
                (r) => SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(r, style: AppText.body),
                  ),
                ),
              )
              .toList(),
        ),
      );
      if (reason == null || !mounted) return;
      try {
        await appState.firebase.updateRideState(
          ride.id,
          'cancelled_by_passenger',
          cancelReason: reason,
          cancelledBy: 'passenger',
        );
        if (!mounted) return;
        showMessage(context, 'Ride cancelled.');
        Navigator.of(context).pop();
      } catch (e) {
        if (!mounted) return;
        showError(context, e);
      }
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel this ride?'),
          content: const Text(
            'The passenger will be notified that the ride was cancelled.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep ride'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Cancel ride'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await appState.firebase.updateRideState(
          ride.id,
          'cancelled_by_driver',
          cancelledBy: 'driver',
        );
        if (!mounted) return;
        showMessage(context, 'Ride cancelled.');
        Navigator.of(context).pop();
      } catch (e) {
        if (!mounted) return;
        showError(context, e);
      }
    }
  }

  Set<Marker> _markers(Ride ride, DriverProfile? liveDriver) {
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('pickup'),
        position: LatLng(ride.pickup.lat, ride.pickup.lng),
        infoWindow: InfoWindow(title: 'Pickup — ${ride.pickup.address}'),
      ),
      Marker(
        markerId: const MarkerId('drop'),
        position: LatLng(ride.drop.lat, ride.drop.lng),
        infoWindow: InfoWindow(title: 'Drop-off — ${ride.drop.address}'),
      ),
    };
    final lat = liveDriver?.lat;
    final lng = liveDriver?.lng;
    if (lat != null && lng != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('driver'),
          position: LatLng(lat, lng),
          infoWindow: InfoWindow(title: 'Driver — ${ride.driverName}'),
        ),
      );
    }
    return markers;
  }

  Set<Polyline> get _polylines {
    final polyline = _routePolyline;
    if (polyline == null || polyline.isEmpty) return {};
    return {
      Polyline(
        polylineId: const PolylineId('route'),
        points: polyline,
        color: AppColors.yellow,
        width: 4,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your ride')),
      body: StreamBuilder<Ride?>(
        stream: _rideStream,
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
          final ride = snapshot.data ?? widget.ride;
          final isCancelled = ride.state.startsWith('cancelled');
          final isCompleted = ride.state == 'completed';
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StreamBuilder<DriverProfile?>(
                  stream: _driverStream,
                  builder: (context, driverSnapshot) {
                    final liveDriver = driverSnapshot.data;
                    return RealMap(
                      center: LatLng(
                        liveDriver?.lat ?? ride.pickup.lat,
                        liveDriver?.lng ?? ride.pickup.lng,
                      ),
                      markers: _markers(ride, liveDriver),
                      polylines: _polylines,
                      height: 300,
                    );
                  },
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                ride.driverName,
                                style: AppText.title.copyWith(fontSize: 20),
                              ),
                            ),
                            StarsDisplay(rating: _driver?.rating ?? 0.0),
                          ],
                        ),
                        const SizedBox(height: 8),
                        InfoRow(
                          label: 'Vehicle',
                          value: ride.vehicleLabel,
                        ),
                        InfoRow(label: 'Plate', value: ride.plate),
                        InfoRow(
                          label: 'Agreed fare',
                          value: 'Rs ${ride.agreedFare}',
                        ),
                        InfoRow(label: 'Status', value: ride.state),
                        if (isCancelled && ride.cancelReason != null)
                          InfoRow(
                            label: 'Cancel reason',
                            value: ride.cancelReason!,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (!isCancelled && !isCompleted) ...[
                  Row(
                    children: [
                      Expanded(
                        child: YellowButton(
                          label: 'Call Driver',
                          onPressed: () => _callDriver(ride),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: YellowButton(
                          label: 'Share Trip Link',
                          onPressed: () => _shareTrip(ride),
                          outline: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  YellowButton(
                    label: 'SOS',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SosScreen(ride: ride),
                        ),
                      );
                    },
                    outline: true,
                  ),
                  const SizedBox(height: 12),
                  YellowButton(
                    label: 'Cancel Ride',
                    onPressed: () => _cancelRide(ride),
                    outline: true,
                  ),
                ],
                if (isCompleted) ...[
                  const SizedBox(height: 8),
                  YellowButton(
                    label: 'Rate this ride',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => RatingScreen(
                            ride: ride,
                            isPassenger: widget.isPassenger,
                          ),
                        ),
                      );
                    },
                  ),
                ],
                if (isCancelled)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'This ride was cancelled.',
                      style: AppText.subtitle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }
}
