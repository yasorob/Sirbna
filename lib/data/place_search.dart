import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Something on the map that isn't the family's: a shop, a street, a point.
@immutable
class FoundPlace {
  const FoundPlace({
    required this.name,
    required this.position,
    this.address = '',
    this.icon = 'pin',
  });

  /// Empty when the map has no name for it.
  final String name;
  final String address;
  final LatLng position;

  /// One of placeIcons, in brand/looks.dart.
  final String icon;
}

/// Kinds of places to look for around a point.
enum Nearby {
  food('food', ['amenity:restaurant', 'amenity:fast_food']),
  coffee('coffee', ['amenity:cafe']),
  pharmacy('pharmacy', ['amenity:pharmacy']),
  hospital('hospital', ['amenity:hospital', 'amenity:clinic'], 15),
  fuel('fuel', ['amenity:fuel'], 10),
  market('market', ['shop:supermarket', 'shop:convenience']),
  mosque('mosque', ['amenity:place_of_worship']),
  mall('shop', ['shop:mall'], 20),
  park('park', ['leisure:park'], 10),
  bank('bank', ['amenity:bank', 'amenity:atm']);

  const Nearby(this.icon, this.tags, [this.kilometers = 5]);

  final String icon;

  /// OpenStreetMap's names for them.
  final List<String> tags;
  final int kilometers;
}

class SearchFailed implements Exception {
  const SearchFailed();
}

/// Looks things up on the map.
///
/// It asks Photon, a free search over OpenStreetMap that needs no key and
/// allows searching while typing. It gets the words that were typed and about
/// where the map is, never who asks or who is in the family. Heavy use is
/// slowed down there, so answers are kept and typing is given time.
class PlaceSearch {
  PlaceSearch({http.Client? client}) : _client = client ?? http.Client();

  /// Replaced in tests, which have no network.
  static PlaceSearch shared = PlaceSearch();

  static const _host = 'photon.komoot.io';
  static const _kept = 60;

  final http.Client _client;
  final _answers = <String, List<FoundPlace>>{};

  Future<List<FoundPlace>> find(
    String text, {
    required LatLng near,
    required bool english,
  }) =>
      _ask('/api', english, {
        'q': text.trim(),
        // About a kilometer is enough to put what is close first.
        'lat': near.latitude.toStringAsFixed(2),
        'lon': near.longitude.toStringAsFixed(2),
        'limit': '12',
      });

  Future<List<FoundPlace>> nearby(
    Nearby kind,
    LatLng at, {
    required bool english,
  }) =>
      _ask('/reverse', english, {
        'lat': at.latitude.toStringAsFixed(3),
        'lon': at.longitude.toStringAsFixed(3),
        'radius': '${kind.kilometers}',
        'limit': '30',
        'osm_tag': kind.tags,
      });

  /// What is at a point, or null where the map knows nothing.
  Future<FoundPlace?> at(LatLng point, {required bool english}) async {
    final found = await _ask('/reverse', english, {
      'lat': point.latitude.toStringAsFixed(5),
      'lon': point.longitude.toStringAsFixed(5),
      'limit': '1',
    });
    return found.firstOrNull;
  }

  Future<List<FoundPlace>> _ask(
    String path,
    bool english,
    Map<String, Object> values,
  ) async {
    // Photon refuses a language it doesn't have, and Arabic is one. Without
    // one it answers with the names used on the spot.
    final uri = Uri.https(_host, path, {
      ...values,
      if (english) 'lang': 'en',
    });
    final known = _answers['$uri'];
    if (known != null) return known;
    try {
      final answer = await _client.get(
        uri,
        headers: kIsWeb
            ? null
            : const {'User-Agent': 'Sirbna (github.com/yasorob/Sirbna)'},
      ).timeout(const Duration(seconds: 10));
      if (answer.statusCode != 200) throw const SearchFailed();
      final places = readPlaces(utf8.decode(answer.bodyBytes));
      if (_answers.length >= _kept) _answers.remove(_answers.keys.first);
      return _answers['$uri'] = places;
    } on SearchFailed {
      rethrow;
    } on Object catch (e) {
      debugPrint('Search failed: $e');
      throw const SearchFailed();
    }
  }
}

@visibleForTesting
List<FoundPlace> readPlaces(String json) {
  final features = (jsonDecode(json) as Map<String, dynamic>)['features'];
  final seen = <String>{};
  final places = <FoundPlace>[];
  for (final feature in features as List? ?? const []) {
    final values = (feature as Map)['properties'] as Map? ?? const {};
    final point = (feature['geometry'] as Map?)?['coordinates'];
    if (point is! List || point.length < 2) continue;
    String read(String key) => '${values[key] ?? ''}'.trim();
    final street = [read('street'), read('housenumber')]
        .where((part) => part.isNotEmpty)
        .join(' ');
    final named = read('name');
    final name = named.isNotEmpty ? named : street;
    final address = {
      street,
      read('district'),
      read('city'),
      if (read('city').isEmpty) read('state'),
    }.where((part) => part.isNotEmpty && part != name).join(' · ');
    // The same shop is often on the map as a point and as a building.
    if (!seen.add('$name|$address')) continue;
    places.add(
      FoundPlace(
        name: name,
        address: address,
        position: LatLng(
          (point[1] as num).toDouble(),
          (point[0] as num).toDouble(),
        ),
        icon: _iconFor(read('osm_key'), read('osm_value')),
      ),
    );
  }
  return places;
}

String _iconFor(String key, String value) {
  for (final kind in Nearby.values) {
    if (kind.tags.contains('$key:$value')) return kind.icon;
  }
  return switch ((key, value)) {
    (_, 'chemist') => 'pharmacy',
    (_, 'doctors' || 'dentist') => 'hospital',
    (_, 'school' || 'university' || 'college' || 'kindergarten') => 'school',
    (_, 'parking') => 'parking',
    (_, 'fitness_centre') => 'gym',
    (_, 'stadium' || 'sports_centre' || 'pitch') => 'club',
    (_, 'beach') => 'beach',
    ('aeroway', _) => 'airport',
    ('office', _) => 'work',
    ('shop', _) => 'shop',
    ('leisure', _) => 'park',
    _ => 'pin',
  };
}
