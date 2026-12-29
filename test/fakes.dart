import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/location_service.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/data/seen_alerts.dart';

class FakeRepository implements FamilyRepository {
  final members = StreamController<List<Member>>.broadcast();
  final places = StreamController<List<Place>>.broadcast();
  final events = StreamController<List<FamilyEvent>>.broadcast();
  final messages = StreamController<FamilyMessage>.broadcast();
  final calls = StreamController<List<FamilyMessage>>.broadcast();

  final sent = <LatLng>[];
  final sos = <LatLng?>[];
  final replies = <String>[];
  Family? family;

  /// When set, every call to the server fails this way.
  FamilyError? error;

  void _check() {
    final error = this.error;
    if (error != null) throw FamilyException(error);
  }

  Family _enter(String name) {
    _check();
    return family = Family(
      id: 'f',
      name: name,
      inviteCode: 'AB12CD34EF',
      inviteExpiresAt: DateTime.now().add(const Duration(days: 7)),
    );
  }

  @override
  Future<Family?> currentFamily() async {
    _check();
    return family;
  }

  @override
  Future<Family> createFamily(String familyName, String myName) async =>
      _enter(familyName);

  @override
  Future<Family> joinFamily(String code, String myName) async =>
      _enter('عيلة');

  @override
  Future<Family> renewInvite() async => _enter(family!.name);

  @override
  Future<void> leaveFamily() async {
    _check();
    family = null;
  }

  @override
  Stream<List<Member>> watchMembers() => members.stream;

  @override
  Stream<List<Place>> watchPlaces() => places.stream;

  @override
  Stream<List<FamilyEvent>> watchEvents() => events.stream;

  @override
  Stream<FamilyMessage> watchMessages() => messages.stream;

  @override
  Stream<List<FamilyMessage>> watchSos() => calls.stream;

  @override
  Future<void> start() async => _check();

  @override
  Future<void> refresh() async => _check();

  @override
  Future<void> stop() async {}

  @override
  Future<void> updateMyLocation(LatLng position, {int? battery}) async {
    _check();
    sent.add(position);
  }

  @override
  Future<void> setPausedUntil(DateTime? until) async => _check();

  @override
  Future<void> askWhereEveryoneIs() async => _check();

  @override
  Future<void> sendReply(String text) async {
    _check();
    replies.add(text);
  }

  @override
  Future<void> sendSos(LatLng? position) async {
    _check();
    sos.add(position);
  }

  @override
  Future<void> cancelSos() async => _check();

  @override
  Future<void> addPlace(String name, LatLng center, double radius) async =>
      _check();

  @override
  Future<void> setPlaceAlerts(String placeId, bool on) async => _check();

  @override
  Future<void> removePlace(String placeId) async => _check();

  @override
  Future<void> dispose() async {}
}

class MemorySeenAlerts implements SeenAlerts {
  Set<int> ids = {};

  @override
  Future<Set<int>> load() async => ids;

  @override
  Future<void> save(Set<int> ids) async => this.ids = ids;
}

class FakeLocation implements LocationService {
  final _positions = StreamController<LatLng>.broadcast();

  void emit(LatLng position) => _positions.add(position);

  @override
  Future<LocationAccess> requestAccess() async => LocationAccess.granted;

  @override
  Stream<LatLng> watch() => _positions.stream;

  @override
  Future<int?> batteryLevel() async => 80;
}
