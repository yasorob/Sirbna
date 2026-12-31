import 'dart:async';
import 'dart:convert';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/strings.dart';
import 'alert_player.dart';
import 'fix_filter.dart';
import 'home_widgets.dart';
import 'location_service.dart';
import 'notifications.dart';
import 'supabase_config.dart';
import 'update_check.dart';
import 'watch_news.dart';
import 'widget_people.dart';

const watchConfigKey = 'watch';
const _toldBuildKey = 'told_build';

@pragma('vm:entry-point')
void startWatching() => FlutterForegroundTask.setTaskHandler(WatchTask());

/// Runs in the service, with or without the app.
///
/// It never touches the app's own sign-in: two places renewing one session
/// would sign the person out. It has a key of its own, for one function on the
/// server. See supabase/migrations.
class WatchTask extends TaskHandler {
  static const _appIsGone = Duration(seconds: 50);
  static const _restWhenLive = Duration(minutes: 4);
  static const _restWhenNot = Duration(seconds: 50);
  static const _restForUpdates = Duration(hours: 3);

  final _notifications = FlutterLocalNotificationsPlugin();
  SupabaseClient? _client;
  RealtimeChannel? _channel;
  Map<String, dynamic>? _config;
  StreamSubscription<Position>? _gps;
  LatLng? _position;
  int? _speed;
  DateTime? _heardApp;
  DateTime? _syncedAt;
  DateTime? _updatesAt;
  bool _front = false;
  bool _live = false;
  bool _syncing = false;
  bool _syncAgain = false;
  String? _ringing;
  bool _sosShown = false;
  DateTime? _pausedUntil;

  S get _s => S(_config?['en'] == true);

  bool get _appIsHere {
    final at = _heardApp;
    return at != null && DateTime.now().difference(at) < _appIsGone;
  }

