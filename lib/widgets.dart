import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'models.dart';
import 'services/location_service.dart';
import 'theme.dart';

/// Shared widgets. Every screen uses these — no screen invents
/// its own buttons, cards or map.

class YellowButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outline;

  const YellowButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.outline = false,
  });

  @override
  Widget build(BuildContext context) {
    if (outline) {
      return OutlinedButton(onPressed: onPressed, child: Text(label));
    }
    return ElevatedButton(onPressed: onPressed, child: Text(label));
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const SectionHeader({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.title.copyWith(fontSize: 20)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: AppText.subtitle),
          ],
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppText.subtitle),
          Flexible(
            child: Text(
              value,
              style: AppText.body.copyWith(
                fontWeight: FontWeight.bold,
                color: valueColor ?? AppColors.text,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String message;

  const EmptyState({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          message,
          style: AppText.subtitle,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.yellow),
    );
  }
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(error.toString()),
      backgroundColor: AppColors.red,
    ),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

/// Star rating input (1–5) used on both rating screens.
class StarsInput extends StatefulWidget {
  final ValueChanged<int> onChanged;

  const StarsInput({super.key, required this.onChanged});

  @override
  State<StarsInput> createState() => _StarsInputState();
}

class _StarsInputState extends State<StarsInput> {
  int _stars = 0;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (i) {
        final filled = i < _stars;
        return IconButton(
          iconSize: 44,
          onPressed: () {
            setState(() => _stars = i + 1);
            widget.onChanged(_stars);
          },
          icon: Icon(
            filled ? Icons.star : Icons.star_border,
            color: AppColors.yellow,
          ),
        );
      }),
    );
  }
}

/// Read-only star display.
class StarsDisplay extends StatelessWidget {
  final double rating;

  const StarsDisplay({super.key, required this.rating});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star, size: 18, color: AppColors.yellow),
        const SizedBox(width: 4),
        Text(
          rating.toStringAsFixed(1),
          style: AppText.body.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

/// Real Google Map. If the Maps key is missing the widget shows an
/// honest "Maps key needed" state — never a fake drawn map.
class RealMap extends StatelessWidget {
  final LatLng center;
  final Set<Marker> markers;
  final Set<Polyline> polylines;
  final double height;

  const RealMap({
    super.key,
    required this.center,
    this.markers = const {},
    this.polylines = const {},
    this.height = 320,
  });

  @override
  Widget build(BuildContext context) {
    if (!LocationService.mapsKeyConfigured) {
      return Container(
        height: height,
        color: AppColors.surface,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: const Text(
          'Google Maps key needed.\n'
          'Add the key in AndroidManifest.xml and build with '
          '--dart-define=GOOGLE_MAPS_API_KEY=<key> to enable the live map.',
          style: AppText.subtitle,
          textAlign: TextAlign.center,
        ),
      );
    }
    return SizedBox(
      height: height,
      child: GoogleMap(
        initialCameraPosition: CameraPosition(target: center, zoom: 14),
        markers: markers,
        polylines: polylines,
        myLocationEnabled: true,
        myLocationButtonEnabled: true,
        zoomControlsEnabled: false,
      ),
    );
  }
}

/// Fuel price strip (SRS §4): petrol/diesel from Firestore
/// fuelPrices, typed in manually by admin. Tapping opens history.
class FuelStrip extends StatelessWidget {
  final int petrol;
  final int diesel;
  final VoidCallback onTap;

  const FuelStrip({
    super.key,
    required this.petrol,
    required this.diesel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Petrol Rs $petrol/L', style: AppText.label),
            Text('Diesel Rs $diesel/L', style: AppText.label),
            const Icon(Icons.history, color: AppColors.yellow),
          ],
        ),
      ),
    );
  }
}

/// Vehicle selector used on the rider home screen.
/// Shows all 5 types with their fares from [VehicleTypeData].
class VehicleSelector extends StatelessWidget {
  final VehicleType selected;
  final ValueChanged<VehicleType> onSelected;

  const VehicleSelector({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: VehicleType.values.map((type) {
        final isSelected = type == selected;
        return ChoiceChip(
          label: Text(
            '${type.label}\nRs ${type.baseFare} + ${type.perKm}/km',
            textAlign: TextAlign.center,
          ),
          selected: isSelected,
          onSelected: (_) => onSelected(type),
          selectedColor: AppColors.yellow,
          labelStyle: TextStyle(
            color: isSelected ? AppColors.black : AppColors.text,
            fontWeight: FontWeight.bold,
          ),
          backgroundColor: AppColors.surface,
        );
      }).toList(),
    );
  }
}
