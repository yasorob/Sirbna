import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../l10n/strings.dart';
import 'app_settings.dart';
import 'fix_filter.dart';

enum LocationAccess { granted, denied, blocked, serviceOff }

abstract class LocationService {
  Future<LocationAccess> requestAccess();

  Stream<LatLng> watch();

  /// Null when the phone doesn't say.
  Future<int?> batteryLevel();
}

/// Reads this phone's own location while the app is open or in the background.
class DeviceLocationService implements LocationService {
  DeviceLocationService(this._settings);

  final AppSettings _settings;
  final _battery = Battery();

  @override
  Future<LocationAccess> requestAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.serviceOff;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse =>
        LocationAccess.granted,
      LocationPermission.deniedForever => LocationAccess.blocked,
      _ => LocationAccess.denied,
    };
  }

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
              foregroundNotificationConfig: ForegroundNotificationConfig(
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
        .map((p) => LatLng(p.latitude, p.longitude));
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
