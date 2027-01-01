import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alert_sounds.dart';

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

  /// Whether this person heard that the day route is on, and how to stop it.
  bool get routeTold => _read<bool>('route_told') ?? false;
  set routeTold(bool value) => _write('route_told', value);

  /// The family this phone was the last to leave, while it can be taken back.
  ({String code, DateTime until, String name})? get keptFamily {
    final parts = (_read<String>('kept_family') ?? '').split('\n');
    if (parts.length != 3) return null;
    final until = DateTime.tryParse(parts[1]);
    if (until == null || !until.isAfter(DateTime.now())) return null;
    return (code: parts[0], until: until, name: parts[2]);
  }

  void keepFamily(String code, String name) {
    final until = DateTime.now().add(const Duration(days: 7));
    _write('kept_family', '$code\n${until.toIso8601String()}\n$name');
  }

  void forgetKeptFamily() => _write('kept_family', '');

  /// The newest missed call that was told, so that it is told once.
  DateTime? get toldMissed => DateTime.tryParse(_read<String>('told_missed') ?? '');
  set toldMissed(DateTime? value) =>
      _write('told_missed', value?.toIso8601String() ?? '');

  /// When the list of calls was last looked at.
  DateTime? get callsSeen => DateTime.tryParse(_read<String>('calls_seen') ?? '');
  set callsSeen(DateTime? value) =>
      _write('calls_seen', value?.toIso8601String() ?? '');

  bool get placeAlerts => _read<bool>('place_alerts') ?? true;
  set placeAlerts(bool value) => _write('place_alerts', value);

  bool get chatAlerts => _read<bool>('chat_alerts') ?? true;
  set chatAlerts(bool value) => _write('chat_alerts', value);

  bool get sounds => _read<bool>('sounds') ?? true;
  set sounds(bool value) => _write('sounds', value);

  /// One of [soundChoices]. SoundProvider.kt reads the same keys.
  /// A sound that is no longer there counts as all of them.
  String soundOf(SoundKind kind) {
    final choice = _read<String>('sound_${kind.file}');
    return soundChoices.contains(choice) ? choice! : mixedSounds;
  }

  void setSound(SoundKind kind, String choice) =>
      _write('sound_${kind.file}', choice);

  /// The language in use, also where there is no screen to ask.
  bool get isEnglish => switch (language) {
        'en' => true,
        'ar' => false,
        _ => WidgetsBinding.instance.platformDispatcher.locale.languageCode !=
            'ar',
      };

  Locale get locale => Locale(isEnglish ? 'en' : 'ar');
}
