import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'background_watch.dart';
import 'family_repository.dart';
import 'media_cache.dart';
import 'models.dart';
import 'plans.dart';

/// Keeps the family on Supabase. See supabase/migrations for the server side.
///
/// A live change only says that a table changed. The app then reads that table
/// again, so a change that was missed while offline is never lost.
class SupabaseFamilyRepository implements FamilyRepository {
  SupabaseFamilyRepository(this._client);

  static const _timeout = Duration(seconds: 15);
  static const _chatPage = 100;

  /// A photo takes a while on a weak connection.
  static const _slow = Duration(seconds: 60);

  final SupabaseClient _client;
  final _members = StreamController<List<Member>>.broadcast();
  final _places = StreamController<List<Place>>.broadcast();
  final _events = StreamController<List<FamilyEvent>>.broadcast();
  final _chat = StreamController<List<FamilyMessage>>.broadcast();
  final _direct = StreamController<List<FamilyMessage>>.broadcast();
  final _reactions = StreamController<List<Reaction>>.broadcast();
  final _calls = StreamController<List<CallInfo>>.broadcast();
  final _family = StreamController<void>.broadcast();
  final _sos = StreamController<List<FamilyMessage>>.broadcast();

  final _plans = StreamController<Plans>.broadcast();
  bool _awake = true;

  /// What the chat has shown lately, so that scrolling back is instant.
  final _media = <int, Uint8List>{};

  final _loading = <String>{};
  final _changedAgain = <String>{};

  /// Each person's photo, and which one it is. Read once, not on every move.
  final _photos = <String, (String, Uint8List?)>{};
  int _chatLines = _chatPage;
  int _directLines = _chatPage;
  RealtimeChannel? _channel;
  String? _familyId;

  String? get _myId => _client.auth.currentUser?.id;

  // The family ----------------------------------------------------------------

  @override
  Future<Family?> currentFamily() => _guard(() async {
        if (_client.auth.currentSession == null) return null;
        final row = await _client.from('families').select().maybeSingle();
        if (row == null) return null;
        _familyId = row['id'] as String;
        return Family(
          id: row['id'] as String,
          name: row['name'] as String,
          inviteCode: row['invite_code'] as String,
          inviteExpiresAt: _time(row['invite_expires_at'])!,
          speedLimit: row['speed_limit'] as int?,
        );
      });

  @override
  Future<Family> createFamily(String familyName, String myName) => _enter(
        'create_family',
        {'family_name': familyName, 'my_name': myName},
      );

  @override
  Future<Family> joinFamily(String code, String myName) =>
      _enter('join_family', {'code': code, 'my_name': myName});

  @override
  Future<Family> rejoinFamily(String code) =>
      _enter('rejoin_family', {'code': code});

  /// No email or password: the account lives on this phone.
  Future<Family> _enter(String function, Map<String, Object?> params) async {
    if (_client.auth.currentSession == null) {
      await _guard(() => _client.auth.signInAnonymously());
    }
    await _guard(() async {
      try {
        await _client.rpc<dynamic>(function, params: params);
      } on PostgrestException catch (e) {
        // An earlier try got through, but its answer never reached the phone.
        if (e.message != 'already_in_family') rethrow;
      }
    });
    return _requireFamily();
  }

  Future<Family> _requireFamily() async {
    final family = await currentFamily();
    if (family == null) throw const FamilyException(FamilyError.other);
    return family;
  }

  @override
  Future<Family> renewInvite() async {
    await _call('renew_invite');
    return _requireFamily();
  }

  @override
  Future<void> renameFamily(String name) =>
      _call('rename_family', {'new_name': name});

  @override
  Future<String?> leaveFamily({bool keep = false}) =>
      _get('leave_family', keep ? {'keep': true} : null);

  @override
  Future<void> removeMember(String memberId) async {
    await _call('remove_member', {'member': memberId});
    _reloadQuietly('members', _loadMembers);
  }

  @override
  Future<void> setRole(String memberId, Role role) async {
    await _call('set_role', {'member': memberId, 'new_role': role.name});
    await _reload('members', _loadMembers);
  }

  @override
  Future<void> setRights(String memberId, Set<Right>? rights) async {
    await _call('set_rights', {
      'member': memberId,
      'new_rights': rights?.map((r) => r.name).toList(),
    });
    await _reload('members', _loadMembers);
  }

  @override
  Future<void> setAdmin(String memberId, bool isAdmin) async {
    await _call('set_admin', {'member': memberId, 'is_admin': isAdmin});
    _reloadQuietly('members', _loadMembers);
  }

