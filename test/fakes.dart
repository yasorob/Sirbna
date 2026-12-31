import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/alert_player.dart';
import 'package:sirbna/data/background_watch.dart';
import 'package:sirbna/data/alert_sounds.dart';
import 'package:sirbna/data/call_engine.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/location_service.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/data/place_search.dart';
import 'package:sirbna/data/plans.dart';
import 'package:sirbna/data/seen_alerts.dart';
import 'package:sirbna/data/voice.dart';

class FakeRepository implements FamilyRepository {
  final members = StreamController<List<Member>>.broadcast();
  final places = StreamController<List<Place>>.broadcast();
  final events = StreamController<List<FamilyEvent>>.broadcast();
  final chat = StreamController<List<FamilyMessage>>.broadcast();
  final direct = StreamController<List<FamilyMessage>>.broadcast();
  final directRead = <(String, int)>[];

  /// Who each message was for. Null for the family.
  final sentTo = <String?>[];
  final reactions = StreamController<List<Reaction>>.broadcast();
  final sosCalls = StreamController<List<FamilyMessage>>.broadcast();
  final calls = StreamController<List<CallInfo>>.broadcast();
  final familyChanges = StreamController<void>.broadcast();

  final plans = StreamController<Plans>.broadcast();
  final trips = <(String, LatLng, double)>[];
  final meetups = <(String, LatLng, DateTime?)>[];
  final coming = <bool>[];
  final checks = <ArrivalCheck>[];
  final routeSharing = <bool>[];
  final mediaSent = <(MediaKind, int, int?)>[];
  final kept = <int, Uint8List>{};
  int? speedLimit;
  DayRoute route = DayRoute(const []);
  bool isAwake = true;
  int refreshes = 0;
  final speeds = <int?>[];

  final sent = <LatLng>[];
  final sos = <LatLng?>[];
  final replies = <String>[];
  final written = <String>[];
  final read = <int>[];
  final reacted = <(int, String?)>[];
  final saved = <Place>[];
  final ended = <String>[];
  final answers = <String>[];
  String? rejoinedWith;
  ({String name, int? color, String? avatar, String? phone})? profile;
  final photos = <Uint8List?>[];
  final admins = <(String, bool)>[];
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
      _enter('عائلة');

  @override
  Future<Family> rejoinFamily(String code) async {
    _check();
    rejoinedWith = code;
    return _enter('عائلة');
  }

  @override
  Future<Family> renewInvite() async => _enter(family!.name);

  @override
  Future<void> renameFamily(String name) async => _enter(name);

  @override
  Future<String?> leaveFamily({bool keep = false}) async {
    _check();
    family = null;
    return keep ? 'AAAABBBBCCCCDDDD' : null;
  }

  @override
  Future<void> removeMember(String memberId) async => _check();

  @override
  Future<void> setRole(String memberId, Role role) async {
    _check();
    roles.add((memberId, role));
  }

  final roles = <(String, Role)>[];
  final rights = <(String, Set<Right>?)>[];

  @override
  Future<void> setRights(String memberId, Set<Right>? next) async {
    _check();
    rights.add((memberId, next));
  }

  @override
  Future<void> setAdmin(String memberId, bool isAdmin) async {
    _check();
    admins.add((memberId, isAdmin));
  }

  @override
  Future<void> setPhoto(Uint8List? jpeg) async {
    _check();
    photos.add(jpeg);
  }

  @override
  Future<void> updateProfile({
    required String name,
    required int? color,
    required String? avatar,
    required String? phone,
  }) async {
    _check();
    profile = (name: name, color: color, avatar: avatar, phone: phone);
  }

  @override
  Future<String> myReturnCode() async {
    _check();
    return '1234ABCD5678EF90';
  }

  @override
  Future<String> newReturnCode() async {
    _check();
    return '9999888877776666';
  }

  @override
  Future<String> makeReturnCode(String memberId) async {
    _check();
    return 'FFFF000011112222';
  }

  @override
  Stream<List<Member>> watchMembers() => members.stream;

  @override
  Stream<List<Place>> watchPlaces() => places.stream;

  @override
  Stream<List<FamilyEvent>> watchEvents() => events.stream;

  @override
  Stream<List<FamilyMessage>> watchChat() => chat.stream;

  @override
  Stream<List<FamilyMessage>> watchDirect() => direct.stream;

  @override
  Stream<List<Reaction>> watchReactions() => reactions.stream;

  @override
  Stream<List<FamilyMessage>> watchSos() => sosCalls.stream;

  @override
  Stream<List<CallInfo>> watchCalls() => calls.stream;

