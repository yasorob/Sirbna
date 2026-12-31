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
  late MemorySeenAlerts seen;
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
        memberId: 'sara',
        memberName: 'سارة',
        placeName: 'البيت',
        type: EventType.arrived,
        at: now,
        isMine: isMine,
        alert: alert,
      );

  FamilyMessage message(
    int id,
    MessageKind kind, {
    bool isMine = false,
    String? text,
  }) =>
      FamilyMessage(
        id: id,
        kind: kind,
        memberId: isMine ? 'me' : 'sara',
        memberName: 'سارة',
        at: now,
        isMine: isMine,
        text: text,
      );

  setUp(() async {
    now = DateTime(2027, 1, 1, 14);
    repository = FakeRepository();
    location = FakeLocation();
    seen = MemorySeenAlerts();
    store = FamilyStore(
      repository: repository,
      location: location,
      seenAlerts: seen,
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
    await expectLater(store.sendSos(), throwsA(isA<FamilyException>()));
  });

  test('a closed call for help stays closed after a restart', () async {
    final call = message(7, MessageKind.sos);
    repository.sosCalls.add([call]);
    await pumpEventQueue();
    expect(store.pendingSos, [call]);
    await store.dismissSos(7);
    expect(store.pendingSos, isEmpty);

    final reopened = FamilyStore(
      repository: repository,
      location: FakeLocation(),
      seenAlerts: seen,
      clock: () => now,
    );
    await reopened.start();
    repository.sosCalls.add([call]);
    await pumpEventQueue();
    expect(reopened.activeSos, [call]);
    expect(reopened.pendingSos, isEmpty);
    reopened.dispose();
  });

  test('a call for help ends when its sender cancels it', () async {
    repository.sosCalls.add([message(8, MessageKind.sos)]);
    await pumpEventQueue();
    repository.sosCalls.add([]);
    await pumpEventQueue();
    expect(store.pendingSos, isEmpty);

    repository.sosCalls.add([message(9, MessageKind.sos, isMine: true)]);
    await pumpEventQueue();
    expect(store.mySos, isNotNull);
    expect(store.pendingSos, isEmpty);
    await store.cancelSos();
    expect(store.mySos, isNull);
  });

  test('replies are kept until the next question', () async {
    repository.chat.add([]);
    await pumpEventQueue();
    await store.ask();
    repository.chat.add([message(1, MessageKind.reply, text: '#home')]);
    await pumpEventQueue();
    const sara = Member(id: 'sara', name: 'سارة');
    expect(store.recentReplyOf(sara), '#home');
    now = now.add(const Duration(minutes: 30));
    expect(store.recentReplyOf(sara), isNull);
    await store.ask();
    expect(store.replies, isEmpty);
  });

  test('only new chat lines of other people are news', () async {
    final news = <int>[];
    store.incoming.listen((m) => news.add(m.id));
    repository.chat.add([message(1, MessageKind.text, text: 'قديمة')]);
    await pumpEventQueue();
    expect(news, isEmpty);
    repository.chat.add([
      message(3, MessageKind.text, text: 'مني', isMine: true),
      message(2, MessageKind.text, text: 'جديدة'),
      message(1, MessageKind.text, text: 'قديمة'),
    ]);
    await pumpEventQueue();
    expect(news, [2]);
  });

  test('unread messages count until the chat is opened', () async {
    repository.members.add([me()]);
    repository.chat.add([
      message(4, MessageKind.system, text: 'joined'),
      message(3, MessageKind.text, text: 'مني', isMine: true),
      message(2, MessageKind.text, text: 'ثانية'),
      message(1, MessageKind.text, text: 'أولى'),
    ]);
    await pumpEventQueue();
    expect(store.unread, 2);
    store.chatOpen = true;
    await pumpEventQueue();
    expect(store.unread, 0);
    expect(repository.read, [4]);
  });

  test('a message that fails is kept, and can be sent again', () async {
    repository.error = FamilyError.offline;
    await store.sendMessage('السلام عليكم');
    expect(store.outgoing.single.failed, isTrue);
    repository.error = null;
    await store.resend(store.outgoing.single);
    expect(store.outgoing, isEmpty);
    expect(repository.written, ['السلام عليكم']);
  });

  test('coming back on another phone signs this one out', () async {
    repository.members.add([me(at: home)]);
    await pumpEventQueue();
    repository.family = null;
    repository.members.add([]);
    await pumpEventQueue();
    expect(store.status, StoreStatus.noFamily);
    expect(store.wasRemoved, isTrue);
    await store.rejoinFamily('1234');
    expect(store.status, StoreStatus.ready);
    expect(store.wasRemoved, isFalse);
  });

  test('leaving on purpose is not reported as being removed', () async {
    repository.members.add([me(at: home)]);
    await pumpEventQueue();
    final leaving = store.leaveFamily();
    repository.members.add([]);
    await leaving;
    await pumpEventQueue();
    expect(store.wasRemoved, isFalse);
  });

  test('a call for help survives a short loss of connection', () async {
    repository.error = FamilyError.offline;
    final sending = store.sendSos();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    repository.error = null;
    await sending;
    expect(repository.sos, hasLength(1));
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

  test('behind another app it sends where I am, and reads nothing', () async {
    repository.members.add([me(at: home)]);
    await pumpEventQueue();
    store.inFront = false;
    expect(repository.isAwake, isFalse);
    store.inFront = true;
    expect(repository.isAwake, isTrue);
  });

  test('a speed goes along once', () async {
    repository.members.add([me(at: home)]);
    await pumpEventQueue();
    location
      ..speed = 88
      ..emit(away);
    await pumpEventQueue();
    expect(repository.speeds.last, 88);
    location.emit(home);
    await pumpEventQueue();
    expect(repository.speeds.last, isNull);
  });

  test('a photo that did not go out can be sent again', () async {
    repository.error = FamilyError.offline;
    await store.sendMedia(MediaKind.photo, drawnPhoto());
    expect(store.outgoing.single.failed, isTrue);
    repository.error = null;
    await store.resend(store.outgoing.single);
    expect(store.outgoing, isEmpty);
    expect(repository.mediaSent.single.$1, MediaKind.photo);
  });

  test('a private message is news, and unread until its chat is open', () async {
    const sara = Member(id: 'sara', name: 'سارة');
    FamilyMessage direct(int id, {bool isSeen = false}) => FamilyMessage(
          id: id,
          kind: MessageKind.text,
          memberId: 'sara',
          memberName: '',
          at: now,
          text: 'سر',
          withId: 'sara',
          isSeen: isSeen,
        );
    final news = <String>[];
    store.incoming.listen((m) => news.add(store.authorOf(m)));
    repository.members.add([me(), sara]);
    repository.direct.add([direct(1, isSeen: true)]);
    repository.direct.add([direct(2), direct(1, isSeen: true)]);
    await pumpEventQueue();
    expect(news, ['سارة']);
    expect((store.unread, store.unreadFrom('sara'), store.allUnread), (0, 1, 1));
    store.chatOpen = true;
    await pumpEventQueue();
    expect(repository.directRead, isEmpty);
    store.chatWith = 'sara';
    await pumpEventQueue();
    expect(repository.directRead, [('sara', 2)]);
    expect(store.allUnread, 0);
    // She leaves while her chat is open.
    repository.members.add([me()]);
    await pumpEventQueue();
    expect(store.chatWith, isNull);
  });
}
