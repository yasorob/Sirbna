import 'package:flutter/foundation.dart';

import 'app_settings.dart';
import 'watch_none.dart' if (dart.library.io) 'watch_android.dart' as platform;

/// What the phone has to allow for Sirbna to work while it is closed.
enum WatchNeed { notifications, location, battery }

/// What a phone needs to hear from the server on its own.
typedef DeviceKey = ({String topic, String key});

/// Keeps a small service on the phone after the app is closed. It listens for
/// calls for help, calls, messages and arrivals, and shares this phone's
/// location. No push service and no account are involved.
///
/// Only Android allows this.
class BackgroundWatch extends ChangeNotifier {
  factory BackgroundWatch.ofThisPhone(AppSettings settings) =>
      platform.createWatch(settings);

  BackgroundWatch();

  bool get isSupported => false;

  /// Whether the service is on. It then does the alerting whenever the app is
  /// not on the screen.
  bool get isRunning => false;

  /// What is still missing. Empty when all is well, or not known yet.
  Set<WatchNeed> get missing => const {};

  Future<void> start(Future<DeviceKey> Function() register) async {}

  Future<void> stop() async {}

  /// Tells the service whether the person is looking at the app.
  set inFront(bool value) {}

  Future<void> check() async {}

  /// Asks the phone for one thing, or opens the settings that have it.
  Future<void> fix(WatchNeed need) async {}
}
