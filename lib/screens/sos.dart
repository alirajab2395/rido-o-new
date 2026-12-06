import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Emergency screen. Calls the real emergency numbers, and shares
/// the rider's live GPS location with their own emergency contact
/// over WhatsApp. The location is never claimed to be shared with
/// the authorities — only with the emergency contact.
class SosScreen extends StatelessWidget {
  final Ride? ride;

  const SosScreen({super.key, this.ride});

  String get _emergencyPhone =>
      appState.user?.emergencyContactPhone.trim() ?? '';

  String get _emergencyName =>
      appState.user?.emergencyContactName.trim() ?? '';

  Future<void> _call(BuildContext context, String number) async {
    try {
      final ok = await launchUrl(Uri.parse('tel:$number'));
      if (!ok && context.mounted) {
        showError(context, 'Could not open the phone app.');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _shareLiveLocation(BuildContext context) async {
    final phone = _emergencyPhone;
    if (phone.isEmpty) {
      showError(
        context,
        'Add an emergency contact in your profile first.',
      );
      return;
    }
    try {
      final pos = await LocationService.currentPosition();
      final user = appState.user;
      if (user == null) {
        showError(context, 'You are not signed in.');
        return;
      }
      await appState.firebase.createSosEvent(
        rideId: ride?.id,
        userId: user.uid,
        lat: pos.latitude,
        lng: pos.longitude,
      );
      final mapsLink =
          'https://maps.google.com/?q=${pos.latitude},${pos.longitude}';
      final text = 'SOS — I need help. My live location: $mapsLink'
          '${ride != null ? '\nRide: ${ride!.id} (${ride!.driverName}, ${ride!.vehicleLabel} ${ride!.plate})' : ''}';
      final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
      final ok = await launchUrl(
        Uri.parse(
          'https://wa.me/$digits?text=${Uri.encodeComponent(text)}',
        ),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) {
        showError(context, 'Could not open WhatsApp.');
        return;
      }
      if (context.mounted) {
        showMessage(context, 'Live location shared with $phone.');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Widget _bigButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String? subtitle,
    required VoidCallback? onPressed,
    Color? color,
  }) {
    return SizedBox(
      height: 72,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 28),
        label: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 18)),
            if (subtitle != null)
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                ),
              ),
          ],
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color ?? AppColors.yellow,
          foregroundColor: AppColors.black,
          alignment: Alignment.centerLeft,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasEmergencyContact = _emergencyPhone.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('SOS — Emergency')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your live location will be shared with your emergency contact.',
              style: AppText.subtitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            _bigButton(
              context: context,
              icon: Icons.local_police,
              label: 'Call Police 15',
              subtitle: null,
              color: AppColors.red,
              onPressed: () => _call(context, '15'),
            ),
            const SizedBox(height: 12),
            _bigButton(
              context: context,
              icon: Icons.medical_services,
              label: 'Call Ambulance 1122',
              subtitle: null,
              onPressed: () => _call(context, '1122'),
            ),
            const SizedBox(height: 12),
            _bigButton(
              context: context,
              icon: Icons.contact_phone,
              label: 'Call Emergency Contact',
              subtitle: hasEmergencyContact
                  ? (_emergencyName.isNotEmpty
                      ? '$_emergencyName — $_emergencyPhone'
                      : _emergencyPhone)
                  : 'No emergency contact set — add one in your profile',
              onPressed: hasEmergencyContact
                  ? () => _call(context, _emergencyPhone)
                  : null,
            ),
            const SizedBox(height: 12),
            _bigButton(
              context: context,
              icon: Icons.share_location,
              label: 'Share Live Location',
              subtitle: hasEmergencyContact
                  ? 'WhatsApp to $_emergencyPhone'
                  : 'No emergency contact set — add one in your profile',
              onPressed: hasEmergencyContact
                  ? () => _shareLiveLocation(context)
                  : null,
            ),
            const SizedBox(height: 24),
            if (ride != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InfoRow(label: 'Ride', value: ride!.id),
                      InfoRow(label: 'Driver', value: ride!.driverName),
                      InfoRow(
                        label: 'Vehicle',
                        value: '${ride!.vehicleLabel} (${ride!.plate})',
                      ),
                      InfoRow(
                        label: 'Fare',
                        value: 'Rs ${ride!.agreedFare}',
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
