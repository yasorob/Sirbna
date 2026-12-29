import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/strings.dart';
import 'app_settings.dart';
import 'background_watch.dart';
import 'notifications.dart';

enum AlertKind { sos, call, chat, place }

/// Gets the person's attention: with a sound while the app is in front, and
/// with a notification while it runs behind another app.
///
/// Where the app is closed, the phone's own service does this instead. See
/// watch_task.dart.
abstract class AlertPlayer {
  Future<void> start();

  Future<void> show(AlertKind kind, String title, String body);

  Future<void> clear(AlertKind kind);

  /// Rings until [stopRinging].
  Future<void> ring();

  Future<void> stopRinging();

  /// Whether the app is on the screen.
  bool inFront = true;
}

class DeviceAlertPlayer extends AlertPlayer {
  DeviceAlertPlayer(this._settings, this._watch);

  final AppSettings _settings;
  final BackgroundWatch _watch;
  final _notifications = FlutterLocalNotificationsPlugin();
  final _ringer = AudioPlayer();
  final _chime = AudioPlayer();
  bool _ready = false;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> start() async {
    if (_ready || !_isAndroid) return;
    try {
      await startNotifications(_notifications);
      await _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } on Exception catch (e) {
      debugPrint('Notifications are unavailable: $e');
    }
  }

  @override
  Future<void> show(AlertKind kind, String title, String body) async {
    if (inFront || !_ready) {
      await _play(kind);
      return;
    }
    // The service tells about everything while the app is not on the screen.
    if (_watch.isRunning) return;
    await postAlert(_notifications, S(_settings.isEnglish), kind, title, body);
  }

  @override
  Future<void> clear(AlertKind kind) async {
    if (_ready) await _notifications.cancel(id: kind.index);
  }

  Future<void> _play(AlertKind kind) async {
    // A call for help is heard even with the sounds turned off.
    if (!_settings.sounds && kind != AlertKind.sos) return;
    if (kind == AlertKind.call) return;
    await _try(
      () => _chime.play(
        AssetSource(
          switch (kind) {
            AlertKind.sos => 'sounds/sos.wav',
            AlertKind.place => 'sounds/arrival.wav',
            _ => 'sounds/chat.wav',
          },
        ),
      ),
    );
  }

  @override
  Future<void> ring() => _try(() async {
        if (!inFront && _watch.isRunning) return;
        await _ringer.setReleaseMode(ReleaseMode.loop);
        await _ringer.play(AssetSource('sounds/ring.wav'));
      });

  @override
  Future<void> stopRinging() => _try(_ringer.stop);

  /// A browser refuses sound until the person has touched the page. That is no
  /// reason to fail.
  static Future<void> _try(Future<void> Function() play) async {
    try {
      await play();
    } on Object catch (e) {
      debugPrint('Sound is unavailable: $e');
    }
  }
}
