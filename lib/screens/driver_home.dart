import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'deposit.dart';
import 'driver_radar.dart';
import 'driver_register.dart';
import 'earnings.dart';
import 'help.dart';
import 'history.dart';
import 'passenger_register.dart';
import 'profile.dart';
import 'rider_home.dart';
import 'wallet.dart';
import 'welcome.dart';

/// Driver home: online gate, online toggle with live location
/// sharing, today's earnings, nearby requests preview, and
/// navigation to radar, wallet, earnings and logout.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  bool _loading = true;
  bool _canGoOnline = false;
  String? _gateReason;
  bool _lowBalance = false;
  bool _isOnline = false;
  DateTime? _onlineSince;
  int _todayEarnings = 0;
  int _todayRides = 0;
  List<({RideRequest request, double distanceKm})> _preview = [];
  LatLng? _driverLatLng;
  StreamSubscription? _locationSub;
  bool _locationErrorShown = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _locationSub?.cancel();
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
    final uid = appState.user?.uid;
    if (uid == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      await appState.loadDriver(uid);
      final driver = appState.driver;
      _isOnline = driver?.isOnline ?? false;

      // Derive the gate reason so the driver sees *why* they
      // cannot go online; driverCanGoOnline itself returns bool only.
      String? reason;
      var lowBalance = false;
      var balance = 0;
      try {
        balance = await appState.firebase.walletBalance(uid);
      } catch (e) {
        if (mounted) showError(context, e);
      }
      if (driver == null) {
        reason = 'No driver profile found. Please complete registration.';
      } else if (driver.status == 'pending') {
        reason = 'Your application is pending admin approval.';
      } else if (driver.status == 'rejected') {
        final r = driver.rejectReason;
        reason = (r != null && r.isNotEmpty)
            ? 'Your application was rejected: $r'
            : 'Your application was rejected.';
      } else if (driver.status == 'suspended') {
        reason = 'Your account is suspended. Contact support.';
      } else if (balance <
          appState.settings.minBalanceFor(driver.vehicleType)) {
        final min = appState.settings.minBalanceFor(driver.vehicleType);
        reason =
            'Wallet below minimum balance for ${driver.vehicleType.label} (Rs $min).';
        lowBalance = true;
      }
      var canGoOnline = reason == null;
      if (canGoOnline) {
        try {
          canGoOnline = await appState.driverCanGoOnline(uid);
        } catch (e) {
          if (mounted) showError(context, e);
          canGoOnline = false;
        }
        if (!canGoOnline) {
          reason =
              'Complete your current ride first, then go online.';
        }
      }

      // Today's earnings: completed rides created today.
      var todayEarnings = 0;
      var todayRides = 0;
      try {
        final rides = await appState.firebase
            .ridesForUser(uid: uid, asDriver: true)
            .first;
        final now = DateTime.now();
        for (final ride in rides) {
          final created = ride.createdAt;
          if (ride.state == 'completed' &&
              created != null &&
              created.year == now.year &&
              created.month == now.month &&
              created.day == now.day) {
            todayEarnings += ride.driverKeeps;
            todayRides++;
          }
        }
      } catch (e) {
        if (mounted) showError(context, e);
      }

      // Nearby requests preview.
      final preview = <({RideRequest request, double distanceKm})>[];
      LatLng? driverLatLng;
      if (driver != null) {
        try {
          final loc = await _driverLocation();
          if (loc != null) {
            driverLatLng = LatLng(loc.$1, loc.$2);
            final requests = await appState.firebase.fetchOpenRequests();
            for (final request in requests) {
              if (!_visibleToDriver(request, driver)) continue;
              final distance = haversineKm(
                loc.$1,
                loc.$2,
                request.pickup.lat,
                request.pickup.lng,
              );
              if (distance <= appState.settings.radarRadiusKm) {
                preview.add((request: request, distanceKm: distance));
              }
            }
            preview.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
          }
        } catch (e) {
          if (mounted) showError(context, e);
        }
      }

      if (mounted) {
        setState(() {
          _canGoOnline = canGoOnline;
          _gateReason = reason;
          _lowBalance = lowBalance;
          _todayEarnings = todayEarnings;
          _todayRides = todayRides;
          _preview = preview;
          _driverLatLng = driverLatLng;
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

  Future<void> _setOnline(bool online) async {
    final uid = appState.user?.uid;
    if (uid == null) return;
    try {
      if (online) {
        await appState.firebase.setDriverOnline(uid, true);
        _onlineSince = DateTime.now();
        _locationErrorShown = false;
        _locationSub = LocationService.positionStream().listen(
          (pos) async {
            try {
              await appState.firebase.updateDriverLocation(
                uid: uid,
                lat: pos.latitude,
                lng: pos.longitude,
              );
            } catch (e) {
              if (mounted && !_locationErrorShown) {
                _locationErrorShown = true;
                showError(context, e);
              }
            }
          },
          onError: (Object e) {
            if (mounted && !_locationErrorShown) {
              _locationErrorShown = true;
              showError(context, e);
            }
          },
        );
      } else {
        await _locationSub?.cancel();
        _locationSub = null;
        await appState.firebase.setDriverOnline(uid, false);
        _onlineSince = null;
      }
      if (mounted) setState(() => _isOnline = online);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _switchToPassenger() async {
    // Go offline first so no live location keeps streaming.
    try {
      await _locationSub?.cancel();
      _locationSub = null;
      if (appState.user != null && _isOnline) {
        await appState.firebase.setDriverOnline(appState.user!.uid, false);
      }
    } catch (_) {
      // Best effort: the mode switch happens regardless.
    }
    await appState.switchRole('rider');
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const RiderHomeScreen()),
      (_) => false,
    );
  }

  Future<void> _logout() async {
    try {
      await _locationSub?.cancel();
      _locationSub = null;
      if (appState.user != null && _isOnline) {
        try {
          await appState.firebase.setDriverOnline(appState.user!.uid, false);
        } catch (_) {
          // Best effort: session is cleared below regardless.
        }
      }
      await appState.firebase.signOut();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    await appState.clearSession();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (_) => false,
      );
    }
  }

  String _onlineSinceText() {
    final since = _onlineSince;
    if (since == null) return '';
    final h = since.hour.toString().padLeft(2, '0');
    final m = since.minute.toString().padLeft(2, '0');
    // Honest label: this is the time since this toggle in this session.
    return 'Online since $h:$m (this session)';
  }

  /// Map markers: the driver (yellow), plus every nearby request's
  /// pickup (green) and drop-off (red).
  List<MapMarker> get _mapMarkers {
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
    for (final item in _preview) {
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Driver')),
        body: const LoadingView(),
      );
    }
    final driver = appState.driver;
    final isPending = driver?.status == 'pending';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Driver'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _loading = true);
              _load();
            },
          ),
        ],
      ),
      drawer: Drawer(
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
                      (appState.user?.name ?? '?')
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
                  Text(
                    appState.user?.name ?? '',
                    style: AppText.label,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${appState.user?.phone ?? ''}  •  Driver',
                    style: AppText.subtitle,
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.person, color: AppColors.yellow),
              title: const Text('My Account', style: AppText.body),
              trailing: isPending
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
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RiderProfileScreen(),
                  ),
                );
              },
            ),
            if (appState.user?.isRider == true)
              ListTile(
                leading:
                    const Icon(Icons.directions_car, color: AppColors.yellow),
                title: const Text('Switch to Passenger', style: AppText.body),
                onTap: () {
                  Navigator.of(context).pop();
                  _switchToPassenger();
                },
              )
            else
              ListTile(
                leading:
                    const Icon(Icons.person_add, color: AppColors.yellow),
                title: const Text('Become a Passenger', style: AppText.body),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PassengerRegisterScreen(),
                    ),
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.wallet, color: AppColors.yellow),
              title: const Text('Wallet', style: AppText.body),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WalletScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.history, color: AppColors.yellow),
              title: const Text('My Rides', style: AppText.body),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RideHistoryScreen(),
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
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Hello, ${appState.user?.name ?? ''}',
              style: AppText.title,
            ),
            if (driver != null) ...[
              const SizedBox(height: 4),
              Text(
                '${driver.vehicleType.label} • ${driver.make} ${driver.model} • ${driver.plate}',
                style: AppText.subtitle,
              ),
              const SizedBox(height: 4),
              StarsDisplay(rating: driver.rating),
            ],
            const SizedBox(height: 16),
            if (!_canGoOnline) _buildGateCard(),
            if (_canGoOnline) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Go Online', style: AppText.label),
                      Switch(
                        value: _isOnline,
                        onChanged: _setOnline,
                      ),
                    ],
                  ),
                ),
              ),
              if (_isOnline && _onlineSince != null) ...[
                const SizedBox(height: 8),
                Text(_onlineSinceText(), style: AppText.subtitle),
              ],
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Today's Earnings", style: AppText.label),
                      const SizedBox(height: 8),
                      Text('Rs $_todayEarnings', style: AppText.price),
                      const SizedBox(height: 4),
                      Text(
                        '$_todayRides completed ride(s) today',
                        style: AppText.subtitle,
                      ),
                    ],
                  ),
                ),
              ),
              const SectionHeader(title: 'Live Map'),
              RealMap(
                center: _driverLatLng ?? LocationService.chakwalCenter,
                markers: _mapMarkers,
                height: 220,
              ),
              if (_driverLatLng == null) ...[
                const SizedBox(height: 8),
                const Text(
                  'Your location is unavailable — showing Chakwal. '
                  'Turn on GPS to see your position.',
                  style: AppText.subtitle,
                ),
              ],
              const SectionHeader(title: 'Nearby Requests'),
              if (_preview.isEmpty)
                const EmptyState(
                  message: 'No ride requests near you right now.',
                )
              else
                ..._preview.map(
                  (item) => Card(
                    child: ListTile(
                      title: Text(
                        item.request.pickup.address,
                        style: AppText.label,
                      ),
                      subtitle: Text(
                        '${item.distanceKm.toStringAsFixed(1)} km away',
                        style: AppText.subtitle,
                      ),
                      trailing: Text(
                        'Rs ${item.request.offeredFare}',
                        style: AppText.body.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.yellow,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const DriverRadarScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 20),
            YellowButton(
              label: 'Ride Requests',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const DriverRadarScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: 'Wallet',
              outline: true,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WalletScreen()),
                );
              },
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: 'Earnings',
              outline: true,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EarningsScreen()),
                );
              },
            ),
            const SizedBox(height: 12),
            YellowButton(label: 'Logout', outline: true, onPressed: _logout),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildGateCard() {
    final driver = appState.driver;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('You cannot go online yet', style: AppText.label),
            const SizedBox(height: 8),
            Text(_gateReason ?? 'You cannot go online right now.',
                style: AppText.body),
            const SizedBox(height: 16),
            if (_lowBalance)
              YellowButton(
                label: 'Deposit to Wallet',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const DepositScreen(),
                    ),
                  );
                },
              ),
            if (driver == null)
              YellowButton(
                label: 'Complete Registration',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const DriverRegisterScreen(),
                    ),
                  );
                },
              ),
            if (driver?.status == 'rejected')
              YellowButton(
                label: 'Register Again',
                outline: true,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const DriverRegisterScreen(),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
