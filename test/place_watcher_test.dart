import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/data/place_watcher.dart';

void main() {
  const center = LatLng(24.7743, 46.6386);
  const home = Place(id: 'home', name: 'البيت', center: center);

  /// A point this many meters north of home.
  LatLng north(double meters) =>
      LatLng(center.latitude + meters / 111320, center.longitude);

  test('the first reading raises no alert', () {
    final watcher = PlaceWatcher();
    expect(watcher.update('sara', center, [home]), isEmpty);
    expect(watcher.placeOf('sara', [home])?.id, 'home');
  });

  test('reports arriving once', () {
    final watcher = PlaceWatcher()..update('sara', north(900), [home]);
    final changes = watcher.update('sara', north(20), [home]);
    expect(changes.single.type, EventType.arrived);
    expect(watcher.update('sara', north(10), [home]), isEmpty);
  });

  test('GPS drift at the edge does not count as leaving', () {
    final watcher = PlaceWatcher()..update('sara', center, [home]);
    expect(watcher.update('sara', north(170), [home]), isEmpty);
    expect(watcher.update('sara', north(140), [home]), isEmpty);
    expect(
      watcher.update('sara', north(400), [home]).single.type,
      EventType.left,
    );
  });

  test('people are tracked separately', () {
    final watcher = PlaceWatcher()
      ..update('sara', north(900), [home])
      ..update('dad', center, [home]);
    expect(watcher.update('dad', center, [home]), isEmpty);
    expect(watcher.update('sara', center, [home]), hasLength(1));
  });
}
