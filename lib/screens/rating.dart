import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Rate a completed ride. The fare summary is shown first so the
/// rider can see what the driver keeps before rating.
class RatingScreen extends StatefulWidget {
  final Ride ride;
  final bool isPassenger;

  const RatingScreen({
    super.key,
    required this.ride,
    required this.isPassenger,
  });

  @override
  State<RatingScreen> createState() => _RatingScreenState();
}

class _RatingScreenState extends State<RatingScreen> {
  final TextEditingController _commentController = TextEditingController();
  int _stars = 0;
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_stars == 0) {
      showError(context, 'Please select a star rating.');
      return;
    }
    setState(() => _submitting = true);
    try {
      await appState.firebase.rateRide(
        rideId: widget.ride.id,
        byPassenger: widget.isPassenger,
        stars: _stars,
        comment: _commentController.text.trim().isEmpty
            ? null
            : _commentController.text.trim(),
      );
      if (!mounted) return;
      showMessage(context, 'Thanks for rating.');
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    return Scaffold(
      appBar: AppBar(title: const Text('Rate your ride')),
      body: SingleChildScrollView(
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
                    Text(ride.driverName, style: AppText.title),
                    const SizedBox(height: 4),
                    Text(
                      '${ride.vehicleLabel}  •  ${ride.plate}',
                      style: AppText.subtitle,
                    ),
                    const SizedBox(height: 12),
                    InfoRow(
                      label: 'Agreed fare',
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
                  ],
                ),
              ),
            ),
            const SectionHeader(
              title: 'How was the ride?',
              subtitle: 'Tap a star to rate.',
            ),
            StarsInput(onChanged: (stars) => setState(() => _stars = stars)),
            const SizedBox(height: 16),
            TextField(
              controller: _commentController,
              decoration: const InputDecoration(
                labelText: 'Comment (optional)',
                hintText: 'Anything to add?',
              ),
              maxLines: 3,
            ),
            if (widget.isPassenger) ...[
              const SizedBox(height: 16),
              const Text(
                'Payment is cash to the driver.',
                style: AppText.subtitle,
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            YellowButton(
              label: _submitting ? 'Submitting…' : 'Submit rating',
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
