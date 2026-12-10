import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/fare_service.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Driver radar: open ride requests near the driver, filtered by
/// vehicle type, radar radius and the women-only rules. The driver
/// accepts at the offered fare or counters above the offer floor.
class DriverRadarScreen extends StatefulWidget {
  const DriverRadarScreen({super.key});

  @override
  State<DriverRadarScreen> createState() => _DriverRadarScreenState();
}

class _DriverRadarScreenState extends State<DriverRadarScreen> {
  bool _loading = true;
  List<({RideRequest request, double distanceKm})> _requests = [];
  LatLng? _driverLatLng;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // Refresh the expiry countdown text every second.
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<(double, double)?> _driverLocation() async {
    final driver = appState.driver;
    if (driver?.lat != null && driver?.lng != null) {
      return (driver!.lat!, driver.lng!);
    }
    try {
      final pos = await LocationService.currentPosition();
      return (pos.latitude, pos.longitude);
    } catch (e) {
      if (mounted) showError(context, e);
      return null;
    }
  }

  /// A women-only request is shown only to female drivers,
  /// unless male fallback has been allowed for that request.
  bool _visibleToDriver(RideRequest request, DriverProfile driver) {
    if (request.womenOnly &&
        driver.gender != 'Female' &&
        !request.maleFallbackAllowed) {
      return false;
    }
    return request.vehicleType == driver.vehicleType;
  }

