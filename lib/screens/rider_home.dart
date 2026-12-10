import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/fare_service.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'driver_home.dart';
import 'driver_signup.dart';
import 'help.dart';
import 'offers.dart';
import 'profile.dart';
import 'welcome.dart';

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
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchTimer;

  LatLng? _currentLatLng;
  LatLngPoint? _pickup;
  LatLngPoint? _drop;
  bool _loadingPosition = true;
  String? _positionError;

  VehicleType _vehicle = VehicleType.bike;
  bool _womenOnly = false;

  /// What the top search bar is searching for: 'pickup' or 'drop'.
  /// Tapping a location field below switches the target.
  String _searchTarget = 'drop';
  List<PlaceResult> _searchResults = [];
  bool _searching = false;
  /// True after a search finished with no results, so the UI can
  /// say "No places found" instead of silently showing nothing.
  bool _searchDone = false;
  // 'pickup' or 'drop' while the rider is choosing a point on the map.
  String? _mapPickMode;
  // 'pickup' or 'drop' while its location dropdown is open.
  String? _locationMenu;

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
      if (appState.user?.isDriver == true) {
        // Loads the driver profile so the drawer can show the
        // "Approval Pending" badge on "Switch to Driver".
        appState.loadDriver(uid);
      }
    }
    _loadPosition();
    _loadFuel();
  }

  @override
  void dispose() {
    _dropController.dispose();
    _searchController.dispose();
    _searchTimer?.cancel();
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
      // GPS failed: the map still renders on the Chakwal fallback
      // centre and the error is shown in a banner under the map —
      // the rider can still search and pick on the map.
      if (!mounted) return;
      setState(() {
        _loadingPosition = false;
        _positionError = e.toString();
      });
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

  /// Debounced as-you-type search (600 ms) so the search bar
  /// feels alive; submitting the keyboard search runs it at once.
  void _onSearchChanged(String query) {
    _searchTimer?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _searchDone = false;
      });
      return;
    }
    _searchTimer = Timer(
      const Duration(milliseconds: 600),
      () => _searchPlaces(query),
    );
  }

  Future<void> _searchPlaces(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _searchDone = false;
      });
      return;
    }
    setState(() => _searching = true);
    try {
      final results = await LocationService.searchPlaces(query.trim());
      if (!mounted) return;
      setState(() {
        _searchResults = results;
        _searching = false;
        _searchDone = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchDone = false;
      });
      showError(context, e);
    }
  }

  /// A search result sets the pickup or the drop-off, depending on
  /// which location field the rider tapped last.
  void _selectSearchResult(PlaceResult result) {
    setState(() {
      _searchResults = [];
      _searchDone = false;
      _searchController.clear();
      if (_searchTarget == 'pickup') {
        _pickup = LatLngPoint(
          lat: result.lat,
          lng: result.lng,
          address: result.address,
        );
      } else {
        _drop = LatLngPoint(
          lat: result.lat,
          lng: result.lng,
          address: result.address,
        );
        _dropController.text = result.address;
      }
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
        _searchResults = [];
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
      _searchResults = [];
      _suggestedFare = null;
      _distanceKm = null;
      _etaMinutes = null;
      _routePolyline = null;
    });
    _maybeAutoFare();
  }

  /// "My Location" from a pickup/drop dropdown: use the live GPS
  /// position as that point, then re-run the fare.
  Future<void> _useMyLocation(String which) async {
    try {
      final pos = await LocationService.currentPosition();
      if (!mounted) return;
      final point = LatLngPoint(
        lat: pos.latitude,
        lng: pos.longitude,
        address: 'My location',
      );
      setState(() {
        _currentLatLng = LatLng(pos.latitude, pos.longitude);
        if (which == 'pickup') {
          _pickup = point;
        } else {
          _drop = point;
          _dropController.text = 'My location';
          _searchResults = [];
        }
        _suggestedFare = null;
        _distanceKm = null;
        _etaMinutes = null;
        _routePolyline = null;
        _locationMenu = null;
      });
      _maybeAutoFare();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// "Choose on Map" from a pickup/drop dropdown: the next map tap
  /// sets that point.
  void _chooseOnMap(String which) {
    setState(() {
      _mapPickMode = which;
      _locationMenu = null;
    });
  }

  /// Solid white pickup / drop-off field. Tapping it opens a
  /// dropdown with two options: My Location (GPS) and Choose on Map.
  Widget _locationField({
    required String label,
    required Color dotColor,
    required String value,
    required String which,
  }) {
    final open = _locationMenu == which;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() {
            // The top search bar now searches for this point.
            _searchTarget = which;
            _locationMenu = open ? null : which;
          }),
          borderRadius: BorderRadius.circular(11),
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: dotColor),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        value,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  open
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ),
        if (open) ...[
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.my_location,
                    color: Colors.black,
                  ),
                  title: const Text(
                    'My Location',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: const Text(
                    'GPS',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  onTap: () => _useMyLocation(which),
                ),
                const Divider(height: 1, color: Color(0xFFEEEEEE)),
                ListTile(
                  leading: const Icon(Icons.place, color: Colors.black),
                  title: const Text(
                    'Choose on Map',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: const Text(
                    'Tap map',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  onTap: () => _chooseOnMap(which),
                ),
              ],
            ),
          ),
        ],
      ],
    );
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

  /// Switches to Driver mode on an account that already holds
  /// the driver role.
  Future<void> _switchToDriver() async {
    await appState.switchRole('driver');
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DriverHomeScreen()),
      (_) => false,
    );
  }

  Future<void> _logout() async {
    try {
      await appState.firebase.signOut();
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    await appState.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  Widget _buildDrawer() {
    final user = appState.user;
    final isDriver = user?.isDriver == true;
    final driver = appState.driver;
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(
              color: AppColors.black,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.surface2,
                  child: Text(
                    (user?.name ?? '?')
                        .trim()
                        .characters
                        .firstOrNull
                        ?.toUpperCase() ??
                        '?',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.yellow,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(user?.name ?? '', style: AppText.label),
                const SizedBox(height: 2),
                Text(
                  '${user?.phone ?? ''}  •  Passenger',
                  style: AppText.subtitle,
                ),
              ],
            ),
          ),
          if (isDriver)
            ListTile(
              leading:
                  const Icon(Icons.drive_eta, color: AppColors.yellow),
              title: const Text('Switch to Driver', style: AppText.body),
              trailing: driver?.status == 'pending'
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.yellow,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Approval Pending',
                        style: TextStyle(
                          color: AppColors.black,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  : null,
              onTap: () {
                Navigator.of(context).pop();
                _switchToDriver();
              },
            )
          else
            ListTile(
              leading:
                  const Icon(Icons.drive_eta, color: AppColors.yellow),
              title: const Text('Become a Driver', style: AppText.body),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const DriverSignupScreen(),
                  ),
                );
              },
            ),
          ListTile(
            leading: const Icon(Icons.person, color: AppColors.yellow),
            title: const Text('My Account', style: AppText.body),
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const RiderProfileScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.help, color: AppColors.yellow),
            title: const Text('Help', style: AppText.body),
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const HelpScreen()),
              );
            },
          ),
          const Divider(color: AppColors.border),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.red),
            title: const Text(
              'Logout',
              style: TextStyle(color: AppColors.red, fontSize: 16),
            ),
            onTap: _logout,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFemale = appState.user?.gender == 'Female';
    // The map is ALWAYS shown. Until GPS arrives it is centred on
    // Chakwal city centre; when the position loads, RealMap moves
    // to it. A GPS failure no longer hides the map, the search bar
    // or the pickup/drop fields.
    final center = _currentLatLng ?? LocationService.chakwalCenter;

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
      drawer: _buildDrawer(),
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
            Stack(
              children: [
                RealMap(
                  center: center,
                  markers: _markers,
                  route: _route,
                  height: 300,
                  onTap: _onMapTap,
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: Colors.black),
                      decoration: InputDecoration(
                        filled: false,
                        hintText: _searchTarget == 'pickup'
                            ? 'Search pickup in Chakwal'
                            : 'Search a place in Chakwal',
                        hintStyle: const TextStyle(color: Colors.grey),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Colors.grey,
                        ),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      textInputAction: TextInputAction.search,
                      onChanged: _onSearchChanged,
                      onSubmitted: _searchPlaces,
                    ),
                  ),
                ),
                if (_searchResults.isNotEmpty || _searchDone)
                  Positioned(
                    top: 62,
                    left: 10,
                    right: 10,
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 220),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: _searchResults.isEmpty
                          ? const ListTile(
                              leading: Icon(
                                Icons.search_off,
                                color: Colors.grey,
                              ),
                              title: Text(
                                'No places found',
                                style: TextStyle(color: Colors.black),
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemCount: _searchResults.length,
                              itemBuilder: (context, i) {
                                final result = _searchResults[i];
                                return ListTile(
                                  leading: const Icon(
                                    Icons.place,
                                    color: AppColors.yellow,
                                  ),
                                  title: Text(
                                    result.address,
                                    style: const TextStyle(
                                      color: Colors.black,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () =>
                                      _selectSearchResult(result),
                                );
                              },
                            ),
                    ),
                  ),
                if (_loadingPosition &&
                    _searchResults.isEmpty &&
                    !_searchDone)
                  Positioned(
                    top: 62,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Getting your location…',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  bottom: 10,
                  right: 10,
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: IconButton(
                      icon: const Icon(
                        Icons.my_location,
                        color: Colors.black,
                      ),
                      tooltip: 'My location',
                      onPressed: () => _useMyLocation('pickup'),
                    ),
                  ),
                ),
              ],
            ),
            if (_positionError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.red.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_off,
                      color: AppColors.red,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _positionError!,
                        style: AppText.body,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _loadingPosition = true;
                          _positionError = null;
                        });
                        _loadPosition();
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            _locationField(
              label: 'Pickup',
              dotColor: AppColors.green,
              value: _pickup?.address ??
                  (_loadingPosition
                      ? 'Getting your location…'
                      : 'Choose on map or search'),
              which: 'pickup',
            ),
            const SizedBox(height: 10),
            _locationField(
              label: 'Drop-off',
              dotColor: AppColors.red,
              value: _drop?.address ?? 'Choose a drop-off',
              which: 'drop',
            ),
            if (_mapPickMode != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _mapPickMode == 'pickup'
                          ? 'Tap the map to set the pickup.'
                          : 'Tap the map to set the drop-off.',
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
                      Center(
                        child: Text(
                          'Rs $_offeredFare',
                          style: AppText.price,
                        ),
                      ),
                      const Center(
                        child: Text(
                          'Fixed fare',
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
