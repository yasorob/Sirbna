import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Choices kept on this phone only.
class AppSettings extends ChangeNotifier {
  AppSettings([this._prefs]);

  static Future<AppSettings> load() async =>
      AppSettings(await SharedPreferences.getInstance());

  final SharedPreferences? _prefs;
  final _values = <String, Object>{};

  T? _read<T>(String key) => (_values[key] ?? _prefs?.get(key)) as T?;

  void _write(String key, Object value) {
    _values[key] = value;
    final prefs = _prefs;
    if (prefs != null) {
      unawaited(
        value is bool ? prefs.setBool(key, value) : prefs.setString(key, '$value'),
      );
    }
    notifyListeners();
  }

  /// 'ar', 'en', or empty to follow the phone.
  String get language => _read<String>('language') ?? '';
  set language(String value) => _write('language', value);

  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_read<String>('theme')] ?? ThemeMode.light;
  set themeMode(ThemeMode value) => _write('theme', value.name);

  bool get seenIntro => _read<bool>('seen_intro') ?? false;
  set seenIntro(bool value) => _write('seen_intro', value);

  /// The first steps on the page about me: whether the return code was seen,
  /// and whether the list was closed.
  bool get seenReturnCode => _read<bool>('seen_return_code') ?? false;
  set seenReturnCode(bool value) => _write('seen_return_code', value);

  bool get hideSteps => _read<bool>('hide_steps') ?? false;
  set hideSteps(bool value) => _write('hide_steps', value);

  bool get placeAlerts => _read<bool>('place_alerts') ?? true;
  set placeAlerts(bool value) => _write('place_alerts', value);

  bool get chatAlerts => _read<bool>('chat_alerts') ?? true;
  set chatAlerts(bool value) => _write('chat_alerts', value);

  bool get sounds => _read<bool>('sounds') ?? true;
  set sounds(bool value) => _write('sounds', value);

  /// The language in use, also where there is no screen to ask.
  bool get isEnglish => switch (language) {
        'en' => true,
        'ar' => false,
        _ => WidgetsBinding.instance.platformDispatcher.locale.languageCode !=
            'ar',
      };

  Locale get locale => Locale(isEnglish ? 'en' : 'ar');
}