  @override
  Stream<void> watchFamily() => familyChanges.stream;

  @override
  Future<void> start() async => _check();

  @override
  Future<void> refresh() async {
    refreshes++;
    _check();
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> updateMyLocation(
    LatLng position, {
    int? battery,
    int? speed,
  }) async {
    _check();
    speeds.add(speed);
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
  Future<int> sendMessage(
    String text, {
    int? replyTo,
    LatLng? position,
    String? toId,
  }) async {
    _check();
    sentTo.add(toId);
    written.add(text);
    return 1000 + written.length;
  }

  @override
  Future<void> deleteMessage(int id) async => _check();

  @override
  Future<int> sendMedia(
    MediaKind kind,
    Uint8List bytes, {
    int? seconds,
    int? replyTo,
    String? toId,
  }) async {
    _check();
    sentTo.add(toId);
    mediaSent.add((kind, bytes.length, seconds));
    return 2000 + mediaSent.length;
  }

  @override
  Future<Uint8List?> media(int messageId) async {
    _check();
    return kept[messageId];
  }

  @override
  Stream<Plans> watchPlans() => plans.stream;

  @override
  Future<void> startTrip(String name, LatLng to, {double radius = 120}) async {
    _check();
    trips.add((name, to, radius));
  }

  @override
  Future<void> stopTrip() async => _check();

  @override
  Future<void> setMeetup(String name, LatLng position, DateTime? at) async {
    _check();
    meetups.add((name, position, at));
  }

  @override
  Future<void> answerMeetup(bool coming) async {
    _check();
    this.coming.add(coming);
  }

  @override
  Future<void> endMeetup() async => _check();

  @override
  Future<void> saveCheck(ArrivalCheck check) async {
    _check();
    checks.add(check);
  }

  @override
  Future<void> deleteCheck(String id) async => _check();

  @override
  Future<void> setRouteSharing(bool on) async {
    _check();
    routeSharing.add(on);
  }

  @override
  Future<DayRoute> routeOf(String memberId, DateTime from, DateTime to) async {
    _check();
    return route;
  }

  @override
  Future<void> setSpeedLimit(int? limit) async {
    _check();
    speedLimit = limit;
  }

  @override
  set awake(bool awake) => isAwake = awake;

  @override
  Future<void> react(int messageId, String? emoji) async {
    _check();
    reacted.add((messageId, emoji));
  }

  @override
  Future<void> markRead(int upTo) async {
    _check();
    read.add(upTo);
  }

  @override
  Future<void> markDirectRead(String otherId, int upTo) async {
    _check();
    directRead.add((otherId, upTo));
  }

  @override
  Future<void> loadOlderDirect() async => _check();

  @override
  Future<void> loadOlderMessages() async => _check();

  @override
  Future<void> sendSos(LatLng? position) async {
    _check();
    sos.add(position);
  }

  @override
  Future<void> cancelSos() async => _check();

  @override
  Future<void> savePlace(Place place) async {
    _check();
    saved.add(place);
  }

  @override
  Future<void> removePlace(String placeId) async => _check();

  @override
  Future<String> startCall(String memberId, String offer) async {
    _check();
    return 'call';
  }

  @override
  Future<void> answerCall(String callId, String answer) async {
    _check();
    answers.add(answer);
  }

  @override
  Future<void> endCall(String callId) async => ended.add(callId);

  @override
  Future<DeviceKey> registerDevice() async => (topic: 't', key: 'k');

  @override
  Future<String?> pushKey() async => null;

  @override
  Future<void> savePush({
    required String endpoint,
    required String p256dh,
    required String auth,
    required bool english,
    required bool places,
    required bool chat,
  }) async =>
      _check();

  @override
  Future<List<Map<String, dynamic>>> iceServers() async => const [];

  @override
  Future<void> dispose() async {}
}

class FakeEngine implements CallEngine {
  final _states = StreamController<EngineState>.broadcast();
  String? answer;
  bool disposed = false;
  bool noMicrophone = false;

  void emit(EngineState state) => _states.add(state);

  @override
  Stream<EngineState> get states => _states.stream;

  @override
  Future<String> createOffer(List<Map<String, dynamic>> servers) async {
    if (noMicrophone) throw const NoMicrophone();
    return 'offer';
  }

  @override
  Future<String> acceptOffer(
    String offer,
    List<Map<String, dynamic>> servers,
  ) async =>
      'answer to $offer';

  @override
  Future<void> setAnswer(String answer) async => this.answer = answer;

  @override
  void setMuted(bool muted) {}

  @override
  Future<void> setSpeaker(bool on) async {}

  @override
  Future<void> dispose() async => disposed = true;
}

class FakeAlerts extends AlertPlayer {
  final shown = <(AlertKind, String, String)>[];
  bool ringing = false;

  @override
  Future<void> start() async {}

  @override
  Future<void> show(AlertKind kind, String title, String body) async =>
      shown.add((kind, title, body));

  @override
  Future<void> clear(AlertKind kind) async {}

  @override
  Future<void> ring() async => ringing = true;

  @override
  Future<void> stopRinging() async => ringing = false;

  final previews = <(SoundKind, String)>[];

  @override
  Future<void> preview(SoundKind kind, String choice) async =>
      previews.add((kind, choice));
}

class FakeWatch extends BackgroundWatch {
  Set<WatchNeed> needs = {...WatchNeed.values};
  bool running = false;

  @override
  bool get isSupported => true;

  @override
  bool get isRunning => running;

  @override
  Set<WatchNeed> get missing => needs;

  @override
  Future<void> start(Future<DeviceKey> Function() register) async {
    await register();
    running = true;
  }

  @override
  Future<void> stop() async => running = false;

  @override
  Future<void> fix(WatchNeed need) async {
    needs = {...needs}..remove(need);
    notifyListeners();
  }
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

  void lose() => _positions.addError(Exception('no signal'));

  @override
  Future<LocationAccess> requestAccess() async => access;

  LocationAccess access = LocationAccess.granted;
  final opened = <LocationAccess>[];

  @override
  Future<LocationAccess> currentAccess() async => access;

  @override
  Future<void> openSettings(LocationAccess access) async => opened.add(access);

  @override
  Stream<LatLng> watch() => _positions.stream;

  int? speed;

  @override
  int? takeSpeed() {
    final now = speed;
    speed = null;
    return now;
  }

  @override
  Future<int?> batteryLevel() async => 80;
}

/// A drawn face, in place of someone's photo.
Uint8List drawnPhoto({List<int> back = const [250, 214, 165]}) {
  img.Color rgb(int r, int g, int b) => img.ColorRgb8(r, g, b);
  final picture = img.Image(width: 160, height: 160);
  img.fill(picture, color: rgb(back[0], back[1], back[2]));
  img.fillCircle(picture, x: 80, y: 170, radius: 62, color: rgb(60, 90, 130));
  img.fillCircle(picture, x: 80, y: 66, radius: 44, color: rgb(70, 45, 35));
  img.fillCircle(picture, x: 80, y: 78, radius: 36, color: rgb(224, 172, 130));
  img.fillCircle(picture, x: 67, y: 76, radius: 4, color: rgb(40, 30, 30));
  img.fillCircle(picture, x: 93, y: 76, radius: 4, color: rgb(40, 30, 30));
  return img.encodeJpg(picture);
}

/// Answers like Photon does, without a network.
class FakePhoton {
  final asked = <Uri>[];
  bool isDown = false;

  static const _shops = [
    ('Al Nakheel Mall', 'shop', 'mall', 24.7150, 46.6780),
    ('Panda', 'shop', 'supermarket', 24.7120, 46.6720),
    ('Lemon Pharmacy', 'amenity', 'pharmacy', 24.7165, 46.6730),
    ('Kunooz Pharmacy', 'amenity', 'pharmacy', 24.7110, 46.6790),
  ];

  PlaceSearch get search => PlaceSearch(
        client: MockClient((request) async {
          asked.add(request.url);
          if (isDown) return http.Response('', 503);
          final values = request.url.queryParameters;
          final words = values['q']?.toLowerCase();
          final tag = values['osm_tag'];
          return http.Response(
            jsonEncode({
              'features': [
                for (final (name, key, value, lat, lng) in _shops)
                  if (words != null
                      ? name.toLowerCase().contains(words)
                      : tag == null
                          ? name == 'Panda'
                          : tag == '$key:$value')
                    {
                      'geometry': {
                        'coordinates': [lng, lat],
                      },
                      'properties': {
                        'name': name,
                        'osm_key': key,
                        'osm_value': value,
                        'street': 'King Fahd Road',
                        'city': 'Riyadh',
                      },
                    },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
}

class FakeRecorder implements VoiceRecorder {
  bool allowed = true;
  bool cancelled = false;

  @override
  Future<bool> start() async => allowed;

  @override
  Future<Uint8List?> stop() async => Uint8List.fromList(List.filled(900, 1));

  @override
  Future<void> cancel() async => cancelled = true;

  @override
  Future<void> dispose() async {}
}
