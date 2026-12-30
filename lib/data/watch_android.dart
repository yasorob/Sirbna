import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import '../l10n/strings.dart';
import 'app_settings.dart';
import 'background_watch.dart';
import 'family_repository.dart';
import 'home_widgets.dart';
import 'watch_task.dart';

BackgroundWatch createWatch(AppSettings settings) =>
    Platform.isAndroid ? AndroidWatch(settings) : BackgroundWatch();

/// The app's side of the service. See watch_task.dart for the other side.
class AndroidWatch extends BackgroundWatch {
  AndroidWatch(this._settings) {
    _settings.addListener(_onSettings);
  }

  /// The service counts the app as gone when it hears nothing for longer.
  static const _pulse = Duration(seconds: 20);

  final AppSettings _settings;
  Future<DeviceKey> Function()? _register;
  DeviceKey? _device;
  Timer? _timer;
  bool _running = false;
  bool _starting = false;
  bool _inFront = true;
  String? _saved;
  Set<WatchNeed> _missing = const {};

  @override
  bool get isSupported => true;

  @override
  bool get isRunning => _running;

  @override
  Set<WatchNeed> get missing => _missing;

  @override
  set inFront(bool value) {
    _inFront = value;
    _tell();
  }

  void _tell() {
    if (_running) FlutterForegroundTask.sendDataToTask(_inFront ? 'front' : 'back');
  }

  @override
  Future<void> start(Future<DeviceKey> Function() register) async {
    _register = register;
    if (_starting) return;
    _starting = true;
    try {
      _device ??= await register();
      await _save();
      final s = S(_settings.isEnglish);
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'watch_1',
          channelName: s.watchChannel,
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
        ),
        iosNotificationOptions: const IOSNotificationOptions(),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.repeat(30000),
          autoRunOnBoot: true,
          autoRunOnMyPackageReplaced: true,
          stopWithTask: false,
        ),
      );
      if (await FlutterForegroundTask.isRunningService) {
        FlutterForegroundTask.sendDataToTask('reload');
      } else {
        await FlutterForegroundTask.startService(
          serviceId: 501,
          serviceTypes: const [ForegroundServiceTypes.specialUse],
          notificationTitle: s.watchTitle,
          notificationText: s.watchText,
          notificationIcon:
              const NotificationIcon(metaDataName: 'com.sirbna.icon'),
          callback: startWatching,
        );
      }
      _running = await FlutterForegroundTask.isRunningService;
      _tell();
      _timer ??= Timer.periodic(_pulse, (_) => _beat());
    } on FamilyException {
      // No connection. The next pulse tries again.
      _timer ??= Timer.periodic(_pulse, (_) => _beat());
    } finally {
      _starting = false;
    }
    await check();
  }

  Future<void> _beat() async {
    _running = await FlutterForegroundTask.isRunningService;
    final register = _register;
    if (_running) {
      _tell();
    } else if (_inFront && register != null) {
      // Android only lets an app on the screen start a service.
      await start(register);
    }
  }

  /// What the service needs, where it can read it without the app.
  Future<void> _save() async {
    final device = _device;
    if (device == null) return;
    final config = jsonEncode({
      'topic': device.topic,
      'key': device.key,
      'en': _settings.isEnglish,
      'places': _settings.placeAlerts,
      'chat': _settings.chatAlerts,
    });
    if (config == _saved) return;
    _saved = config;
    await FlutterForegroundTask.saveData(key: watchConfigKey, value: config);
    await HomeWidgets.setUp(S(_settings.isEnglish), device.key);
  }

  Future<void> _onSettings() async {
    final before = _saved;
    await _save();
    if (_running && _saved != before) {
      FlutterForegroundTask.sendDataToTask('reload');
    }
  }

  @override
  Future<void> stop() async {
    await HomeWidgets.clear();
    _timer?.cancel();
    _timer = null;
    _register = null;
    _device = null;
    _saved = null;
    _running = false;
    await FlutterForegroundTask.removeData(key: watchConfigKey);
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }

  @override
  Future<void> check() async {
    final next = <WatchNeed>{
      if (await FlutterForegroundTask.checkNotificationPermission() !=
          NotificationPermission.granted)
        WatchNeed.notifications,
      if (await Geolocator.checkPermission() != LocationPermission.always)
        WatchNeed.location,
      if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations)
        WatchNeed.battery,
    };
    if (setEquals(next, _missing)) return;
    _missing = next;
    notifyListeners();
  }

  @override
  Future<void> fix(WatchNeed need) async {
    try {
      switch (need) {
        case WatchNeed.notifications:
          final now = await FlutterForegroundTask.requestNotificationPermission();
          if (now == NotificationPermission.permanently_denied) {
            await Geolocator.openAppSettings();
          }
        case WatchNeed.location:
          // Once "while using" is allowed, Android asks about "all the time".
          final before = await Geolocator.checkPermission();
          final now = await Geolocator.requestPermission();
          if (now != LocationPermission.always &&
              (now == LocationPermission.deniedForever || now == before)) {
            await Geolocator.openAppSettings();
          }
        case WatchNeed.battery:
          await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    } on Exception catch (e) {
      debugPrint("Couldn't ask for $need: $e");
    }
    await check();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _settings.removeListener(_onSettings);
    super.dispose();
  }
}
