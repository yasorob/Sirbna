import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/models.dart';

import 'fakes.dart';

void main() {
  const home = LatLng(24.7743, 46.6386);
  const away = LatLng(24.79, 46.66);
  var now = DateTime(2027, 1, 1, 14);

  late FakeRepository repository;
  late FakeLocation location;
  late FamilyStore store;

  Member me({LatLng? at, DateTime? pausedUntil}) => Member(
        id: 'me',
        name: 'نورة',
        position: at,
        updatedAt: at == null ? null : now,
        isMe: true,
        pausedUntil: pausedUntil,
      );

  FamilyEvent event(int id, {bool isMine = false, bool alert = true}) =>
      FamilyEvent(
        id: id,
        memberName: 'سارة',
        placeName: 'البيت',
        type: EventType.arrived,
        at: now,
        isMine: isMine,
        alert: alert,
      );

  setUp(() async {
    now = DateTime(2027, 1, 1, 14);
    repository = FakeRepository();
    location = FakeLocation();
    store = FamilyStore(
      repository: repository,
      location: location,
      clock: () => now,
    );
    await store.createFamily('عيلتنا', 'نورة');
    await store.start();
    await store.shareMyLocation();
  });

  tearDown(() => store.dispose());

  test('opens to the family, to the welcome, or says it is offline', () async {
    await store.load();
    expect(store.status, StoreStatus.ready);
    repository.error = FamilyError.offline;
    await store.load();
    expect(store.status, StoreStatus.offline);
    repository
      ..error = null
      ..family = null;
    await store.load();
    expect(store.status, StoreStatus.noFamily);
  });

  test('only new arrivals of other people are alerted', () async {
    final alerts = <int>[];
    store.alerts.listen((e) => alerts.add(e.id));
    repository.events.add([event(1)]);
    await pumpEventQueue();
    expect(alerts, isEmpty);
    repository.events.add([
      event(4),
      event(3, alert: false),
      event(2, isMine: true),
      event(1),
    ]);
    await pumpEventQueue();
    expect(alerts, [4]);
    expect(store.events, hasLength(4));
  });

  test('knows which place someone is in', () async {
    repository.places.add([
      const Place(id: 'h', name: 'البيت', center: home),
    ]);
    await pumpEventQueue();
    expect(store.placeOf(me(at: home))?.name, 'البيت');
    expect(store.placeOf(me(at: away)), isNull);
    expect(store.placeOf(me()), isNull);
  });

  test('a location found before the family loads is sent after', () async {
    location.emit(home);
    await pumpEventQueue();
    expect(repository.sent, isEmpty);
    repository.members.add([me()]);
    await pumpEventQueue();
    expect(repository.sent, [home]);
  });

  test('my location is not sent while I am paused', () async {
    repository.members.add([me()]);
    await pumpEventQueue();
    await store.setPausedUntil(now.add(const Duration(hours: 1)));
    location.emit(home);
    await pumpEventQueue();
    expect(repository.sent, isEmpty);
    expect(store.me?.position, isNull);

    await store.setPausedUntil(null);
    await pumpEventQueue();
    expect(repository.sent, [home]);
  });

  test('a call for help works while paused, and says when it fails', () async {
    repository.members.add([me()]);
    location.emit(away);
    await pumpEventQueue();
    await store.setPausedUntil(now.add(const Duration(hours: 1)));
    await store.sendSos();
    expect(repository.sos, [away]);
    repository.error = FamilyError.offline;
    expect(store.sendSos(), throwsA(isA<FamilyException>()));
  });

  test('losing the connection shows, and clears when it returns', () async {
    repository.error = FamilyError.offline;
    await store.refresh();
    expect(store.connected, isFalse);
    repository.error = null;
    await store.refresh();
    expect(store.connected, isTrue);
  });

  test('leaving the family clears this phone', () async {
    repository.members.add([me(at: home)]);
    location.emit(home);
    await pumpEventQueue();
    await store.leaveFamily();
    expect(store.status, StoreStatus.noFamily);
    expect(store.members, isEmpty);
    expect(store.myPosition, isNull);
    repository.sent.clear();
    location.emit(away);
    await pumpEventQueue();
    expect(repository.sent, isEmpty);
  });
}
