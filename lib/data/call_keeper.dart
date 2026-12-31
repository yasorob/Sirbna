import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps a call alive on Android while another app is in front or the screen is
/// off, with a notification that shows how long it has been and can end it. See
/// CallService.kt.
class CallKeeper {
  /// Turned on by main(). Tests have no phone.
  static bool enabled = false;

  static const _channel = MethodChannel('sirbna/call');
  static bool _on = false;
  static bool get _works =>
      enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isSupported => _works;

  /// [hangUp] is for the button on the notification.
  static void listen(VoidCallback hangUp) {
    if (!_works) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'hangUp') hangUp();
    });
  }

  static Future<void> show({
    required String name,
    required String line,
    required String end,
    required String channel,
    DateTime? since,
  }) async {
    if (!_works) return;
    _on = true;
    try {
      await _channel.invokeMethod<void>('show', {
        'name': name,
        'line': line,
        'end': end,
        'channel': channel,
        'since': since?.millisecondsSinceEpoch ?? 0,
      });
    } on Object catch (e) {
      // The call still works while the app is in front.
      debugPrint('The call has no notification: $e');
    }
  }

  static Future<void> hide() async {
    if (!_works || !_on) return;
    _on = false;
    try {
      await _channel.invokeMethod<void>('hide');
    } on Object catch (e) {
      debugPrint('The call notification stays: $e');
    }
  }
}