  bool get _isPaused => _pausedUntil?.isAfter(DateTime.now()) ?? false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // The app started it, so the person is looking at the app.
    if (starter == TaskStarter.developer) {
      _front = true;
      _heardApp = DateTime.now();
    }
    await startNotifications(_notifications);
    // An update starts this again, and then there is nothing left to tell.
    final told = await FlutterForegroundTask.getData<int>(key: _toldBuildKey);
    if (told != null && told <= appBuild) await clearUpdate(_notifications);
    await _reload();
  }

  Future<void> _reload() async {
    final saved = await FlutterForegroundTask.getData<String>(key: watchConfigKey);
    if (saved == null) {
      await FlutterForegroundTask.stopService();
      return;
    }
    final before = _config?['topic'];
    final config = _config = jsonDecode(saved) as Map<String, dynamic>;
    if (config['topic'] != before) await _connect(config['topic'] as String);
    await _sync();
  }

  Future<void> _connect(String topic) async {
    final client = _client ??= SupabaseClient(
      SupabaseConfig.url,
      SupabaseConfig.publishableKey,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    final old = _channel;
    if (old != null) await client.removeChannel(old);
    _channel = client
        .channel('device:$topic')
        .onBroadcast(event: 'wake', callback: (_) => unawaited(_sync()))
        .subscribe((status, _) {
      _live = status == RealtimeSubscribeStatus.subscribed;
      // Whatever came while the line was down.
      if (_live) unawaited(_sync());
    });
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_followGps());
    unawaited(_lookForUpdate());
    final last = _syncedAt;
    final rest = _live ? _restWhenLive : _restWhenNot;
    if (last == null || DateTime.now().difference(last) > rest) {
      unawaited(_sync());
    }
  }

  @override
  void onReceiveData(Object data) {
    switch (data) {
      case 'front' || 'back':
        _heardApp = DateTime.now();
        _front = data == 'front';
      case 'reload':
        unawaited(_reload());
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _gps?.cancel();
    await _client?.dispose();
  }

  // Where this phone is -------------------------------------------------------

  /// The app does this itself while it is there. Without "all the time",
  /// Android gives a closed app no location.
  Future<void> _followGps() async {
    final wanted = !_appIsHere &&
        !_isPaused &&
        await Geolocator.checkPermission() == LocationPermission.always;
    if (!wanted) {
      await _gps?.cancel();
      _gps = null;
      _position = null;
      return;
    }
    if (_gps != null) return;
    final filter = FixFilter();
    _gps = Geolocator.getPositionStream(
      // Gentler on the battery than while someone is looking.
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        intervalDuration: const Duration(seconds: 30),
      ),
    ).listen(
      (p) {
        final at = LatLng(p.latitude, p.longitude);
        if (!filter.accepts(at, p.accuracy, p.timestamp)) return;
        _position = at;
        _speed = kilometersPerHour(p);
        unawaited(_sync());
      },
      onError: (Object _) => _gps = null,
      onDone: () => _gps = null,
      cancelOnError: true,
    );
  }

  Future<int?> _battery() async {
    try {
      return await Battery().batteryLevel;
    } on Object {
      return null;
    }
  }

  // News ----------------------------------------------------------------------

  Future<void> _sync() async {
    final key = _config?['key'];
    final client = _client;
    if (key == null || client == null) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final position = _appIsHere || _isPaused ? null : _position;
        final speed = _speed;
        _speed = null;
        final answer = await client.rpc<dynamic>('device_sync', params: {
          'device_key': key,
          if (position != null) ...{
            'new_lat': position.latitude,
            'new_lng': position.longitude,
            'new_battery': await _battery(),
            if (speed != null) 'new_speed': speed,
          },
        }).timeout(const Duration(seconds: 15));
        if (answer == null) {
          // Out of the family, or back on another phone.
          await _notifications.cancelAll();
          await FlutterForegroundTask.removeData(key: watchConfigKey);
          await FlutterForegroundTask.stopService();
          return;
        }
        _syncedAt = DateTime.now();
        await _tell(WatchNews.of(answer as Map<String, dynamic>));
        // The app does this itself while it is looked at. Behind another app it
        // reads nothing.
        if (!_front || !_appIsHere) await _showFamily(client, key as String);
      } while (_syncAgain);
    } on Object catch (e) {
      // The next wake or the next round tries again. Nothing is lost: the
      // server remembers what this phone has been told.
      debugPrint('No news: $e');
    } finally {
      _syncing = false;
    }
  }

  /// Tells the person once about each new version. While they look at the app,
  /// the app tells them itself.
  Future<void> _lookForUpdate() async {
    final now = DateTime.now();
    final last = _updatesAt;
    if (_front && _appIsHere) return;
    if (last != null && now.difference(last) < _restForUpdates) return;
    _updatesAt = now;
    try {
      final build = await UpdateCheck.latestBuild();
      if (build == null) {
        // No connection. Again in a quarter of an hour.
        _updatesAt = now.subtract(_restForUpdates - const Duration(minutes: 15));
        return;
      }
      if (build <= appBuild) return;
      final told = await FlutterForegroundTask.getData<int>(key: _toldBuildKey);
      if (told != null && told >= build) return;
      await postUpdate(_notifications, _s);
      await FlutterForegroundTask.saveData(key: _toldBuildKey, value: build);
    } on Object catch (e) {
      debugPrint("Couldn't tell about the update: $e");
    }
  }

  /// Keeps the family widget right, if there is one.
  Future<void> _showFamily(SupabaseClient client, String key) async {
    if (!await HomeWidgets.any()) return;
    final family = await client.rpc<dynamic>(
      'device_family',
      params: {'device_key': key},
    ).timeout(const Duration(seconds: 15));
    if (family is! Map<String, dynamic>) return;
    await HomeWidgets.showFamily(
      family['name'] as String,
      widgetPeople(_s, family),
    );
    await HomeWidgets.showLines(widgetLines(_s, family));
  }

  Future<void> _tell(WatchNews news) async {
    _pausedUntil = news.pausedUntil;
    final quiet = _front && _appIsHere;
    if (_sosShown && !news.isSosOpen) {
      _sosShown = false;
      await _notifications.cancel(id: AlertKind.sos.index);
    }
    final call = news.call;
    if (_ringing != null && _ringing != call?.id) {
      _ringing = null;
      await _notifications.cancel(id: AlertKind.call.index);
    }
    if (quiet) return;
    if (call != null && call.id != _ringing) {
      _ringing = call.id;
      await _post(AlertKind.call, _s.callFrom(call.name), _s.tapToAnswer,
          insistent: true, gone: const Duration(seconds: 40));
    }
    if (news.missed.isNotEmpty) {
      await _post(
        AlertKind.call,
        _s.missedCall(news.missed.toSet().join(_s.en ? ', ' : '، ')),
        _s.appName,
      );
    }
    for (final alert in news.alerts(
      _s,
      places: _config?['places'] != false,
      chat: _config?['chat'] != false,
    )) {
      if (alert.kind == AlertKind.sos) _sosShown = true;
      await _post(
        alert.kind,
        alert.title,
        alert.body,
        insistent: alert.kind == AlertKind.sos,
      );
    }
  }

  Future<void> _post(
    AlertKind kind,
    String title,
    String body, {
    bool insistent = false,
    Duration? gone,
  }) =>
      postAlert(
        _notifications,
        _s,
        kind,
        title,
        body,
        insistent: insistent,
        gone: gone,
      );
}
