import 'package:latlong2/latlong.dart';

/// Picks the GPS readings worth showing.
///
/// A phone lying still reports a slightly different spot each time. Passing
/// all of that on would make people drift around the map. So a reading counts
/// only when it is clearly better than the last one, or when the person has
/// moved further than the reading's own error.
class FixFilter {
  static const _distance = Distance();
  static const _minimumMove = 8.0;

  /// A reading vaguer than this is used only when there is nothing better.
  static const _vague = 60.0;
  static const _patience = Duration(minutes: 2);

  LatLng? _last;
  double _accuracy = double.infinity;
  DateTime? _at;

  /// [accuracy] is the reading's possible error in meters.
  bool accepts(LatLng position, double accuracy, DateTime at) {
    final last = _last;
    final lastAt = _at;
    if (last != null && lastAt != null) {
      final waited = at.difference(lastAt) > _patience;
      if (accuracy > _vague && accuracy > _accuracy && !waited) return false;
      final moved = _distance.as(LengthUnit.Meter, last, position);
      final better = accuracy < _accuracy * 0.7;
      final wentFurther =
          moved > _minimumMove && moved > accuracy.clamp(0, _vague);
      if (!better && !wentFurther) return false;
    }
    _last = position;
    _accuracy = accuracy;
    _at = at;
    return true;
  }
}
