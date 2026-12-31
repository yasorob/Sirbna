import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'family_repository.dart';
import 'location_service.dart';
import 'models.dart';
import 'plans.dart';
import 'seen_alerts.dart';

enum StoreStatus { loading, offline, noFamily, ready }

/// The app's state. Screens read from here and call its methods.
///
/// The methods a person triggers throw [FamilyException], and the screen shows
/// it. Work in the background only changes [connected].
class FamilyStore extends ChangeNotifier {
  FamilyStore({
    required this.repository,
    required this.location,
    required this.seenAlerts,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  static const historyDays = 30;
  static const _heartbeat = Duration(minutes: 3);
  static const _distance = Distance();

  final FamilyRepository repository;
  final LocationService location;
  final SeenAlerts seenAlerts;
  final DateTime Function() _now;

  final _alerts = StreamController<FamilyEvent>.broadcast();
  final _incoming = StreamController<FamilyMessage>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];
  StreamSubscription<LatLng>? _locationSubscription;
  Timer? _timer;
  Timer? _locationRetry;
  bool _started = false;
  bool _disposed = false;
  Set<int>? _seenEvents;
  Set<int> _dismissedSos = {};
  int? _newestLine;
  int _readHere = 0;
  int? _newestDirect;
  final _directReadHere = <String, int>{};
  String? _chatWith;
  int _lastKey = 0;
  bool _chatOpen = false;
  bool _leaving = false;
  bool _inFront = true;

  StoreStatus status = StoreStatus.loading;
  Family? family;
  List<Member> members = const [];
  List<Place> places = const [];

  /// Newest first.
  List<FamilyEvent> events = const [];
  LocationAccess? locationAccess;

  /// The calls for help that are still open.
  List<FamilyMessage> activeSos = const [];

  /// The chat, newest first, and what is still on its way there.
  List<FamilyMessage> chat = const [];
  List<OutgoingMessage> outgoing = const [];

  /// All my private messages, newest first, whoever they are with.
  List<FamilyMessage> direct = const [];
  List<Reaction> reactions = const [];

  Plans plans = const Plans();

  /// True after this phone lost its place in the family, until the person
  /// has read why.
  bool wasRemoved = false;

  /// When I last asked "وينكم؟", and each person's latest reply by id.
  DateTime? askedAt;
  Map<String, FamilyMessage> replies = const {};

  /// Where this phone is. Kept here while paused, and not sent.
  LatLng? myPosition;

  /// Whether the last contact with the server worked.
  bool connected = true;

  /// Other people's arrivals and departures, to show right away.
  Stream<FamilyEvent> get alerts => _alerts.stream;

  /// Other people's new chat lines, to show right away.
  Stream<FamilyMessage> get incoming => _incoming.stream;

  DateTime get now => _now();

  Member? get me {
    for (final m in members) {
      if (m.isMe) return m;
    }
    return null;
  }

  /// My own call for help, while it is open.
  FamilyMessage? get mySos {
    for (final m in activeSos) {
      if (m.isMine) return m;
    }
    return null;
  }

  /// Other people's calls for help that I haven't closed on this phone.
  List<FamilyMessage> get pendingSos => [
        for (final m in activeSos)
          if (!m.isMine && !_dismissedSos.contains(m.id)) m,
      ];

  /// What this person last answered, if it is recent.
  /// It may be a code. S.quick words it.
  String? recentReplyOf(Member member) {
    final reply = replies[member.id];
    if (reply == null || _now().difference(reply.at).inMinutes >= 20) {
      return null;
    }
    return reply.text;
  }

  /// In meters. Null when either location is unknown.
  double? distanceTo(Member member) {
    final mine = myPosition ?? me?.position;
    final theirs = member.position;
    if (mine == null || theirs == null) return null;
    return _distance.as(LengthUnit.Meter, mine, theirs);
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

  /// Whether this person's location is too old to say where they are now.
  bool isStale(Member member) {
    final at = member.updatedAt;
    return !member.isMe && at != null && _now().difference(at).inMinutes >= 30;
  }

  /// The place where the whole family is right now, if there is one.
  Place? get togetherAt {
    if (members.length < 2) return null;
    Place? together;
    for (final member in members) {
      final place = isStale(member) ? null : placeOf(member);
      if (place == null || (together != null && place.id != together.id)) {
        return null;
      }
      together = place;
    }
    return together;
  }

  /// Who becomes the admin if I leave. Null when that changes nothing.
  Member? get nextAdmin {
    if (!(me?.isAdmin ?? false)) return null;
    final others = members.where((m) => !m.isMe);
    if (others.any((m) => m.isAdmin)) return null;
    for (final role in Role.values) {
      final next = others.where((m) => m.role == role).firstOrNull;
      if (next != null) return next;
    }
    return null;
  }

  /// Whether an admin lets me do this. Before the people are known nothing is
  /// hidden: the server checks it anyway.
  bool can(Right right) => me?.can(right) ?? true;

  // The family ----------------------------------------------------------------

  /// [quietly] keeps the page that is on the screen while it tries.
  Future<void> load({bool quietly = false}) async {
    if (!quietly) {
      status = StoreStatus.loading;
      _notify();
    }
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

  Future<void> rejoinFamily(String code) async =>
      _setFamily(await repository.rejoinFamily(code));

  Future<void> renameFamily(String name) async {
    await repository.renameFamily(name);
    await refreshFamily();
  }

  Future<void> renewInvite() async =>
      _setFamily(await repository.renewInvite());

  /// Someone else may have changed the invite code.
  Future<void> refreshFamily() async =>
      _setFamily(await repository.currentFamily());

  void _setFamily(Family? next) {
    if (next != null) wasRemoved = false;
    family = next;
    status = next == null ? StoreStatus.noFamily : StoreStatus.ready;
    _notify();
  }

  Future<String?> leaveFamily({bool keep = false}) async {
    _leaving = true;
    try {
      final code = await repository.leaveFamily(keep: keep);
      await _forgetFamily();
      return code;
    } finally {
      _leaving = false;
    }
  }

  /// Notices when this person came back on another phone, or was removed.
  Future<void> _checkFamily() async {
    if (status != StoreStatus.ready || _leaving) return;
    try {
      final current = await repository.currentFamily();
      if (status != StoreStatus.ready || _leaving) return;
      if (current == null) {
        wasRemoved = true;
        await _forgetFamily();
      } else {
        _setFamily(current);
      }
    } on FamilyException {
      // The next refresh asks again.
    }
  }

  Future<void> _forgetFamily() async {
    _stopFollowing();
    chat = const [];
    direct = const [];
    outgoing = const [];
    reactions = const [];
    plans = const Plans();
    _newestLine = null;
    _readHere = 0;
    _newestDirect = null;
    _directReadHere.clear();
    _chatWith = null;
    _chatOpen = false;
    members = const [];
    places = const [];
    events = const [];
    activeSos = const [];
    replies = const {};
    askedAt = null;
    myPosition = null;
    _setFamily(null);
    await repository.stop();
  }

  void _stopFollowing() {
    _started = false;
    _seenEvents = null;
    _timer?.cancel();
    _locationRetry?.cancel();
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
    _dismissedSos = await seenAlerts.load();
    if (!_started) return;
    _subscriptions
      ..add(repository.watchMembers().listen(_onMembers))
      ..add(
        repository.watchPlaces().listen((next) {
          places = next;
          _notify();
        }),
      )
      ..add(repository.watchEvents().listen(_onEvents))
      ..add(
        repository.watchSos().listen((next) {
          activeSos = next;
          _notify();
        }),
      )
      ..add(repository.watchChat().listen(_onChat))
      ..add(repository.watchDirect().listen(_onDirect))
      ..add(
        repository.watchReactions().listen((next) {
          reactions = next;
          _notify();
        }),
      )
      ..add(
        repository.watchPlans().listen((next) {
          plans = next;
          _notify();
        }),
      )
      ..add(repository.watchFamily().listen((_) => unawaited(_checkFamily())));
    // Shows the family that a phone lying still is still on, and catches up
    // on anything a weak connection missed.
    _timer = Timer.periodic(_heartbeat, (_) {
      unawaited(_sendLocation());
      unawaited(recheckLocation());
      // Behind another app there is nobody to show it to. Coming back reads it.
      if (_inFront) unawaited(refresh());
    });
    await _track(repository.start);
  }

  Future<void> refresh() => _track(repository.refresh);

  set inFront(bool inFront) {
    _inFront = inFront;
    repository.awake = inFront;
  }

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
    // Someone who has left has no chat to be in.
    if (_chatWith != null && memberById(_chatWith) == null) _chatWith = null;
    _notify();
    // Everyone but me, or nobody at all: this phone may be out.
    if (me == null) unawaited(_checkFamily());
    if (first && me != null) unawaited(_sendLocation());
  }

  void _onChat(List<FamilyMessage> next) {
    final newestSeen = _newestLine;
    chat = next;
    _newestLine = next.firstOrNull?.id ?? 0;
    if (newestSeen != null) {
      for (final message in next.reversed) {
        final id = message.memberId;
        if (message.id <= newestSeen || message.isMine) continue;
        if (message.kind == MessageKind.reply && id != null) {
          replies = {...replies, id: message};
        }
        // What waited while the phone was away for long is no longer news.
        if (_now().difference(message.at).inMinutes < 10) {
          _incoming.add(message);
        }
      }
    }
    if (_chatOpen) unawaited(_markRead());
    _notify();
  }

  void _onDirect(List<FamilyMessage> next) {
    final newestSeen = _newestDirect;
    direct = next;
    _newestDirect = next.firstOrNull?.id ?? 0;
    if (newestSeen != null) {
      for (final message in next.reversed) {
        if (message.id <= newestSeen || message.isMine || message.isDeleted) {
          continue;
        }
        if (_now().difference(message.at).inMinutes < 10) {
          _incoming.add(message);
        }
      }
    }
    if (_chatOpen) unawaited(_markRead());
    _notify();
  }

  // Chat ----------------------------------------------------------------------

  /// Who the open chat is with. Null for the whole family.
  String? get chatWith => _chatWith;

  set chatWith(String? id) {
    if (id == _chatWith) return;
    _chatWith = id;
    if (_chatOpen) unawaited(_markRead());
    _notify();
  }

  /// The lines of one chat, newest first.
  List<FamilyMessage> linesWith(String? id) => id == null
      ? chat
      : [
          for (final m in direct)
            if (m.withId == id) m,
        ];

  List<OutgoingMessage> outgoingTo(String? id) => [
        for (final m in outgoing)
          if (m.toId == id) m,
      ];

  /// The private messages from this person that I haven't read.
  int unreadFrom(String id) => direct
      .where(
        (m) =>
            m.withId == id &&
            !m.isMine &&
            !m.isSeen &&
            !m.isDeleted &&
            m.id > (_directReadHere[id] ?? 0),
      )
      .length;

  /// In the family's chat and all the private ones.
  int get allUnread => members
      .where((m) => !m.isMe)
      .fold(unread, (sum, m) => sum + unreadFrom(m.id));

  /// What the writer is called now, or was when they wrote it.
  String authorOf(FamilyMessage message) =>
      memberById(message.memberId)?.name ?? message.memberName;

  /// Who reacted to a message, and with what.
  Map<String, String> reactionsTo(FamilyMessage message) => {
        ...message.emojis,
        for (final r in reactions)
          if (r.messageId == message.id) r.memberId: r.emoji,
      };

  /// How many messages I haven't read. Lines the server wrote don't count.
  int get unread {
    final read = me?.lastRead ?? 0;
    return chat
        .where(
          (m) =>
              m.id > read &&
              m.id > _readHere &&
              !m.isMine &&
              m.kind != MessageKind.system,
        )
        .length;
  }

  FamilyMessage? messageById(int? id) {
    if (id == null) return null;
    for (final m in chat.followedBy(direct)) {
      if (m.id == id) return m;
    }
    return null;
  }

  Member? memberById(String? id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// The others who have seen this message.
  List<Member> seenBy(FamilyMessage message) => [
        for (final m in members)
          if (!m.isMe && m.lastRead >= message.id) m,
      ];

  set chatOpen(bool open) {
    _chatOpen = open;
    if (open) unawaited(_markRead());
  }

  Future<void> _markRead() async {
    final other = _chatWith;
    if (other != null) return _markDirectRead(other);
    final newest = chat.firstOrNull?.id ?? 0;
    if (newest <= _readHere || newest <= (me?.lastRead ?? 0)) return;
    _readHere = newest;
    _notify();
    try {
      await repository.markRead(newest);
    } on FamilyException {
      _readHere = 0; // Tries again with the next message.
    }
  }

  Future<void> _markDirectRead(String other) async {
    if (unreadFrom(other) == 0) return;
    final newest = linesWith(other).first.id;
    _directReadHere[other] = newest;
    _notify();
    try {
      await repository.markDirectRead(other, newest);
    } on FamilyException {
      _directReadHere.remove(other); // Tries again with the next message.
    }
  }

  /// Shows the message at once, and keeps it to try again if it fails.
  /// With [toId] it is private.
  Future<void> sendMessage(
    String text, {
    int? replyTo,
    LatLng? position,
    String? toId,
  }) =>
      _deliver(
        OutgoingMessage(
          key: ++_lastKey,
          text: text,
          at: _now(),
          replyTo: replyTo,
          position: position,
          toId: toId,
        ),
      );

  Future<void> sendMedia(
    MediaKind media,
    Uint8List bytes, {
    int? seconds,
    int? replyTo,
    String? toId,
  }) =>
      _deliver(
        OutgoingMessage(
          key: ++_lastKey,
          text: '',
          at: _now(),
          replyTo: replyTo,
          media: media,
          bytes: bytes,
          seconds: seconds,
          toId: toId,
        ),
      );

  Future<void> resend(OutgoingMessage message) =>
      _deliver(message.withFailed(false));

  void discard(OutgoingMessage message) {
    _dropOutgoing(message.key);
    _notify();
  }

  void _dropOutgoing(int key) => outgoing = [
        for (final m in outgoing)
          if (m.key != key) m,
      ];

  Future<void> _deliver(OutgoingMessage message) async {
    _dropOutgoing(message.key);
    outgoing = [...outgoing, message];
    _notify();
    try {
      final bytes = message.bytes;
      if (message.media case final media? when bytes != null) {
        await repository.sendMedia(
          media,
          bytes,
          seconds: message.seconds,
          replyTo: message.replyTo,
          toId: message.toId,
        );
      } else {
        await repository.sendMessage(
          message.text,
          replyTo: message.replyTo,
          position: message.position,
          toId: message.toId,
        );
      }
      _dropOutgoing(message.key);
    } on FamilyException {
      outgoing = [
        for (final m in outgoing)
          if (m.key == message.key) m.withFailed(true) else m,
      ];
    }
    _notify();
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
        onError: (Object _) => _lostLocation(),
        onDone: _lostLocation,
        cancelOnError: true,
      );
    }
    return access;
  }

  /// GPS drops out in a tunnel or a basement, and comes back. Only what the
  /// phone itself says is a reason to bother the person.
  void _lostLocation() {
    _locationSubscription = null;
    _locationRetry?.cancel();
    if (_started) {
      _locationRetry = Timer(const Duration(seconds: 5), recheckLocation);
    }
  }

  /// What tapping the line about a hidden location does. Once the phone has
  /// stopped asking, only its settings help.
  Future<void> fixLocation() async {
    final access = locationAccess;
    if (access == LocationAccess.blocked ||
        access == LocationAccess.serviceOff) {
      await location.openSettings(access!);
    } else {
      await shareMyLocation();
    }
  }

  /// Picks up again after location was allowed or turned on elsewhere.
  Future<void> recheckLocation() async {
    if (!_started || _locationSubscription != null || locationAccess == null) {
      return;
    }
    final access = await location.currentAccess();
    if (access == LocationAccess.granted) {
      await shareMyLocation();
    } else if (access != locationAccess) {
      locationAccess = access;
      _notify();
    }
  }

  /// While paused, the location doesn't leave the phone.
  Future<void> _sendLocation() async {
    final position = myPosition;
    final self = me;
    if (position == null || self == null || self.isPausedAt(_now())) return;
    final battery = await location.batteryLevel();
    final speed = location.takeSpeed();
    await _track(
      () => repository.updateMyLocation(
        position,
        battery: battery,
        speed: speed,
      ),
    );
  }

  Future<void> setPausedUntil(DateTime? until) async {
    await repository.setPausedUntil(until);
    members = [for (final m in members) m.isMe ? m.withPause(until) : m];
    _notify();
    if (until == null) unawaited(_sendLocation());
  }

  /// Works while paused too: pressing the button shares this one location.
  Future<void> sendSos() async {
    // A connection often drops for a moment. This is the one message that must
    // not be lost to that, so it tries again before giving up.
    for (var tries = 1;; tries++) {
      try {
        await repository.sendSos(myPosition ?? me?.position);
        break;
      } on FamilyException catch (e) {
        if (e.error != FamilyError.offline || tries == 3) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    // Brings back the call itself, so that it can be cancelled.
    await refresh();
  }

  Future<void> cancelSos() async {
    await repository.cancelSos();
    activeSos = [
      for (final m in activeSos)
        if (!m.isMine) m,
    ];
    _notify();
  }

  /// Closes a call for help on this phone for good, not only until the app is
  /// opened again.
  Future<void> dismissSos(int id) async {
    _dismissedSos = {..._dismissedSos, id};
    _notify();
    await seenAlerts.save(_dismissedSos);
  }

  /// Asks everyone "وينكم؟".
  Future<void> ask() async {
    try {
      await repository.askWhereEveryoneIs();
    } on FamilyException catch (e) {
      // Asked moments ago: the question and its replies still stand.
      if (e.error != FamilyError.tooSoon || askedAt == null) rethrow;
      return;
    }
    askedAt = _now();
    replies = const {};
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopFollowing();
    unawaited(_alerts.close());
    unawaited(_incoming.close());
    unawaited(repository.dispose());
    super.dispose();
  }
}