  @override
  Future<void> updateProfile({
    required String name,
    required int? color,
    required String? avatar,
    required String? phone,
  }) async {
    await _call('update_profile', {
      'new_name': name,
      'new_color': color,
      'new_avatar': avatar,
      'new_phone': phone,
    });
    await _reload('members', _loadMembers);
  }

  @override
  Future<void> setPhoto(Uint8List? jpeg) async {
    await _call('set_photo', {'photo': jpeg == null ? null : base64Encode(jpeg)});
    _reloadQuietly('members', _loadMembers);
  }

  @override
  Future<String> myReturnCode() => _get('my_return_code');

  @override
  Future<String> newReturnCode() => _get('new_return_code');

  @override
  Future<String> makeReturnCode(String memberId) =>
      _get('make_return_code', {'member': memberId});

  // Live data -----------------------------------------------------------------

  @override
  Stream<List<Member>> watchMembers() => _members.stream;

  @override
  Stream<List<Place>> watchPlaces() => _places.stream;

  @override
  Stream<List<FamilyEvent>> watchEvents() => _events.stream;

  @override
  Stream<List<FamilyMessage>> watchChat() => _chat.stream;

  @override
  Stream<List<FamilyMessage>> watchDirect() => _direct.stream;

  @override
  Stream<List<Reaction>> watchReactions() => _reactions.stream;

  @override
  Stream<List<CallInfo>> watchCalls() => _calls.stream;

  @override
  Stream<void> watchFamily() => _family.stream;

  @override
  Stream<List<FamilyMessage>> watchSos() => _sos.stream;

