import '../models.dart';

/// Fare engine — the ONLY place fares and commission are computed.
/// Rules (SRS §4, §8, §12):
/// - suggested = base + perKm x distance, surge applied first if enabled,
///   then minimum fare, then rounded UP to the nearest Rs 10.
/// - offer floor = 70% of the suggested fare (settings.offerFloorPct),
///   rounded UP to the nearest Rs 10.
/// - commission = settings.commissionPct % of the agreed fare
///   (default 20%, driver keeps 80%). One setting, one formula.
class FareService {
  static int _ceilTo10(int value) => ((value + 9) ~/ 10) * 10;

  static int suggestedFare({
    required VehicleType type,
    required double distanceKm,
    required Settings settings,
  }) {
    double raw = type.baseFare + type.perKm * distanceKm;
    if (settings.surgeEnabled) raw *= settings.surgeMultiplier;
    int fare = raw.ceil();
    if (fare < settings.minFare) fare = settings.minFare;
    return _ceilTo10(fare);
  }

  static int offerFloor({
    required int suggestedFare,
    required Settings settings,
  }) {
    final floor = (suggestedFare * settings.offerFloorPct / 100).ceil();
    return _ceilTo10(floor);
  }

  static int commissionFor({
    required int fare,
    required Settings settings,
  }) =>
      (fare * settings.commissionPct / 100).round();

  static int driverKeeps({
    required int fare,
    required Settings settings,
  }) =>
      fare - commissionFor(fare: fare, settings: settings);
}
