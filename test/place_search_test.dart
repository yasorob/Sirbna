import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/place_search.dart';

import 'fakes.dart';

void main() {
  const near = LatLng(24.713456, 46.675789);

  test('asks with about where the map is, and only a language it knows',
      () async {
    final photon = FakePhoton();
    final search = photon.search;
    final found = await search.find('panda', near: near, english: false);
    expect(found.single.name, 'Panda');
    expect(found.single.address, 'King Fahd Road · Riyadh');
    expect(found.single.icon, 'market');
    expect(photon.asked.single.queryParameters, {
      'q': 'panda',
      'lat': '24.71',
      'lon': '46.68',
      'limit': '12',
    });
    await search.find('panda', near: near, english: true);
    expect(photon.asked.last.queryParameters['lang'], 'en');
    // The same question again is answered from what is known.
    await search.find('panda', near: near, english: true);
    expect(photon.asked, hasLength(2));
  });

  test('finds a kind of place around a point', () async {
    final photon = FakePhoton();
    final found =
        await photon.search.nearby(Nearby.pharmacy, near, english: true);
    expect(found.map((p) => p.icon).toSet(), {'pharmacy'});
    await photon.search.nearby(Nearby.food, near, english: true);
    expect(photon.asked.last.queryParametersAll['osm_tag'], [
      'amenity:restaurant',
      'amenity:fast_food',
    ]);
  });

  test('says so when the search is down', () {
    final photon = FakePhoton()..isDown = true;
    expect(
      photon.search.at(near, english: true),
      throwsA(isA<SearchFailed>()),
    );
  });

  test('reads a street without a name, and skips what it cannot place', () {
    final places = readPlaces('''{"features": [
      {"geometry": {"coordinates": [46.6, 24.7]},
       "properties": {"street": "Olaya", "housenumber": "12", "city": "Riyadh"}},
      {"geometry": null, "properties": {"name": "Nowhere"}},
      {"geometry": {"coordinates": [46.6, 24.7]},
       "properties": {"street": "Olaya", "housenumber": "12", "city": "Riyadh"}}
    ]}''');
    expect(places.single.name, 'Olaya 12');
    expect(places.single.address, 'Riyadh');
  });
}
