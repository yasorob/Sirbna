import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';

import 'app_settings.dart';
import 'background_watch.dart';
import 'family_repository.dart';

@JS('sirbnaPush')
external _Push? get _push;

/// See web/push.js.
extension type _Push(JSObject _) implements JSObject {
  external bool supported();
  external String allowed();
  external JSPromise<JSString> current();
  external JSPromise<JSString> subscribe(String key);
  external JSPromise<JSAny?> stop();
}

BackgroundWatch createWatch(AppSettings settings) =>
    (_push?.supported() ?? false) ? WebWatch(settings) : BackgroundWatch();

/// Alerts on an iPhone's Home Screen and in browsers while Sirbna is closed.
/// They come through the phone maker's own service, which can't read them. The
/// location stays with the open app: no browser shares it from a closed one.
class WebWatch extends BackgroundWatch {
  WebWatch(this._settings) {
    _settings.addListener(() => unawaited(_save()));
  }

  final AppSettings _settings;
  FamilyRepository? _server;
  String? _key;
  String _subscription = '';
  String? _saved;
  bool _checked = false;

  @override
  bool get isSupported => true;

  @override
  Set<WatchNeed> get offered => const {WatchNeed.notifications};

  @override
  Set<WatchNeed> get missing => _checked && _key != null && _subscription.isEmpty
      ? const {WatchNeed.notifications}
      : const {};

  @override
  set server(FamilyRepository server) => _server = server;

  @override
  Future<void> start(Future<DeviceKey> Function() register) => check();

  @override
  Future<void> check() async {
    try {
      // Read before it is needed, so that a tap can ask right away.
      _key ??= await _server?.pushKey();
      _subscription = _push!.allowed() == 'granted'
          ? (await _push!.current().toDart).toDart
          : '';
      _checked = true;
      notifyListeners();
      await _save();
    } on Object catch (e) {
      debugPrint('Alerts while closed are unavailable: $e');
    }
  }

  @override
  Future<void> fix(WatchNeed need) async {
    final key = _key;
    if (key == null) return;
    try {
      _subscription = (await _push!.subscribe(key).toDart).toDart;
      await _save();
    } on Object catch (e) {
      debugPrint('Not subscribed: $e');
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final server = _server;
    if (server == null || _subscription.isEmpty) return;
    final now = '$_subscription ${_settings.isEnglish} '
        '${_settings.placeAlerts} ${_settings.chatAlerts}';
    if (now == _saved) return;
    final sub = jsonDecode(_subscription) as Map<String, dynamic>;
    final keys = sub['keys'] as Map<String, dynamic>;
    try {
      await server.savePush(
        endpoint: sub['endpoint'] as String,
        p256dh: keys['p256dh'] as String,
        auth: keys['auth'] as String,
        english: _settings.isEnglish,
        places: _settings.placeAlerts,
        chat: _settings.chatAlerts,
      );
      _saved = now;
    } on FamilyException catch (e) {
      debugPrint('The server did not take it: $e');
    }
  }

  @override
  Future<void> stop() async {
    _saved = null;
    _subscription = '';
    try {
      await _push!.stop().toDart;
    } on Object catch (e) {
      debugPrint('Still subscribed: $e');
    }
  }
}
