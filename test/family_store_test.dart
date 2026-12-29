import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/models.dart';

import 'fakes.dart';

void main() {
  const home = LatLng(24.7743, 46.6386);
  const away = LatLng(24.79, 46.66);
  var now = DateTime(2027, 1, 1, 14);

  late FakeRepository repository;
  late MemoryStorage storage;
  late FakeLocation location;
  late FamilyStore store;

  Member person(LatLng at, {bool isMe = false, DateTime? pausedUntil}) =>
      Member(
        id: isMe ? 'me' : 'sara',
        name: isMe ? 'أنا' : 'سارة',
        position: at,
        updatedAt: now,
        isMe: isMe,
        pausedUntil: pausedUntil,
      );

  setUp(() async {
    now = DateTime(2027, 1, 1, 14);
    repository = FakeRepository();
    storage = MemoryStorage();
    location = FakeLocation();
    store = FamilyStore(
      repository: repository,
      storage: storage,
      location: location,
      clock: () => now,
    );
    await store.load();
    await store.start();
    await store.addPlace('البيت', home, 150);
  });

  tearDown(() => store.dispose());

  test('an arrival is alerted, listed and saved', () async {
    final alert = store.alerts.first;
    repository.emit([person(away)]);
    repository.emit([person(home)]);
    expect((await alert).title, 'سارة: وصول إلى البيت');
    expect(store.events, hasLength(1));

    final reopened = FamilyStore(
      repository: FakeRepository(),
      storage: storage,
      location: FakeLocation(),
      clock: () => now,
    );
    await reopened.load();
    expect(reopened.events.single.placeName, 'البيت');
    expect(reopened.places.single.name, 'البيت');
    reopened.dispose();
  });

  test('a muted place is listed but not alerted', () async {
    await store.setPlaceAlerts(store.places.single, false);
    final alerts = <FamilyEvent>[];
    store.alerts.listen(alerts.add);
    repository.emit([person(away)]);
    repository.emit([person(home)]);
    await pumpEventQueue();
    expect(alerts, isEmpty);
    expect(store.events, hasLength(1));
  });

  test('history older than 30 days is dropped', () async {
    repository.emit([person(away)]);
    repository.emit([person(home)]);
    await pumpEventQueue();
    now = now.add(const Duration(days: 31));
    await store.load();
    expect(store.events, isEmpty);
  });

  test('someone who paused raises no alerts', () async {
    final until = now.add(const Duration(hours: 1));
    repository.emit([person(away)]);
    repository.emit([person(home, pausedUntil: until)]);
    await pumpEventQueue();
    expect(store.events, isEmpty);
  });

  test('my location is not sent while I am paused', () async {
    final until = now.add(const Duration(hours: 1));
    await store.shareMyLocation();
    repository.emit([person(away, isMe: true, pausedUntil: until)]);
    await pumpEventQueue();
    location.emit(home);
    await pumpEventQueue();
    expect(repository.sent, isEmpty);

    now = until.add(const Duration(minutes: 1));
    location.emit(home);
    await pumpEventQueue();
    expect(repository.sent, [home]);
  });
}
