import 'package:latlong2/latlong.dart';

import 'models.dart';

class PlaceChange {
  const PlaceChange(this.place, this.type);

  final Place place;
  final EventType type;
}

/// Works out when someone arrives at or leaves a saved place.
///
/// GPS drifts by some meters even when a phone lies still. So a person counts
/// as having left only once they are [exitMargin] past the edge. Without that,
/// someone at the edge would trigger alert after alert.
class PlaceWatcher {
  PlaceWatcher({this.exitMargin = 60});

  final double exitMargin;
  static const _distance = Distance();

  /// For each person, the places seen so far and whether they are inside.
  final Map<String, Map<String, bool>> _inside = {};

  List<PlaceChange> update(
    String memberId,
    LatLng position,
    List<Place> places,
  ) {
    final seen = _inside.putIfAbsent(memberId, () => {});
    seen.removeWhere((id, _) => !places.any((p) => p.id == id));

    final changes = <PlaceChange>[];
    for (final place in places) {
      final meters = _distance.as(LengthUnit.Meter, position, place.center);
      final was = seen[place.id];
      final limit =
          (was ?? false) ? place.radius + exitMargin : place.radius;
      final now = meters <= limit;
      seen[place.id] = now;
      // The first reading only records where the person is.
      if (was != null && was != now) {
        changes.add(
          PlaceChange(place, now ? EventType.arrived : EventType.left),
        );
      }
    }
    return changes;
  }

  /// Forgets a person, so that their next reading raises no alert.
  void forget(String memberId) => _inside.remove(memberId);

  /// The place this person is in, if any.
  Place? placeOf(String memberId, List<Place> places) {
    final seen = _inside[memberId];
    if (seen == null) return null;
    for (final place in places) {
      if (seen[place.id] ?? false) return place;
    }
    return null;
  }
}