  @override
  Future<void> start() async {
    if (_channel == null) {
      final channel = _client.channel('family');
      for (final (table, load) in _tables) {
        channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (_) {
            if (_awake || !_canWait.contains(table)) {
              _reloadQuietly(table, load);
            }
          },
        );
      }
      for (final table in _planTables.skip(1)) {
        channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (_) => _reloadQuietly('trips', _loadPlans),
        );
      }
      _channel = channel;
      channel.subscribe((status, _) {
        // Also runs after a lost connection returns.
        if (status == RealtimeSubscribeStatus.subscribed) {
          for (final (table, load) in _tables) {
            _reloadQuietly(table, load);
          }
        }
      });
    }
    await refresh();
  }

  List<(String, Future<void> Function())> get _tables => [
        ('members', _loadMembers),
        ('places', _loadPlaces),
        ('events', _loadEvents),
        ('messages', _loadMessages),
        ('direct', _loadDirect),
        ('reactions', _loadReactions),
        ('calls', _loadCalls),
        ('families', _loadFamily),
        ('trips', _loadPlans),
      ];

  /// Other tables that make up the plans, which are read as one.
  static const _planTables = ['trips', 'meetups', 'meet_answers', 'checks'];

  /// Nobody sees these move while the app is behind another one, and coming
  /// back reads everything again.
  static const _canWait = {'members', 'places', 'reactions'};

  @override
  set awake(bool awake) => _awake = awake;

  @override
  Future<void> refresh() => Future.wait([
        for (final (table, load) in _tables) _reload(table, load),
      ]);

  @override
  Future<void> stop() async {
    final channel = _channel;
    _channel = null;
    _familyId = null;
    _chatLines = _chatPage;
    _directLines = _chatPage;
    _photos.clear();
    _media.clear();
    if (channel != null) await _client.removeChannel(channel);
  }

  /// One read per table at a time, so an old answer can't replace a new one.
  Future<void> _reload(String table, Future<void> Function() load) async {
    if (!_loading.add(table)) {
      _changedAgain.add(table);
      return;
    }
    try {
      do {
        _changedAgain.remove(table);
        await _guard(load);
      } while (_changedAgain.contains(table));
    } finally {
      _loading.remove(table);
    }
  }

  void _reloadQuietly(String table, Future<void> Function() load) {
    unawaited(
      _reload(table, load).catchError(
        (Object _) {},
        test: (e) => e is FamilyException,
      ),
    );
  }

  Future<void> _loadMembers() async {
    final rows = await _client
        .from('members')
        .select()
        .order('joined_at', ascending: true);
    _addMembers(rows);
    final wanted = {
      for (final row in rows)
        if (row['photo_at'] case final String at
            when _photos[row['id']]?.$1 != at)
          row['id'] as String: at,
    };
    if (wanted.isEmpty) return;
    final photos = await _client
        .from('photos')
        .select()
        .inFilter('member_id', wanted.keys.toList());
    final read = {
      for (final photo in photos)
        photo['member_id'] as String: base64Decode(photo['jpeg'] as String),
    };
    for (final MapEntry(key: id, value: at) in wanted.entries) {
      _photos[id] = (at, read[id]);
    }
    _addMembers(rows);
  }

  void _addMembers(List<Map<String, dynamic>> rows) {
    if (_members.isClosed) return;
    _members.add([
      for (final row in rows)
        Member(
          id: row['id'] as String,
          name: row['name'] as String,
          position: _point(row),
          updatedAt: _time(row['located_at']),
          isMe: row['id'] == _myId,
          isAdmin: row['role'] == 'admin',
          role: Role.values.asNameMap()[row['role']] ?? Role.member,
          ownRights: switch (row['rights']) {
            final List<dynamic> names => {
                for (final n in names) ?Right.values.asNameMap()[n],
              },
            _ => null,
          },
          battery: row['battery'] as int?,
          pausedUntil: _time(row['paused_until']),
          color: row['color'] as int?,
          avatar: row['avatar'] as String?,
          // An older photo stays until the new one is here.
          photo: row['photo_at'] == null ? null : _photos[row['id']]?.$2,
          phone: row['phone'] as String?,
          lastRead: row['last_read'] as int,
          sharesRoute: row['share_route'] as bool? ?? false,
        ),
    ]);
  }

  Future<void> _loadPlaces() async {
    final rows = await _client
        .from('places')
        .select()
        .order('created_at', ascending: true);
    if (_places.isClosed) return;
    _places.add([
      for (final row in rows)
        Place(
          id: row['id'] as String,
          name: row['name'] as String,
          center: _point(row)!,
          radius: (row['radius'] as num).toDouble(),
          alerts: row['alerts'] as bool,
          alertOn: AlertOn.values.byName(row['alert_on'] as String),
          icon: row['icon'] as String?,
          color: row['color'] as int?,
        ),
    ]);
  }

  Future<void> _loadEvents() async {
    final rows = await _client
        .from('events')
        .select()
        .order('created_at', ascending: false)
        .limit(200);
    if (_events.isClosed) return;
    _events.add([
      for (final row in rows)
        FamilyEvent(
          id: row['id'] as int,
          memberId: row['member_id'] as String,
          memberName: row['member_name'] as String,
          placeName: row['place_name'] as String,
          type: EventType.values.byName(row['type'] as String),
          at: _time(row['created_at'])!,
          isMine: row['member_id'] == _myId,
          alert: row['alert'] as bool,
        ),
    ]);
  }

  Future<void> _loadMessages() async {
    await _loadSos();
    final rows = await _client
        .from('messages')
        .select()
        .order('id', ascending: false)
        .limit(_chatLines);
    if (_chat.isClosed) return;
    _chat.add([for (final row in rows) _message(row)]);
  }

  /// A call for help also reaches someone who opens the app later, until it is
  /// cancelled or an hour old.
  Future<void> _loadSos() async {
    final rows = await _client
        .from('messages')
        .select()
        .eq('kind', MessageKind.sos.name)
        .isFilter('resolved_at', null)
        .order('created_at', ascending: false)
        .limit(20);
    if (_sos.isClosed) return;
    final now = DateTime.now();
    _sos.add([
      for (final message in rows.map(_message))
        if (now.difference(message.at).inMinutes < 60) message,
    ]);
  }

  FamilyMessage _message(Map<String, dynamic> row) => FamilyMessage(
        id: row['id'] as int,
        // A kind that a newer version added shows as an empty system line.
        kind: MessageKind.values.asNameMap()[row['kind']] ?? MessageKind.system,
        memberId: row['member_id'] as String?,
        memberName: row['member_name'] as String,
        at: _time(row['created_at'])!,
        isMine: row['member_id'] == _myId,
        text: row['body'] as String?,
        extra: row['extra'] as String?,
        position: _point(row),
        replyTo: row['reply_to'] as int?,
        isDeleted: row['deleted_at'] != null,
        isOver: row['resolved_at'] != null,
        media: MediaKind.values.asNameMap()[row['media']],
        seconds: row['seconds'] as int?,
      );

  Future<void> _loadDirect() async {
    final rows = await _client
        .from('direct')
        .select()
        .order('id', ascending: false)
        .limit(_directLines);
    if (_direct.isClosed) return;
    _direct.add([
      for (final row in rows)
        FamilyMessage(
          id: row['id'] as int,
          kind: MessageKind.values.asNameMap()[row['kind']] ?? MessageKind.text,
          memberId: row['sender'] as String,
          // The store knows the names.
          memberName: '',
          at: _time(row['created_at'])!,
          isMine: row['sender'] == _myId,
          text: row['body'] as String?,
          position: _point(row),
          replyTo: row['reply_to'] as int?,
          isDeleted: row['deleted_at'] != null,
          media: MediaKind.values.asNameMap()[row['media']],
          seconds: row['seconds'] as int?,
          withId: (row['sender'] == _myId ? row['receiver'] : row['sender'])
              as String,
          isSeen: row['read_at'] != null,
          emojis: {
            for (final side in ['sender', 'receiver'])
              if (row['${side}_emoji'] case final String emoji)
                row[side] as String: emoji,
          },
        ),
    ]);
  }

  Future<void> _loadReactions() async {
    final rows = await _client.from('reactions').select().limit(1000);
    if (_reactions.isClosed) return;
    _reactions.add([
      for (final row in rows)
        Reaction(
          messageId: row['message_id'] as int,
          memberId: row['member_id'] as String,
          emoji: row['emoji'] as String,
        ),
    ]);
  }

  Future<void> _loadCalls() async {
    // The server keeps them this long.
    final since = DateTime.now().subtract(const Duration(days: 30));
    final rows = await _client
        .from('calls')
        .select()
        .gte('created_at', since.toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(100);
    if (_calls.isClosed) return;
    _calls.add([
      for (final row in rows)
        CallInfo(
          id: row['id'] as String,
          callerId: row['caller'] as String,
          calleeId: row['callee'] as String,
          status: CallStatus.values.byName(row['status'] as String),
          at: _time(row['created_at'])!,
          isIncoming: row['callee'] == _myId,
          offer: row['offer'] as String?,
          answer: row['answer'] as String?,
          answeredAt: _time(row['answered_at']),
          endedAt: _time(row['ended_at']),
        ),
    ]);
  }

  Future<void> _loadPlans() async {
    final plans = await _client.rpc<dynamic>('plans');
    if (plans == null || _plans.isClosed) return;
    _plans.add(Plans.of(plans as Map<String, dynamic>));
  }

  Future<void> _loadFamily() async {
    if (!_family.isClosed) _family.add(null);
  }

  // Actions -------------------------------------------------------------------

  @override
  Future<void> updateMyLocation(
    LatLng position, {
    int? battery,
    int? speed,
  }) =>
      _call('update_location', {
        'new_lat': position.latitude,
        'new_lng': position.longitude,
        'new_battery': battery,
        if (speed != null) 'new_speed': speed,
      });

  @override
  Future<void> setPausedUntil(DateTime? until) =>
      _call('pause_sharing', {'until': until?.toUtc().toIso8601String()});

  @override
  Future<void> askWhereEveryoneIs() => _call('ask_where');

  @override
  Future<void> sendReply(String text) => _call('send_reply', {'body': text});

  @override
  Future<int> sendMessage(
    String text, {
    int? replyTo,
    LatLng? position,
    String? toId,
  }) async {
    if (toId != null) {
      return _sendDirect(toId, {
        'body': text,
        'reply_to': replyTo,
        'at_lat': position?.latitude,
        'at_lng': position?.longitude,
      });
    }
    final id = await _get<int>('send_message', {
      'body': text,
      'reply_to': replyTo,
      'at_lat': position?.latitude,
      'at_lng': position?.longitude,
    });
    _reloadQuietly('messages', _loadMessages);
    return id;
  }

  @override
  Future<int> sendMedia(
    MediaKind kind,
    Uint8List bytes, {
    int? seconds,
    int? replyTo,
    String? toId,
  }) async {
    final values = {
      'data': base64Encode(bytes),
      'seconds': seconds,
      'reply_to': replyTo,
    };
    final int id;
    if (toId != null) {
      id = await _sendDirect(toId, {'media': kind.name, ...values}, _slow);
    } else {
      id = await _get<int>('send_media', {'kind': kind.name, ...values}, _slow);
      _reloadQuietly('messages', _loadMessages);
    }
    _remember(id, bytes);
    unawaited(keep('$id', bytes));
    return id;
  }

  Future<int> _sendDirect(
    String toId,
    Map<String, Object?> values, [
    Duration timeout = _timeout,
  ]) async {
    final id =
        await _get<int>('send_direct', {'other': toId, ...values}, timeout);
    _reloadQuietly('direct', _loadDirect);
    return id;
  }

  @override
  Future<Uint8List?> media(int messageId) async {
    final known = _media[messageId] ?? await readKept('$messageId');
    if (known != null) {
      _remember(messageId, known);
      return known;
    }
    final data = await _get<String?>(
      'get_media',
      {'message': messageId},
      _slow,
    );
    if (data == null) return null;
    final bytes = base64Decode(data);
    _remember(messageId, bytes);
    unawaited(keep('$messageId', bytes));
    return bytes;
  }

  void _remember(int id, Uint8List bytes) {
    _media.remove(id);
    _media[id] = bytes;
    if (_media.length > 40) _media.remove(_media.keys.first);
  }

  // Plans ---------------------------------------------------------------------

  @override
  Stream<Plans> watchPlans() => _plans.stream;

  Future<void> _plan(String function, [Map<String, Object?>? params]) async {
    await _call(function, params);
    await _reload('trips', _loadPlans);
  }

  @override
  Future<void> startTrip(String name, LatLng to, {double radius = 120}) =>
      _plan('start_trip', {
        'to_name': name,
        'to_lat': to.latitude,
        'to_lng': to.longitude,
        'to_radius': radius.round(),
      });

  @override
  Future<void> stopTrip() => _plan('stop_trip');

  @override
  Future<void> setMeetup(String name, LatLng position, DateTime? at) =>
      _plan('set_meetup', {
        'to_name': name,
        'to_lat': position.latitude,
        'to_lng': position.longitude,
        'meet_time': at?.toUtc().toIso8601String(),
      });

  @override
  Future<void> answerMeetup(bool coming) =>
      _plan('answer_meetup', {'coming': coming});

  @override
  Future<void> endMeetup() => _plan('end_meetup');

  @override
  Future<void> saveCheck(ArrivalCheck check) async => _plan('save_check', {
        'member': check.memberId,
        'place': check.placeId,
        'due_time': check.time,
        'on_days': check.days.toList()..sort(),
        'time_zone': await _zone(),
        'check_id': check.id,
      });

  @override
  Future<void> deleteCheck(String id) => _plan('delete_check', {'check_id': id});

  static Future<String> _zone() async {
    try {
      return (await FlutterTimezone.getLocalTimezone()).identifier;
    } on Object catch (e) {
      debugPrint('No time zone name: $e');
      // The sign is the other way around in these names.
      final hours = DateTime.now().timeZoneOffset.inHours;
      return 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}';
    }
  }

  @override
  Future<void> setRouteSharing(bool on) async {
    await _call('set_route_sharing', {'is_on': on});
    await _reload('members', _loadMembers);
  }

  @override
  Future<DayRoute> routeOf(String memberId, DateTime from, DateTime to) async =>
      DayRoute(
        DayRoute.read(
          await _get<List<dynamic>>('route_of', {
            'member': memberId,
            'day_start': from.toUtc().toIso8601String(),
            'day_end': to.toUtc().toIso8601String(),
          }),
        ),
      );

  @override
  Future<void> setSpeedLimit(int? limit) =>
      _call('set_speed_limit', {'km': limit});

  @override
  Future<void> deleteMessage(int id) async {
    await _call('delete_message', {'message': id});
    await Future.wait([
      _reload('messages', _loadMessages),
      _reload('direct', _loadDirect),
    ]);
  }

  @override
  Future<void> react(int messageId, String? emoji) async {
    await _call('react', {'message': messageId, 'emoji': emoji});
    await Future.wait([
      _reload('reactions', _loadReactions),
      _reload('direct', _loadDirect),
    ]);
  }

  @override
  Future<void> markRead(int upTo) => _call('mark_read', {'up_to': upTo});

  @override
  Future<void> markDirectRead(String otherId, int upTo) =>
      _call('mark_direct_read', {'other': otherId, 'up_to': upTo});

  @override
  Future<void> loadOlderMessages() {
    _chatLines += _chatPage;
    return _reload('messages', _loadMessages);
  }

  @override
  Future<void> loadOlderDirect() {
    _directLines += _chatPage;
    return _reload('direct', _loadDirect);
  }

  @override
  Future<String> startCall(String memberId, String offer) =>
      _get('start_call', {'member': memberId, 'offer': offer});

  @override
  Future<void> answerCall(String callId, String answer) =>
      _call('answer_call', {'call': callId, 'answer': answer});

  @override
  Future<void> endCall(String callId) => _call('end_call', {'call': callId});

  @override
  Future<DeviceKey> registerDevice() async {
    final device = await _get<Map<String, dynamic>>('register_device');
    return (topic: device['topic'] as String, key: device['key'] as String);
  }

  @override
  Future<String?> pushKey() => _get<String?>('push_key');

  @override
  Future<void> savePush({
    required String endpoint,
    required String p256dh,
    required String auth,
    required bool english,
    required bool places,
    required bool chat,
  }) =>
      _call('save_push', {
        'endpoint': endpoint,
        'p256dh': p256dh,
        'auth': auth,
        'english': english,
        'places': places,
        'chat': chat,
      });

  @override
  Future<List<Map<String, dynamic>>> iceServers() async {
    final servers = await _get<List<dynamic>?>('ice_servers');
    return [
      for (final server in servers ?? const <dynamic>[])
        Map<String, dynamic>.from(server as Map),
    ];
  }

  @override
  Future<void> sendSos(LatLng? position) => _call('send_sos', {
        'at_lat': position?.latitude,
        'at_lng': position?.longitude,
      });

  @override
  Future<void> cancelSos() async {
    await _call('cancel_sos');
    _reloadQuietly('messages', _loadMessages);
  }

  @override
  Future<void> savePlace(Place place) async {
    final values = {
      'name': place.name,
      'lat': place.center.latitude,
      'lng': place.center.longitude,
      'radius': place.radius.round(),
      'alerts': place.alerts,
      'alert_on': place.alertOn.name,
      'icon': place.icon,
      'color': place.color,
    };
    await _guard<dynamic>(
      () => place.id.isEmpty
          ? _client.from('places').insert({...values, 'family_id': _familyId})
          : _client.from('places').update(values).eq('id', place.id),
    );
    await _reload('places', _loadPlaces);
  }

  @override
  Future<void> removePlace(String placeId) async {
    await _guard(() => _client.from('places').delete().eq('id', placeId));
    await _reload('places', _loadPlaces);
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _members.close();
    await _places.close();
    await _events.close();
    await _chat.close();
    await _direct.close();
    await _reactions.close();
    await _calls.close();
    await _family.close();
    await _sos.close();
    await _plans.close();
  }

  // Helpers -------------------------------------------------------------------

  Future<void> _call(String function, [Map<String, Object?>? params]) =>
      _get<dynamic>(function, params);

  Future<T> _get<T>(
    String function, [
    Map<String, Object?>? params,
    Duration timeout = _timeout,
  ]) =>
      _guard(timeout: timeout, () async {
        final result = await _client.rpc<dynamic>(function, params: params);
        return result as T;
      });

  /// Turns every failure into a [FamilyException].
  static Future<T> _guard<T>(
    Future<T> Function() run, {
    Duration timeout = _timeout,
  }) async {
    try {
      return await run().timeout(timeout);
    } on FamilyException {
      rethrow;
    } on PostgrestException catch (e) {
      throw FamilyException(
        switch (e.message) {
          'bad_code' => FamilyError.badCode,
          'family_full' => FamilyError.familyFull,
          'too_soon' => FamilyError.tooSoon,
          'name_taken' => FamilyError.nameTaken,
          'admin_only' => FamilyError.adminOnly,
          'not_allowed' => FamilyError.notAllowed,
          'last_admin' => FamilyError.lastAdmin,
          'busy' => FamilyError.busy,
          'call_over' => FamilyError.callOver,
          'paused' => FamilyError.paused,
          'already_there' => FamilyError.alreadyThere,
          'meetup_over' => FamilyError.meetupOver,
          'bad_time' => FamilyError.badTime,
          'too_many' => FamilyError.tooMany,
          'not_yours' => FamilyError.notYours,
          'not_shared' => FamilyError.notShared,
          'too_big' => FamilyError.tooBig,
          _ => FamilyError.other,
        },
      );
    } on AuthRetryableFetchException {
      throw const FamilyException(FamilyError.offline);
    } on AuthException {
      throw const FamilyException(FamilyError.other);
    } on Exception {
      throw const FamilyException(FamilyError.offline);
    }
  }

  static DateTime? _time(Object? value) =>
      value == null ? null : DateTime.parse(value as String).toLocal();

  static LatLng? _point(Map<String, dynamic> row) {
    final lat = row['lat'] as num?;
    final lng = row['lng'] as num?;
    if (lat == null || lng == null) return null;
    return LatLng(lat.toDouble(), lng.toDouble());
  }
}