  Future<void> _load() async {
    final driver = appState.driver;
    if (driver == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final loc = await _driverLocation();
      if (loc == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final requests = await appState.firebase.fetchOpenRequests();
      final filtered = <({RideRequest request, double distanceKm})>[];
      for (final request in requests) {
        if (!_visibleToDriver(request, driver)) continue;
        final distance = haversineKm(
          loc.$1,
          loc.$2,
          request.pickup.lat,
          request.pickup.lng,
        );
        if (distance <= appState.settings.radarRadiusKm) {
          filtered.add((request: request, distanceKm: distance));
        }
      }
      filtered.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      if (mounted) {
        setState(() {
          _requests = filtered;
          _driverLatLng = LatLng(loc.$1, loc.$2);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
        setState(() => _loading = false);
      }
    }
  }

  /// Map markers: the driver, plus every visible request's
  /// pickup (green) and drop-off (red).
  List<MapMarker> get _markers {
    final markers = <MapMarker>[];
    final driverPos = _driverLatLng;
    if (driverPos != null) {
      markers.add(
        MapMarker(
          point: driverPos,
          title: 'You',
          color: AppColors.yellow,
        ),
      );
    }
    for (final item in _requests) {
      final request = item.request;
      markers.add(
        MapMarker(
          point: LatLng(request.pickup.lat, request.pickup.lng),
          title: 'Pickup — ${request.pickup.address}',
          color: AppColors.green,
        ),
      );
      markers.add(
        MapMarker(
          point: LatLng(request.drop.lat, request.drop.lng),
          title: 'Drop-off — ${request.drop.address}',
          color: AppColors.red,
        ),
      );
    }
    return markers;
  }

  String _countdownText(RideRequest request) {
    final expiresAt = request.expiresAt;
    if (expiresAt == null) return 'No expiry set';
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining.isNegative) return 'Expired';
    final seconds = remaining.inSeconds;
    if (seconds >= 60) {
      return 'Expires in ${seconds ~/ 60}m ${seconds % 60}s';
    }
    return 'Expires in ${seconds}s';
  }

  Future<void> _showOfferDialog(RideRequest request) async {
    final fareController = TextEditingController(
      text: request.offeredFare.toString(),
    );
    final floor = FareService.offerFloor(
      suggestedFare: request.suggestedFare,
      settings: appState.settings,
    );
    var isCounter = false;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Send Offer'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InfoRow(label: 'Pickup', value: request.pickup.address),
                    InfoRow(label: 'Drop', value: request.drop.address),
                    InfoRow(
                      label: 'Suggested fare',
                      value: 'Rs ${request.suggestedFare}',
                    ),
                    InfoRow(
                      label: 'Offered fare',
                      value: 'Rs ${request.offeredFare}',
                    ),
                    InfoRow(
                      label: 'Minimum counter',
                      value: 'Rs $floor',
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        ChoiceChip(
                          label: const Text('Accept offered fare'),
                          selected: !isCounter,
                          onSelected: (_) =>
                              setDialogState(() => isCounter = false),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Counter'),
                          selected: isCounter,
                          onSelected: (_) =>
                              setDialogState(() => isCounter = true),
                        ),
                      ],
                    ),
                    if (isCounter) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: fareController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Your fare (min Rs $floor)',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    if (isCounter) {
                      final fare = int.tryParse(fareController.text.trim());
                      if (fare == null || fare < floor) {
                        showError(
                          dialogContext,
                          'Counter fare must be at least Rs $floor.',
                        );
                        return;
                      }
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Send Offer'),
                ),
              ],
            );
          },
        );
      },
    );
    // Read the counter fare before disposing the controller.
    final counterFareText = fareController.text.trim();
    final counterFare = int.tryParse(counterFareText);
    fareController.dispose();
    if (submitted != true) return;

    final chosenFare =
        isCounter ? (counterFare ?? request.offeredFare) : request.offeredFare;
    final driver = appState.driver;
    try {
      // NOTE: ETA is a placeholder (5 min) until the OSRM route
      // ETA is wired in; see LocationService.route for the real
      // ETA source.
      await appState.firebase.submitOffer(
        request.id,
        Offer(
          id: '',
          driverId: appState.user!.uid,
          driverName: appState.user!.name,
          driverRating: driver?.rating ?? 0,
          driverRides: driver?.totalRides ?? 0,
          vehicleLabel: '${driver?.make ?? ''} ${driver?.model ?? ''}'.trim(),
          plate: driver?.plate ?? '',
          etaMinutes: 5,
          fare: chosenFare,
          type: isCounter ? 'counter' : 'accept',
          expiresAt: DateTime.now().add(
            Duration(seconds: appState.settings.offerExpirySec),
          ),
        ),
      );
      if (mounted) {
        showMessage(context, 'Offer sent to the passenger.');
        _load();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ride Requests')),
        body: const LoadingView(),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ride Requests'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: Column(
        children: [
          // The map is always shown — centred on the driver when
          // known, otherwise on Chakwal. A missing GPS fix no
          // longer hides the whole screen.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: RealMap(
              center: _driverLatLng ?? LocationService.chakwalCenter,
              markers: _markers,
              height: 220,
            ),
          ),
          if (_driverLatLng == null)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Your location is unavailable — showing Chakwal. '
                'Turn on GPS and refresh to see nearby requests.',
                style: AppText.subtitle,
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: _requests.isEmpty
                ? const EmptyState(
                    message: 'No ride requests near you right now.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _requests.length,
                    itemBuilder: (context, index) {
                      final item = _requests[index];
                      final request = item.request;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(request.pickup.address,
                                  style: AppText.label),
                              const SizedBox(height: 4),
                              Text('→ ${request.drop.address}',
                                  style: AppText.subtitle),
                              const SizedBox(height: 8),
                              InfoRow(
                                label: 'Distance',
                                value:
                                    '${item.distanceKm.toStringAsFixed(1)} km',
                              ),
                              InfoRow(
                                label: 'Offered fare',
                                value: 'Rs ${request.offeredFare}',
                                valueColor: AppColors.yellow,
                              ),
                              InfoRow(
                                label: 'Suggested fare',
                                value: 'Rs ${request.suggestedFare}',
                              ),
                              InfoRow(
                                label: 'Status',
                                value: _countdownText(request),
                                valueColor: request.expiresAt != null &&
                                        request.expiresAt!
                                            .isBefore(DateTime.now())
                                    ? AppColors.red
                                    : AppColors.text,
                              ),
                              if (request.womenOnly)
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Women-only request',
                                    style: AppText.subtitle,
                                  ),
                                ),
                              const SizedBox(height: 12),
                              YellowButton(
                                label: 'Approach',
                                onPressed: () => _showOfferDialog(request),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
