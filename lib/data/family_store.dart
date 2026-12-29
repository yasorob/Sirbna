import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'demo_family_repository.dart';
import 'family_repository.dart';
import 'local_storage.dart';
import 'location_service.dart';
import 'models.dart';
import 'place_watcher.dart';

/// The app's state. Screens read from here and call its methods.
class FamilyStore extends ChangeNotifier {
  FamilyStore({
    required this.repository,
    required this.storage,
    required this.location,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  static const historyDays = 30;
  static const _familyKey = 'family_name';
  static const _placesKey = 'places';
  static const _eventsKey = 'events';

  final FamilyRepository repository;
  final LocalStorage storage;
  final LocationService location;
  final DateTime Function() _now;

  final _watcher = PlaceWatcher();
  final _alerts = StreamController<FamilyEvent>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];
  StreamSubscription<LatLng>? _locationSubscription;
  bool _started = false;

  String? familyName;
  List<Member> members = const [];
  List<Place> places = const [];

  /// Newest first.
  List<FamilyEvent> events = const [];
  LocationAccess? locationAccess;

  /// Arrivals and departures that should show a message right away.
  Stream<FamilyEvent> get alerts => _alerts.stream;

  DateTime get now => _now();

  Member? get me {
    for (final m in members) {
      if (m.isMe) return m;
    }
    return null;
  }

  Place? placeOf(Member member) => _watcher.placeOf(member.id, places);

  Future<void> load() async {
    familyName = await storage.read(_familyKey);
    places = _decode(await storage.read(_placesKey), Place.fromJson);
    events = _recent(
      _decode(await storage.read(_eventsKey), FamilyEvent.fromJson),
    );
    notifyListeners();
  }

  Future<void> createFamily(String name) async {
    familyName = name;
    if (places.isEmpty && repository.isDemo) {
      places = const [
        Place(id: 'home', name: 'البيت', center: DemoFamilyRepository.home),
        Place(
          id: 'school',
          name: 'المدرسة',
          center: DemoFamilyRepository.school,
        ),
      ];
      await _savePlaces();
    }
    await storage.write(_familyKey, name);
    notifyListeners();
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _subscriptions.add(repository.watchMembers().listen(_onMembers));
    await repository.start();
  }

  /// Asks for the location permission, then follows this phone.
  Future<LocationAccess> shareMyLocation() async {
    final access = await location.requestAccess();
    locationAccess = access;
    notifyListeners();
    if (access == LocationAccess.granted) {
      _locationSubscription ??= location.watch().listen(
        (position) {
          // While paused, the location doesn't leave the phone.
          if (me?.isPausedAt(_now()) ?? false) return;
          unawaited(repository.updateMyLocation(position));
        },
        onError: (Object _) {
          _locationSubscription = null;
          locationAccess = LocationAccess.serviceOff;
          notifyListeners();
        },
        cancelOnError: true,
      );
    }
    return access;
  }

  void _onMembers(List<Member> next) {
    members = next;
    var changed = false;
    for (final member in next) {
      if (member.isPausedAt(_now())) {
        _watcher.forget(member.id);
        continue;
      }
      for (final change in _watcher.update(
        member.id,
        member.position,
        places,
      )) {
        final event = FamilyEvent(
          memberName: member.name,
          placeName: change.place.name,
          type: change.type,
          at: _now(),
        );
        events = _recent([event, ...events]);
        changed = true;
        if (change.place.alerts) _alerts.add(event);
      }
    }
    if (changed) {
      unawaited(
        storage.write(
          _eventsKey,
          jsonEncode([for (final e in events) e.toJson()]),
        ),
      );
    }
    notifyListeners();
  }

  List<FamilyEvent> _recent(List<FamilyEvent> all) {
    final oldest = _now().subtract(const Duration(days: historyDays));
    return [
      for (final e in all)
        if (e.at.isAfter(oldest)) e,
    ];
  }

  Future<void> addPlace(String name, LatLng center, double radius) async {
    places = [
      ...places,
      Place(
        id: _now().microsecondsSinceEpoch.toString(),
        name: name,
        center: center,
        radius: radius,
      ),
    ];
    // Records who is already there, so adding a place raises no alert.
    for (final m in members) {
      if (!m.isPausedAt(_now())) _watcher.update(m.id, m.position, places);
    }
    notifyListeners();
    await _savePlaces();
  }

  Future<void> setPlaceAlerts(Place place, bool on) async {
    places = [
      for (final p in places) p.id == place.id ? p.copyWith(alerts: on) : p,
    ];
    notifyListeners();
    await _savePlaces();
  }

  Future<void> removePlace(Place place) async {
    places = [
      for (final p in places)
        if (p.id != place.id) p,
    ];
    notifyListeners();
    await _savePlaces();
  }

  Future<void> clearHistory() async {
    events = const [];
    notifyListeners();
    await storage.write(_eventsKey, null);
  }

  Future<void> _savePlaces() => storage.write(
        _placesKey,
        jsonEncode([for (final p in places) p.toJson()]),
      );

  static List<T> _decode<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null) return [];
    return [
      for (final item in jsonDecode(raw) as List<dynamic>)
        fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    unawaited(_locationSubscription?.cancel());
    unawaited(_alerts.close());
    unawaited(repository.dispose());
    super.dispose();
  }
}
