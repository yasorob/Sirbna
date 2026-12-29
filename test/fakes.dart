import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/local_storage.dart';
import 'package:sirbna/data/location_service.dart';
import 'package:sirbna/data/models.dart';

class FakeRepository implements FamilyRepository {
  final _members = StreamController<List<Member>>.broadcast();
  final sent = <LatLng>[];

  void emit(List<Member> members) => _members.add(members);

  @override
  bool get isDemo => false;

  @override
  Stream<List<Member>> watchMembers() => _members.stream;

  @override
  Stream<QuickReply> watchReplies() => const Stream.empty();

  @override
  Future<void> start() async {}

  @override
  Future<void> updateMyLocation(LatLng position) async => sent.add(position);

  @override
  Future<void> setPausedUntil(DateTime? until) async {}

  @override
  Future<void> askWhereEveryoneIs() async {}

  @override
  Future<void> sendSos(LatLng position) async {}

  @override
  Future<void> dispose() => _members.close();
}

class MemoryStorage implements LocalStorage {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }
}

class FakeLocation implements LocationService {
  final _positions = StreamController<LatLng>.broadcast();

  void emit(LatLng position) => _positions.add(position);

  @override
  Future<LocationAccess> requestAccess() async => LocationAccess.granted;

  @override
  Stream<LatLng> watch() => _positions.stream;
}
