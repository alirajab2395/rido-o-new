import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../services/fare_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'active_ride.dart';

/// Live driver offers for one ride request. Offers arrive from
/// Firestore; accepting one is atomic on the server side, so a
/// second passenger can never take the same driver.
class OffersScreen extends StatefulWidget {
  final RideRequest request;

  const OffersScreen({super.key, required this.request});

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  Timer? _ticker;
  Timer? _womenOnlyTimer;
  bool _fallbackDialogShown = false;
  bool _hasOffers = false;
  late int _offeredFare;
  String? _acceptingOfferId;

  Stream<List<Offer>>? _offersStream;

  @override
  void initState() {
    super.initState();
    _offeredFare = widget.request.offeredFare;
    _offersStream = appState.firebase.offersStream(widget.request.id);
    // Rebuild once a second so the per-offer countdowns tick.
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (mounted) setState(() {});
      },
    );
    if (widget.request.womenOnly) {
      _womenOnlyTimer = Timer(
        Duration(seconds: appState.settings.womenOnlyWaitSec),
        _maybeShowFallbackDialog,
      );
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _womenOnlyTimer?.cancel();
    super.dispose();
  }

  Future<void> _maybeShowFallbackDialog() async {
    if (!mounted || _hasOffers || _fallbackDialogShown) return;
    _fallbackDialogShown = true;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('No female driver nearby'),
        content: const Text(
          'No female driver is available nearby. '
          'Do you want to see male drivers?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('male'),
            child: const Text('Show male drivers'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('wait'),
            child: const Text('Keep waiting'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('cancel'),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    try {
      if (choice == 'male') {
        await appState.firebase
            .setRequestMaleFallback(widget.request.id, true);
        showMessage(context, 'Male drivers can now see your request.');
      } else if (choice == 'cancel') {
        await appState.firebase
            .updateRequestStatus(widget.request.id, 'expired');
        if (mounted) Navigator.of(context).pop();
      }
      // 'wait' just dismisses the dialog.
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  String _countdownText(Offer offer) {
    final expiresAt = offer.expiresAt;
    if (expiresAt == null) return '';
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining.isNegative) return 'Expired';
    return '${remaining.inSeconds}s left';
  }

  Future<void> _accept(Offer offer) async {
    setState(() => _acceptingOfferId = offer.id);
    try {
      final ride = await appState.firebase.acceptOffer(
        request: widget.request,
        offer: offer,
      );
      if (!mounted) return;
      if (ride == null) {
        showError(context, 'Another passenger took this driver');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ActiveRideScreen(ride: ride, isPassenger: true),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    } finally {
      if (mounted) setState(() => _acceptingOfferId = null);
    }
  }

  Future<void> _reject(Offer offer) async {
    try {
      await appState.firebase.declineOffer(widget.request.id, offer.id);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _raiseFare() async {
    final floor = FareService.offerFloor(
      suggestedFare: widget.request.suggestedFare,
      settings: appState.settings,
    );
    var newFare = _offeredFare;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Raise your offer'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    color: AppColors.yellow,
                    iconSize: 36,
                    onPressed: newFare - 10 < floor
                        ? null
                        : () => setDialogState(() => newFare -= 10),
                  ),
                  const SizedBox(width: 8),
                  Text('Rs $newFare', style: AppText.price),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    color: AppColors.yellow,
                    iconSize: 36,
                    onPressed: () =>
                        setDialogState(() => newFare += 10),
                  ),
                ],
              ),
              Text('Lowest offer: Rs $floor', style: AppText.subtitle),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Update offer'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await appState.firebase.updateOfferedFare(widget.request.id, newFare);
      if (!mounted) return;
      setState(() => _offeredFare = newFare);
      showMessage(context, 'Your offer is now Rs $newFare.');
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return Scaffold(
      appBar: AppBar(title: const Text('Driver offers')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${request.pickup.address}  →  ${request.drop.address}',
                      style: AppText.body,
                    ),
                    const SizedBox(height: 8),
                    InfoRow(
                      label: 'Vehicle',
                      value: request.vehicleType.label,
                    ),
                    InfoRow(
                      label: 'Distance',
                      value: '${request.distanceKm.toStringAsFixed(1)} km',
                    ),
                    InfoRow(
                      label: 'Your offer',
                      value: 'Rs $_offeredFare',
                    ),
                    if (request.womenOnly)
                      const InfoRow(
                        label: 'Women-only',
                        value: 'Yes',
                      ),
                    const SizedBox(height: 8),
                    YellowButton(
                      label: 'Raise Fare',
                      onPressed: _raiseFare,
                      outline: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Offer>>(
              stream: _offersStream,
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
                final offers = snapshot.data ?? [];
                final hasOffers = offers.isNotEmpty;
                if (hasOffers != _hasOffers) {
                  // Update after this frame so we do not call
                  // setState during build.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _hasOffers = hasOffers);
                  });
                }
                if (offers.isEmpty) {
                  return const EmptyState(
                    message:
                        'Waiting for drivers…\nOffers will appear here as drivers respond.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: offers.length,
                  itemBuilder: (context, i) {
                    final offer = offers[i];
                    final countdown = _countdownText(offer);
                    final accepting = _acceptingOfferId == offer.id;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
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
                                    offer.driverName,
                                    style: AppText.label,
                                  ),
                                ),
                                StarsDisplay(rating: offer.driverRating),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${offer.driverRides} rides  •  '
                              '${offer.vehicleLabel}  •  ${offer.plate}',
                              style: AppText.subtitle,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'ETA ${offer.etaMinutes} min'
                              '${countdown.isNotEmpty ? '  •  $countdown' : ''}',
                              style: AppText.subtitle,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Rs ${offer.fare}',
                              style: AppText.price,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: YellowButton(
                                    label: accepting
                                        ? 'Accepting…'
                                        : 'Accept',
                                    onPressed: accepting
                                        ? null
                                        : () => _accept(offer),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: YellowButton(
                                    label: 'Reject',
                                    onPressed: () => _reject(offer),
                                    outline: true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
