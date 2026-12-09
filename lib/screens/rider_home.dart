import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/fare_service.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'offers.dart';
import 'profile.dart';

/// Rider home: pick a drop-off, choose a vehicle, see the fare,
/// offer a fare and find a driver. All data is real — GPS position,
/// OSRM road distance, Firestore fuel prices and saved places.
class RiderHomeScreen extends StatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  State<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends State<RiderHomeScreen> {
  final TextEditingController _dropController = TextEditingController();

  LatLng? _currentLatLng;
  LatLngPoint? _pickup;
  LatLngPoint? _drop;
  bool _loadingPosition = true;
  String? _positionError;

  VehicleType _vehicle = VehicleType.bike;
  bool _womenOnly = false;

  List<PlaceResult> _dropResults = [];
  bool _searchingDrop = false;
  // 'pickup' or 'drop' while the rider is choosing a point on the map.
  String? _mapPickMode;

  double? _distanceKm;
  int? _etaMinutes;
  int? _suggestedFare;
  int _offeredFare = 0;
  List<LatLng>? _routePolyline;
  bool _loadingFare = false;
  bool _fareError = false;
  int _fareSeq = 0;

  ({int petrol, int diesel})? _fuel;

  Stream<List<SavedPlace>>? _savedPlacesStream;

  @override
  void initState() {
    super.initState();
    final uid = appState.user?.uid;
    if (uid != null) {
      _savedPlacesStream = appState.firebase.savedPlacesStream(uid);
    }
    _loadPosition();
    _loadFuel();
  }

  @override
  void dispose() {
    _dropController.dispose();
    super.dispose();
  }

  Future<void> _loadPosition() async {
    try {
      final pos = await LocationService.currentPosition();
      if (!mounted) return;
      setState(() {
        _currentLatLng = LatLng(pos.latitude, pos.longitude);
        _pickup = LatLngPoint(
          lat: pos.latitude,
          lng: pos.longitude,
          address: 'My location',
        );
        _loadingPosition = false;
        _positionError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPosition = false;
        _positionError = e.toString();
      });
      showError(context, e);
    }
  }

  Future<void> _loadFuel() async {
    try {
      final fuel = await appState.firebase.fetchLatestFuelPrice();
      if (!mounted) return;
      setState(() => _fuel = fuel);
    } catch (e) {
      if (!mounted) return;
      setState(() => _fuel = null);
      showError(context, e);
    }
  }

