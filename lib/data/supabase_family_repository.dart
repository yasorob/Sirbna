import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'family_repository.dart';
import 'models.dart';

/// Keeps the family on Supabase. See supabase/migrations for the server side.
///
/// A live change only says that a table changed. The app then reads that table
/// again, so a change that was missed while offline is never lost.
class SupabaseFamilyRepository implements FamilyRepository {
  SupabaseFamilyRepository(this._client);

  static const _timeout = Duration(seconds: 15);

  final SupabaseClient _client;
  final _members = StreamController<List<Member>>.broadcast();
  final _places = StreamController<List<Place>>.broadcast();
  final _events = StreamController<List<FamilyEvent>>.broadcast();
  final _messages = StreamController<FamilyMessage>.broadcast();
  final _sos = StreamController<List<FamilyMessage>>.broadcast();

  final _loading = <String>{};
  final _changedAgain = <String>{};
  final _seenMessages = <int>{};
  bool _messagesLoaded = false;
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
  Future<void> leaveFamily() => _call('leave_family');

  // Live data -----------------------------------------------------------------

  @override
  Stream<List<Member>> watchMembers() => _members.stream;

  @override
  Stream<List<Place>> watchPlaces() => _places.stream;

  @override
  Stream<List<FamilyEvent>> watchEvents() => _events.stream;

  @override
  Stream<FamilyMessage> watchMessages() => _messages.stream;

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
          callback: (_) => _reloadQuietly(table, load),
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
      ];

  @override
  Future<void> refresh() => Future.wait([
        for (final (table, load) in _tables) _reload(table, load),
      ]);

  @override
  Future<void> stop() async {
    final channel = _channel;
    _channel = null;
    _familyId = null;
    _messagesLoaded = false;
    _seenMessages.clear();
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
    if (_members.isClosed) return;
    _members.add([
      for (final row in rows)
        Member(
          id: row['id'] as String,
          name: row['name'] as String,
          position: _point(row),
          updatedAt: _time(row['located_at']),
          isMe: row['id'] == _myId,
          battery: row['battery'] as int?,
          pausedUntil: _time(row['paused_until']),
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
        .neq('kind', MessageKind.sos.name)
        .order('created_at', ascending: false)
        .limit(40);
    final first = !_messagesLoaded;
    _messagesLoaded = true;
    for (final row in rows.reversed) {
      final message = _message(row);
      if (!_seenMessages.add(message.id) || _messages.isClosed) continue;
      // What was already there when the app opened is old news.
      final age = DateTime.now().difference(message.at);
      if (!first && age.inMinutes < 10) _messages.add(message);
    }
  }

  /// Unlike the other messages, a call for help also reaches someone who opens
  /// the app later, until it is cancelled or an hour old.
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
        kind: MessageKind.values.byName(row['kind'] as String),
        memberId: row['member_id'] as String,
        memberName: row['member_name'] as String,
        at: _time(row['created_at'])!,
        isMine: row['member_id'] == _myId,
        text: row['body'] as String?,
        position: _point(row),
      );

  // Actions -------------------------------------------------------------------

  @override
  Future<void> updateMyLocation(LatLng position, {int? battery}) =>
      _call('update_location', {
        'new_lat': position.latitude,
        'new_lng': position.longitude,
        'new_battery': battery,
      });

  @override
  Future<void> setPausedUntil(DateTime? until) =>
      _call('pause_sharing', {'until': until?.toUtc().toIso8601String()});

  @override
  Future<void> askWhereEveryoneIs() => _call('ask_where');

  @override
  Future<void> sendReply(String text) => _call('send_reply', {'body': text});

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
  Future<void> addPlace(String name, LatLng center, double radius) async {
    await _guard(
      () => _client.from('places').insert({
        'family_id': _familyId,
        'name': name,
        'lat': center.latitude,
        'lng': center.longitude,
        'radius': radius.round(),
      }),
    );
    await _reload('places', _loadPlaces);
  }

  @override
  Future<void> setPlaceAlerts(String placeId, bool on) async {
    await _guard(
      () => _client.from('places').update({'alerts': on}).eq('id', placeId),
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
    await _messages.close();
    await _sos.close();
  }

  // Helpers -------------------------------------------------------------------

  Future<void> _call(String function, [Map<String, Object?>? params]) =>
      _guard(() => _client.rpc<dynamic>(function, params: params));

  /// Turns every failure into a [FamilyException].
  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run().timeout(_timeout);
    } on FamilyException {
      rethrow;
    } on PostgrestException catch (e) {
      throw FamilyException(
        switch (e.message) {
          'bad_code' => FamilyError.badCode,
          'family_full' => FamilyError.familyFull,
          'too_soon' => FamilyError.tooSoon,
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
