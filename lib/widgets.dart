import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'models.dart';
import 'theme.dart';

/// Shared widgets. Every screen uses these — no screen invents
/// its own buttons, cards or map.

/// The Rido-O logo, presented professionally on the first
/// interfaces (Splash and Welcome): responsive width (never
/// wider than the screen allows, never stretched), original
/// aspect ratio, high-quality scaling, centred with clear space
/// around it. The logo artwork itself is unchanged — the
/// tagline stays inside the image and is not repeated as text.
/// Its black background matches the app background exactly, so
/// no box edge is visible.
class BrandLogo extends StatelessWidget {
  /// Largest width the logo may take on wide screens.
  final double maxWidth;

  const BrandLogo({super.key, this.maxWidth = 320});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available =
            constraints.maxWidth.isFinite ? constraints.maxWidth : maxWidth;
        // Keep clear space on both sides on narrow phones.
        final width = available * 0.92 < maxWidth ? available * 0.92 : maxWidth;
        return Center(
          child: Semantics(
            label: 'Rido-O — Chakwal ki apni ride',
            image: true,
            child: Image.asset(
              'assets/logo.png',
              width: width,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
              errorBuilder: (context, error, stackTrace) =>
                  const Text('Rido-O', style: AppText.price),
            ),
          ),
        );
      },
    );
  }
}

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

/// A pin on the map: a point, a tap-to-see title and a pin colour.
class MapMarker {
  final LatLng point;
  final String title;
  final Color color;

  const MapMarker({
    required this.point,
    required this.title,
    this.color = AppColors.red,
  });
}

/// Real OpenStreetMap. Free — no API key, no billing, no card.
/// OSM tiles with the required © OpenStreetMap attribution.
///
/// Behaviour (10 Dec 2026, map fix): the map follows the [center]
/// when it changes (e.g. GPS arrives after the map first rendered
/// on the Chakwal fallback centre) and fits the camera to the route
/// whenever a new route appears, so the whole route is visible.
/// User panning/zooming is never overridden except by those two
/// events.
class RealMap extends StatefulWidget {
  final LatLng center;
  final List<MapMarker> markers;
  final List<LatLng> route;
  final double height;

  /// Called with the tapped point when the user picks a location
  /// from the map (e.g. rider pickup / drop-off). Null = read-only.
  final void Function(LatLng point)? onTap;

  const RealMap({
    super.key,
    required this.center,
    this.markers = const [],
    this.route = const [],
    this.height = 320,
    this.onTap,
  });

  @override
  State<RealMap> createState() => _RealMapState();
}

class _RealMapState extends State<RealMap> {
  final MapController _controller = MapController();

  /// Key of the route the camera was last fitted to, so the fit
  /// only happens once per new route and never fights panning.
  String _fittedRouteKey = '';

  String _routeKey(List<LatLng> route) {
    if (route.isEmpty) return '';
    final first = route.first;
    final last = route.last;
    return '${route.length}:'
        '${first.latitude.toStringAsFixed(5)},'
        '${first.longitude.toStringAsFixed(5)}-'
        '${last.latitude.toStringAsFixed(5)},'
        '${last.longitude.toStringAsFixed(5)}';
  }

  @override
  void didUpdateWidget(RealMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.center != oldWidget.center) {
      _controller.move(widget.center, _controller.camera.zoom);
    }
    final key = _routeKey(widget.route);
    if (key.isNotEmpty && key != _fittedRouteKey) {
      _fittedRouteKey = key;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.fitCamera(
          CameraFit.coordinates(
            coordinates: widget.route,
            padding: const EdgeInsets.all(48),
            maxZoom: 15,
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: widget.center,
            initialZoom: 14,
            onTap: widget.onTap == null
                ? null
                : (_, point) => widget.onTap!(point),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.ridoo.app',
            ),
            if (widget.route.isNotEmpty)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: widget.route,
                    color: AppColors.yellow,
                    strokeWidth: 4,
                  ),
                ],
              ),
            MarkerLayer(
              markers: widget.markers
                  .map(
                    (m) => Marker(
                      point: m.point,
                      width: 40,
                      height: 40,
                      child: Tooltip(
                        message: m.title,
                        child: Icon(
                          Icons.location_on,
                          color: m.color,
                          size: 40,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const RichAttributionWidget(
              attributions: [
                TextSourceAttribution('© OpenStreetMap contributors'),
              ],
            ),
          ],
        ),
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
