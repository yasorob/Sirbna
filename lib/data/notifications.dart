import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/strings.dart';
import 'alert_player.dart';
import 'alert_sounds.dart';

/// Android's notifications, the same from the app and from its service.

Future<void> startNotifications(FlutterLocalNotificationsPlugin plugin) async {
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
    ),
  );
  // From older versions. They would stay in the phone's settings for good.
  final android = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  for (final old in ['calls_1', 'chat_1', 'places_1']) {
    await android?.deleteNotificationChannel(channelId: old);
  }
}

/// Next to the alerts, which use the first few numbers.
const _updateId = 502;

/// Says that a newer version is out. It makes no sound: it can wait. Tapping it
/// opens the app, which has the button that gets it.
Future<void> postUpdate(FlutterLocalNotificationsPlugin plugin, S s) =>
    plugin.show(
      id: _updateId,
      title: s.updateTitle,
      body: s.updateBody,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'updates_1',
          s.channelUpdates,
          playSound: false,
          enableVibration: false,
          category: AndroidNotificationCategory.recommendation,
          styleInformation: BigTextStyleInformation(s.updateBody),
        ),
      ),
    );

Future<void> clearUpdate(FlutterLocalNotificationsPlugin plugin) =>
    plugin.cancel(id: _updateId);

/// Another tune each time. See SoundProvider.kt.
AndroidNotificationSound _bird(SoundKind kind) => UriAndroidNotificationSound(
      'content://com.sirbna.sirbna.sounds/${kind.file}',
    );

/// [insistent] repeats the sound until the person looks.
Future<void> postAlert(
  FlutterLocalNotificationsPlugin plugin,
  S s,
  AlertKind kind,
  String title,
  String body, {
  bool insistent = false,
  Duration? gone,
}) {
  // Android fixes a channel's sound when it is first made. A new sound needs a
  // new id.
  final (channel, name, sound) = switch (kind) {
    AlertKind.sos => (
        'sos_1',
        s.channelSos,
        const RawResourceAndroidNotificationSound('sos') as AndroidNotificationSound,
      ),
    AlertKind.call => ('calls_2', s.channelCalls, _bird(SoundKind.ring)),
    AlertKind.chat => ('chat_2', s.channelChat, _bird(SoundKind.chat)),
    AlertKind.place => ('places_2', s.channelPlaces, _bird(SoundKind.place)),
  };
  final urgent = kind == AlertKind.sos || kind == AlertKind.call;
  return plugin.show(
    id: kind.index,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        name,
        importance: urgent ? Importance.max : Importance.high,
        priority: urgent ? Priority.max : Priority.high,
        sound: sound,
        category: switch (kind) {
          AlertKind.sos => AndroidNotificationCategory.alarm,
          AlertKind.call => AndroidNotificationCategory.call,
          AlertKind.chat => AndroidNotificationCategory.message,
          AlertKind.place => AndroidNotificationCategory.status,
        },
        audioAttributesUsage: kind == AlertKind.sos
            ? AudioAttributesUsage.alarm
            : AudioAttributesUsage.notification,
        // FLAG_INSISTENT
        additionalFlags: insistent ? Int32List.fromList([4]) : null,
        timeoutAfter: gone?.inMilliseconds,
        styleInformation: BigTextStyleInformation(body),
      ),
    ),
  );
}
