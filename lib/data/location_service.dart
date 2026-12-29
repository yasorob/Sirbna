import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum LocationAccess { granted, denied, blocked, serviceOff }

abstract class LocationService {
  Future<LocationAccess> requestAccess();

  Stream<LatLng> watch();

  /// Null when the phone doesn't say.
  Future<int?> batteryLevel();
}

/// Reads this phone's own location while the app is open or in the background.
class DeviceLocationService implements LocationService {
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

  /// A new reading only after 25 meters, which saves battery and data.
  ///
  /// On Android a notification keeps the app running behind other apps, and
  /// shows the person that it is on. It ends when the app is swiped away.
  @override
  Stream<LatLng> watch() {
    const accuracy = LocationAccuracy.high;
    const meters = 25;
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Geolocator.getPositionStream(
      locationSettings: android
          ? AndroidSettings(
              accuracy: accuracy,
              distanceFilter: meters,
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'سربنا شغّال',
                notificationText: 'افتح التطبيق لتوقف مشاركة مكانك.',
                notificationChannelName: 'مشاركة الموقع',
                enableWakeLock: true,
                setOngoing: true,
              ),
            )
          : const LocationSettings(
              accuracy: accuracy,
              distanceFilter: meters,
            ),
    ).map((p) => LatLng(p.latitude, p.longitude));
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
