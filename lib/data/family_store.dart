import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'family_repository.dart';
import 'location_service.dart';
import 'models.dart';

enum StoreStatus { loading, offline, noFamily, ready }

/// The app's state. Screens read from here and call its methods.
///
/// The methods a person triggers throw [FamilyException], and the screen shows
/// it. Work in the background only changes [connected].
class FamilyStore extends ChangeNotifier {
  FamilyStore({
    required this.repository,
    required this.location,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  static const historyDays = 30;
  static const _heartbeat = Duration(minutes: 3);
  static const _distance = Distance();

  final FamilyRepository repository;
  final LocationService location;
  final DateTime Function() _now;

  final _alerts = StreamController<FamilyEvent>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];
  StreamSubscription<LatLng>? _locationSubscription;
  Timer? _timer;
  bool _started = false;
  bool _disposed = false;
  Set<int>? _seenEvents;

  StoreStatus status = StoreStatus.loading;
  Family? family;
  List<Member> members = const [];
  List<Place> places = const [];

  /// Newest first.
  List<FamilyEvent> events = const [];
  LocationAccess? locationAccess;

  /// Where this phone is. Kept here while paused, and not sent.
  LatLng? myPosition;

  /// Whether the last contact with the server worked.
  bool connected = true;

  /// Other people's arrivals and departures, to show right away.
  Stream<FamilyEvent> get alerts => _alerts.stream;

  DateTime get now => _now();

  Member? get me {
    for (final m in members) {
      if (m.isMe) return m;
    }
    return null;
  }

  Place? placeOf(Member member) {
    final position = member.position;
    if (position == null) return null;
    for (final place in places) {
      final meters = _distance.as(LengthUnit.Meter, position, place.center);
      if (meters <= place.radius) return place;
    }
    return null;
  }

  // The family ----------------------------------------------------------------

  Future<void> load() async {
    status = StoreStatus.loading;
    _notify();
    try {
      _setFamily(await repository.currentFamily());
    } on FamilyException {
      status = StoreStatus.offline;
      _notify();
    }
  }

  Future<void> createFamily(String familyName, String myName) async =>
      _setFamily(await repository.createFamily(familyName, myName));

  Future<void> joinFamily(String code, String myName) async =>
      _setFamily(await repository.joinFamily(code, myName));

  Future<void> renewInvite() async =>
      _setFamily(await repository.renewInvite());

  /// Someone else may have changed the invite code.
  Future<void> refreshFamily() async =>
      _setFamily(await repository.currentFamily());

  void _setFamily(Family? next) {
    family = next;
    status = next == null ? StoreStatus.noFamily : StoreStatus.ready;
    _notify();
  }

  Future<void> leaveFamily() async {
    await repository.leaveFamily();
    _stopFollowing();
    members = const [];
    places = const [];
    events = const [];
    myPosition = null;
    _setFamily(null);
    await repository.stop();
  }

  void _stopFollowing() {
    _started = false;
    _seenEvents = null;
    _timer?.cancel();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    unawaited(_locationSubscription?.cancel());
    _locationSubscription = null;
  }

  // Following the family ------------------------------------------------------

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _subscriptions
      ..add(repository.watchMembers().listen(_onMembers))
      ..add(
        repository.watchPlaces().listen((next) {
          places = next;
          _notify();
        }),
      )
      ..add(repository.watchEvents().listen(_onEvents));
    // Shows the family that a phone lying still is still on, and catches up
    // on anything a weak connection missed.
    _timer = Timer.periodic(_heartbeat, (_) {
      unawaited(_sendLocation());
      unawaited(refresh());
    });
    await _track(repository.start);
  }

  Future<void> refresh() => _track(repository.refresh);

  Future<void> _track(Future<void> Function() run) async {
    try {
      await run();
      connected = true;
    } on FamilyException catch (e) {
      if (e.error == FamilyError.offline) connected = false;
    }
    _notify();
  }

  void _onMembers(List<Member> next) {
    final first = me == null;
    members = next;
    _notify();
    if (first && me != null) unawaited(_sendLocation());
  }

  void _onEvents(List<FamilyEvent> next) {
    final seen = _seenEvents;
    events = next;
    _seenEvents = {for (final e in next) e.id};
    _notify();
    // The first list is history, not news.
    if (seen == null) return;
    for (final event in next.reversed) {
      if (!seen.contains(event.id) && event.alert && !event.isMine) {
        _alerts.add(event);
      }
    }
  }

  // This phone's location -----------------------------------------------------

  /// Asks for the location permission, then follows this phone.
  Future<LocationAccess> shareMyLocation() async {
    final access = await location.requestAccess();
    locationAccess = access;
    _notify();
    if (access == LocationAccess.granted && _started) {
      _locationSubscription ??= location.watch().listen(
        (position) {
          myPosition = position;
          unawaited(_sendLocation());
        },
        onError: (Object _) {
          _locationSubscription = null;
          locationAccess = LocationAccess.serviceOff;
          _notify();
        },
        cancelOnError: true,
      );
    }
    return access;
  }

  /// While paused, the location doesn't leave the phone.
  Future<void> _sendLocation() async {
    final position = myPosition;
    final self = me;
    if (position == null || self == null || self.isPausedAt(_now())) return;
    final battery = await location.batteryLevel();
    await _track(() => repository.updateMyLocation(position, battery: battery));
  }

  Future<void> setPausedUntil(DateTime? until) async {
    await repository.setPausedUntil(until);
    members = [for (final m in members) m.isMe ? m.withPause(until) : m];
    _notify();
    if (until == null) unawaited(_sendLocation());
  }

  /// Works while paused too: pressing the button shares this one location.
  Future<void> sendSos() => repository.sendSos(myPosition ?? me?.position);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopFollowing();
    unawaited(_alerts.close());
    unawaited(repository.dispose());
    super.dispose();
  }
}
