import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/fix_filter.dart';

void main() {
  const start = LatLng(24.7743, 46.6386);
  final noon = DateTime(2027, 1, 1, 12);

  LatLng north(double meters) =>
      LatLng(start.latitude + meters / 111195, start.longitude);

  test('a phone lying still does not drift around the map', () {
    final filter = FixFilter();
    expect(filter.accepts(start, 12, noon), isTrue);
    expect(filter.accepts(north(6), 12, noon), isFalse);
    expect(filter.accepts(north(-9), 14, noon), isFalse);
  });

  test('a better reading replaces a rough first one', () {
    final filter = FixFilter();
    expect(filter.accepts(north(30), 80, noon), isTrue);
    expect(filter.accepts(start, 9, noon), isTrue);
  });

  test('walking is followed', () {
    final filter = FixFilter()..accepts(start, 8, noon);
    expect(filter.accepts(north(15), 8, noon), isTrue);
    expect(filter.accepts(north(30), 8, noon), isTrue);
  });

  test('a vague reading waits for a good one, but not forever', () {
    final filter = FixFilter()..accepts(start, 10, noon);
    final soon = noon.add(const Duration(seconds: 20));
    final later = noon.add(const Duration(minutes: 3));
    expect(filter.accepts(north(400), 150, soon), isFalse);
    expect(filter.accepts(north(400), 150, later), isTrue);
  });
}