  Future<void> _showFuelHistory() async {
    try {
      final history = await appState.firebase.fetchFuelHistory();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Fuel price history'),
          content: history.isEmpty
              ? const Text('No fuel prices recorded yet.')
              : SizedBox(
                  width: double.maxFinite,
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: history.length,
                    itemBuilder: (context, i) {
                      final row = history[i];
                      return ListTile(
                        title: Text(row['date']?.toString() ?? ''),
                        subtitle: Text(
                          'Petrol Rs ${row['petrol'] ?? '—'}/L  •  '
                          'Diesel Rs ${row['diesel'] ?? '—'}/L',
                        ),
                      );
                    },
                  ),
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _searchDrop(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _dropResults = []);
      return;
    }
    setState(() => _searchingDrop = true);
    try {
      final results = await LocationService.searchPlaces(query.trim());
      if (!mounted) return;
      setState(() {
        _dropResults = results;
        _searchingDrop = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _searchingDrop = false);
      showError(context, e);
    }
  }

  void _selectDrop(PlaceResult result) {
    setState(() {
      _drop = LatLngPoint(
        lat: result.lat,
        lng: result.lng,
        address: result.address,
      );
      _dropController.text = result.address;
      _dropResults = [];
      _suggestedFare = null;
      _distanceKm = null;
      _etaMinutes = null;
      _routePolyline = null;
    });
    _maybeAutoFare();
  }

  /// Map tap while a pick mode is active: reverse-geocode the point
  /// and use it as the pickup or drop-off, then re-run the fare.
  Future<void> _onMapTap(LatLng point) async {
    final mode = _mapPickMode;
    if (mode == null) return;
    String address;
    try {
      final result = await LocationService.reverseGeocode(point);
      address = result.address;
    } catch (_) {
      address = '${point.latitude.toStringAsFixed(5)}, '
          '${point.longitude.toStringAsFixed(5)}';
    }
    if (!mounted) return;
    setState(() {
      _mapPickMode = null;
      if (mode == 'pickup') {
        _pickup = LatLngPoint(
          lat: point.latitude,
          lng: point.longitude,
          address: address,
        );
      } else {
        _drop = LatLngPoint(
          lat: point.latitude,
          lng: point.longitude,
          address: address,
        );
        _dropController.text = address;
        _dropResults = [];
      }
      _suggestedFare = null;
      _distanceKm = null;
      _etaMinutes = null;
      _routePolyline = null;
    });
    _maybeAutoFare();
  }

  void _selectSavedPlace(SavedPlace place) {
    setState(() {
      _drop = LatLngPoint(
        lat: place.lat,
        lng: place.lng,
        address: place.address,
      );
      _dropController.text = place.address;
      _dropResults = [];
      _suggestedFare = null;
      _distanceKm = null;
      _etaMinutes = null;
      _routePolyline = null;
    });
    _maybeAutoFare();
  }

  Future<void> _getFare() async {
    final pickup = _pickup;
    final drop = _drop;
    if (pickup == null || drop == null) {
      showError(context, 'Choose a drop-off location first.');
      return;
    }
    // Sequence guard: if the vehicle or drop-off changes while a
    // route is loading, the older result is ignored.
    final seq = ++_fareSeq;
    setState(() {
      _loadingFare = true;
      _fareError = false;
    });
    try {
      final routeInfo = await LocationService.route(
        origin: LatLng(pickup.lat, pickup.lng),
        destination: LatLng(drop.lat, drop.lng),
      );
      if (!mounted || seq != _fareSeq) return;
      final suggested = FareService.suggestedFare(
        type: _vehicle,
        distanceKm: routeInfo.distanceKm,
        settings: appState.settings,
      );
      setState(() {
        _distanceKm = routeInfo.distanceKm;
        _etaMinutes = routeInfo.etaMinutes;
        _routePolyline = routeInfo.polyline;
        _suggestedFare = suggested;
        _offeredFare = suggested;
        _loadingFare = false;
      });
    } catch (e) {
      if (!mounted || seq != _fareSeq) return;
      setState(() {
        _loadingFare = false;
        _fareError = true;
      });
      showError(context, e);
    }
  }

  /// Fare is calculated automatically whenever the vehicle or the
  /// drop-off changes — the rider never taps a "Get fare" button.
  void _maybeAutoFare() {
    if (_pickup == null || _drop == null) return;
    _getFare();
  }

  int get _offerFloor {
    final suggested = _suggestedFare;
    if (suggested == null) return 0;
    return FareService.offerFloor(
      suggestedFare: suggested,
      settings: appState.settings,
    );
  }

  Future<void> _findDriver() async {
    final user = appState.user;
    final pickup = _pickup;
    final drop = _drop;
    final suggested = _suggestedFare;
    final distance = _distanceKm;
    if (user == null) {
      showError(context, 'You are not signed in.');
      return;
    }
    if (pickup == null ||
        drop == null ||
        suggested == null ||
        distance == null) {
      showError(context, 'Get the fare first, then find a driver.');
      return;
    }
    try {
      final pending = RideRequest(
        id: '',
        passengerId: user.uid,
        pickup: pickup,
        drop: drop,
        vehicleType: _vehicle,
        distanceKm: distance,
        suggestedFare: suggested,
        offeredFare: _offeredFare,
        womenOnly: _womenOnly,
        status: 'requested',
        expiresAt: DateTime.now().add(
          Duration(seconds: appState.settings.requestExpirySec),
        ),
      );
      final id = await appState.firebase.createRideRequest(pending);
      if (!mounted) return;
      final request = RideRequest(
        id: id,
        passengerId: user.uid,
        pickup: pickup,
        drop: drop,
        vehicleType: _vehicle,
        distanceKm: distance,
        suggestedFare: suggested,
        offeredFare: _offeredFare,
        womenOnly: _womenOnly,
        status: 'requested',
        expiresAt: pending.expiresAt,
      );
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OffersScreen(request: request),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  List<MapMarker> get _markers {
    final markers = <MapMarker>[];
    final pickup = _pickup;
    final drop = _drop;
    if (pickup != null) {
      markers.add(
        MapMarker(
          point: LatLng(pickup.lat, pickup.lng),
          title: 'Pickup — My location',
          color: AppColors.green,
        ),
      );
    }
    if (drop != null) {
      markers.add(
        MapMarker(
          point: LatLng(drop.lat, drop.lng),
          title: 'Drop-off — ${drop.address}',
          color: AppColors.red,
        ),
      );
    }
    return markers;
  }

  List<LatLng> get _route => _routePolyline ?? [];

  @override
  Widget build(BuildContext context) {
    final isFemale = appState.user?.gender == 'Female';
    // RealMap is only built once the live position has loaded, so
    // _currentLatLng is non-null here; there is no fallback place.
    final center = _currentLatLng!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Book a Ride'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: 'Profile & logout',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const RiderProfileScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_fuel != null)
              FuelStrip(
                petrol: _fuel!.petrol,
                diesel: _fuel!.diesel,
                onTap: _showFuelHistory,
              ),
            const SizedBox(height: 16),
            if (_loadingPosition)
              const SizedBox(height: 280, child: LoadingView())
            else if (_positionError != null)
              SizedBox(
                height: 200,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _positionError!,
                      style: AppText.subtitle,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    YellowButton(
                      label: 'Retry location',
                      onPressed: () {
                        setState(() => _loadingPosition = true);
                        _loadPosition();
                      },
                    ),
                  ],
                ),
              )
            else
              RealMap(
                center: center,
                markers: _markers,
                route: _route,
                height: 280,
                onTap: _onMapTap,
              ),
            if (!_loadingPosition && _positionError == null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: YellowButton(
                      label: 'Pickup: map se chunein',
                      outline: _mapPickMode != 'pickup',
                      onPressed: () => setState(() => _mapPickMode =
                          _mapPickMode == 'pickup' ? null : 'pickup'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: YellowButton(
                      label: 'Drop-off: map se chunein',
                      outline: _mapPickMode != 'drop',
                      onPressed: () => setState(() => _mapPickMode =
                          _mapPickMode == 'drop' ? null : 'drop'),
                    ),
                  ),
                ],
              ),
              if (_mapPickMode != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _mapPickMode == 'pickup'
                            ? 'Map par tap karein — pickup set hoga.'
                            : 'Map par tap karein — drop-off set hoga.',
                        style: AppText.subtitle,
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _mapPickMode = null),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ],
            ],
            const SectionHeader(title: 'Where to?'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.my_location, color: AppColors.yellow),
              title: const Text('Pickup', style: AppText.label),
              subtitle: Text(
                _pickup?.address ?? 'Getting your location…',
                style: AppText.subtitle,
              ),
            ),
            TextField(
              controller: _dropController,
              decoration: InputDecoration(
                labelText: 'Drop-off',
                hintText: 'Search a place in Chakwal',
                suffixIcon: _searchingDrop
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: AppColors.yellow,
                            strokeWidth: 2,
                          ),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () => _searchDrop(_dropController.text),
                      ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: _searchDrop,
            ),
            if (_dropResults.isNotEmpty)
              ..._dropResults.map(
                (result) => ListTile(
                  leading: const Icon(Icons.place, color: AppColors.yellow),
                  title: Text(result.address, style: AppText.body),
                  onTap: () => _selectDrop(result),
                ),
              ),
            if (_savedPlacesStream != null)
              StreamBuilder<List<SavedPlace>>(
                stream: _savedPlacesStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        snapshot.error.toString(),
                        style: AppText.subtitle,
                      ),
                    );
                  }
                  final places = snapshot.data ?? [];
                  if (places.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: places
                          .map(
                            (place) => ActionChip(
                              label: Text(place.label),
                              avatar: const Icon(
                                Icons.bookmark,
                                size: 18,
                                color: AppColors.yellow,
                              ),
                              onPressed: () => _selectSavedPlace(place),
                            ),
                          )
                          .toList(),
                    ),
                  );
                },
              ),
            const SectionHeader(title: 'Vehicle'),
            VehicleSelector(
              selected: _vehicle,
              onSelected: (type) {
                setState(() {
                  _vehicle = type;
                  _suggestedFare = null;
                  _distanceKm = null;
                  _etaMinutes = null;
                  _routePolyline = null;
                });
                _maybeAutoFare();
              },
            ),
            if (isFemale)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Women-only ride',
                  style: AppText.label,
                ),
                subtitle: const Text(
                  'Only female drivers will see this request.',
                  style: AppText.subtitle,
                ),
                value: _womenOnly,
                onChanged: (value) => setState(() => _womenOnly = value),
              ),
            const SizedBox(height: 16),
            if (_loadingFare)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: AppColors.yellow,
                        strokeWidth: 2,
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Calculating fare…',
                      style: AppText.subtitle,
                    ),
                  ],
                ),
              )
            else if (_fareError && _drop != null)
              YellowButton(
                label: 'Retry fare',
                onPressed: _maybeAutoFare,
                outline: true,
              ),
            if (_suggestedFare != null) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_distanceKm != null)
                        InfoRow(
                          label: 'Distance',
                          value: '${_distanceKm!.toStringAsFixed(1)} km'
                              '${_etaMinutes != null ? '  •  ~$_etaMinutes min' : ''}',
                        ),
                      InfoRow(
                        label: 'Suggested fare',
                        value: 'Rs $_suggestedFare',
                      ),
                      const SizedBox(height: 8),
                      const Text('Your offer', style: AppText.label),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            color: AppColors.yellow,
                            iconSize: 36,
                            onPressed: _offeredFare - 10 < _offerFloor
                                ? null
                                : () => setState(
                                      () => _offeredFare -= 10,
                                    ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Rs $_offeredFare',
                            style: AppText.price,
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            color: AppColors.yellow,
                            iconSize: 36,
                            onPressed: () => setState(
                              () => _offeredFare += 10,
                            ),
                          ),
                        ],
                      ),
                      Center(
                        child: Text(
                          'Lowest offer: Rs $_offerFloor',
                          style: AppText.subtitle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              YellowButton(
                label: 'Find Driver',
                onPressed: _findDriver,
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
