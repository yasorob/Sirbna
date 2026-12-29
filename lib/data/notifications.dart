import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/strings.dart';
import 'alert_player.dart';

/// Android's notifications, the same from the app and from its service.

Future<void> startNotifications(FlutterLocalNotificationsPlugin plugin) =>
    plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
      ),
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
    AlertKind.sos => ('sos_1', s.channelSos, 'sos'),
    AlertKind.call => ('calls_1', s.channelCalls, 'ring'),
    AlertKind.chat => ('chat_1', s.channelChat, 'chat'),
    AlertKind.place => ('places_1', s.channelPlaces, 'arrival'),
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
        // FLAG_INSISTENT
        additionalFlags: insistent ? Int32List.fromList([4]) : null,
        timeoutAfter: gone?.inMilliseconds,
        styleInformation: BigTextStyleInformation(body),
      ),
    ),
  );
}
