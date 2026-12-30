import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../l10n/strings.dart';
import 'app_settings.dart';
import 'background_watch.dart';
import 'fix_filter.dart';

enum LocationAccess { granted, denied, blocked, serviceOff }

abstract class LocationService {
  Future<LocationAccess> requestAccess();

  /// The same without asking the person anything.
  Future<LocationAccess> currentAccess();

  /// Opens the phone's settings where [access] can be changed.
  Future<void> openSettings(LocationAccess access);

  Stream<LatLng> watch();

  /// How fast the last reading was, in km/h. Only once for each reading, so
  /// that a phone lying still isn't said to be driving.
  int? takeSpeed();

  /// Null when the phone doesn't say.
  Future<int?> batteryLevel();
}

/// Reads this phone's own location while the app is open or in the background.
class DeviceLocationService implements LocationService {
  DeviceLocationService(this._settings, this._watch);

  final AppSettings _settings;
  final BackgroundWatch _watch;

  /// Allowed also while the app is not in use.
  bool _always = false;
  final _battery = Battery();
  int? _speed;

  @override
  int? takeSpeed() {
    final speed = _speed;
    _speed = null;
    return speed;
  }

  @override
  Future<LocationAccess> requestAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.serviceOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    _always = permission == LocationPermission.always;
    return _read(permission);
  }

  @override
  Future<LocationAccess> currentAccess() async =>
      await Geolocator.isLocationServiceEnabled()
          ? _read(await Geolocator.checkPermission())
          : LocationAccess.serviceOff;

  @override
  Future<void> openSettings(LocationAccess access) async {
    try {
      await (access == LocationAccess.serviceOff
          ? Geolocator.openLocationSettings()
          : Geolocator.openAppSettings());
    } on Object catch (e) {
      debugPrint('No settings to open here: $e');
    }
  }

  static LocationAccess _read(LocationPermission permission) =>
      switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse =>
        LocationAccess.granted,
      LocationPermission.deniedForever => LocationAccess.blocked,
      _ => LocationAccess.denied,
    };

  /// Follows the phone closely, and passes on only the readings that
  /// [FixFilter] trusts.
  ///
  /// On Android a notification keeps the app running behind other apps, and
  /// shows the person that it is on. It ends when the app is swiped away.
  @override
  Stream<LatLng> watch() {
    const accuracy = LocationAccuracy.best;
    final filter = FixFilter();
    final s = S(_settings.isEnglish);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Geolocator.getPositionStream(
      locationSettings: android
          ? AndroidSettings(
              accuracy: accuracy,
              intervalDuration: const Duration(seconds: 8),
              // The service that watches for alerts is enough by itself, but
              // only for a phone that allowed location all the time.
              foregroundNotificationConfig: _always && _watch.isRunning
                  ? null
                  : ForegroundNotificationConfig(
                notificationTitle: s.serviceTitle,
                notificationText: s.serviceText,
                notificationChannelName: s.serviceChannel,
                notificationIcon:
                    const AndroidResource(name: 'ic_notification'),
                enableWakeLock: true,
                setOngoing: true,
              ),
            )
          : const LocationSettings(accuracy: accuracy),
    )
        .where(
          (p) => filter.accepts(
            LatLng(p.latitude, p.longitude),
            p.accuracy,
            p.timestamp,
          ),
        )
        .map((p) {
      _speed = kilometersPerHour(p);
      return LatLng(p.latitude, p.longitude);
    });
  }

  @override
  Future<int?> batteryLevel() async {
    try {
      final level = await _battery.batteryLevel;
      return level >= 0 && level <= 100 ? level : null;
    } on Object {
      return null;
    }
  }
}

/// Null when the phone doesn't know, or when the reading is too rough to say.
int? kilometersPerHour(Position p) {
  if (!p.speed.isFinite || p.speed < 0 || p.accuracy > 60) return null;
  return (p.speed * 3.6).round();
}
