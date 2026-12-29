import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/strings.dart';
import 'app_settings.dart';

enum AlertKind { sos, call, chat, place }

/// Gets the person's attention: with a sound while the app is in front, and
/// with a notification while it runs behind another app.
///
/// Nothing here reaches a phone where the app is closed. That needs a push
/// service.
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
  DeviceAlertPlayer(this._settings);

  final AppSettings _settings;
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
      await _notifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
        ),
      );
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
    final s = S(_settings.isEnglish);
    // Android fixes a channel's sound when it is first made. A new sound
    // needs a new id.
    final (channel, name, sound) = switch (kind) {
      AlertKind.sos => ('sos_1', s.channelSos, 'sos'),
      AlertKind.call => ('calls_1', s.channelCalls, 'ring'),
      AlertKind.chat => ('chat_1', s.channelChat, 'chat'),
      AlertKind.place => ('places_1', s.channelPlaces, 'arrival'),
    };
    final urgent = kind == AlertKind.sos || kind == AlertKind.call;
    await _notifications.show(
      id: kind.index,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          name,
          importance: urgent ? Importance.max : Importance.high,
          priority: urgent ? Priority.max : Priority.high,
          sound: RawResourceAndroidNotificationSound(sound),
          category: switch (kind) {
            AlertKind.sos => AndroidNotificationCategory.alarm,
            AlertKind.call => AndroidNotificationCategory.call,
            AlertKind.chat => AndroidNotificationCategory.message,
            AlertKind.place => AndroidNotificationCategory.status,
          },
          audioAttributesUsage: kind == AlertKind.sos
              ? AudioAttributesUsage.alarm
              : AudioAttributesUsage.notification,
          styleInformation: BigTextStyleInformation(body),
        ),
      ),
    );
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
