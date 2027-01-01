import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/strings.dart';
import 'home_widgets.dart';
import 'supabase_config.dart';

/// Leaves what the widgets show where they can read it. The drawing is in
/// android/app/src/main/kotlin/com/sirbna/sirbna/SirbnaWidgets.kt. Used by the
/// app, and by its service while the app is closed.
class HomeWidgets {
  static bool get isSupported => Platform.isAndroid;

  static const _package = 'com.sirbna.sirbna';
  static const _names = {
    HomeWidgetKind.family: 'FamilyWidget',
    HomeWidgetKind.ask: 'AskWidget',
    HomeWidgetKind.sos: 'SosWidget',
    HomeWidgetKind.bar: 'BarWidget',
    HomeWidgetKind.fine: 'FineWidget',
    HomeWidgetKind.call: 'CallWidget',
    HomeWidgetKind.chat: 'ChatWidget',
  };

  static String? _shown;
  static String? _lines;
  static final _photos = <String, int>{};

  static const _channel = MethodChannel('sirbna/widgets');

  /// Says when a tap comes in while the app is already running.
  static void listen(void Function() tapped) {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'tapped') tapped();
    });
  }

  /// What was tapped to open the app: sirbna://sos, sirbna://member?id=… and
  /// so on. Told once. See MainActivity.kt.
  static Future<Uri?> takeTap() async {
    if (!isSupported) return null;
    try {
      final tapped = await _channel.invokeMethod<String>('takeTap');
      return tapped == null ? null : Uri.tryParse(tapped);
    } on Object {
      return null;
    }
  }

  /// Puts a tap back that could not be followed, for the next page to take.
  static Future<void> giveBack(Uri tapped) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('giveBack', '$tapped');
    } on Object {
      // The app is closing. There is nobody left to follow it.
    }
  }

  /// What was shared to the app from a map app. Told once. See
  /// ShareActivity.kt.
  static Future<String?> takeShared() async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('takeShared');
    } on Object {
      return null;
    }
  }

  static Future<bool> any() async {
    if (!isSupported) return false;
    try {
      return (await HomeWidget.getInstalledWidgets()).isNotEmpty;
    } on Object {
      return false;
    }
  }

  /// Asks the home screen to add one. False when it can't be asked.
  static Future<bool> add(HomeWidgetKind kind) async {
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: '$_package.${_names[kind]}',
      );
      return true;
    } on Object catch (e) {
      debugPrint('No widget added: $e');
      return false;
    }
  }

  static Future<void> _draw(HomeWidgetKind kind) => HomeWidget.updateWidget(
        qualifiedAndroidName: '$_package.${_names[kind]}',
      );

  /// The words in the app's language, and the key that asks "Where are you?".
  static Future<void> setUp(S s, String key) async {
    if (!isSupported) return;
    try {
      for (final (name, value) in [
        ('w_key', key),
        ('w_url', SupabaseConfig.url),
        ('w_api', SupabaseConfig.publishableKey),
        ('w_ask', s.whereAreYou),
        ('w_ask_short', s.widgetAskShort),
        ('w_asking', s.asking),
        ('w_asked', s.widgetAsked),
        ('w_failed', s.widgetFailed),
        ('w_way', s.onMyWay),
        ('w_meet', s.meetUp),
        ('w_sos_word', s.widgetSosWord),
        ('w_open', s.widgetOpen),
        ('w_fine', s.widgetName(HomeWidgetKind.fine)),
        ('w_say_fine', s.quick('#fine')),
        ('w_say_home', s.quick('#home')),
        ('w_say_arrived', s.quick('#arrived')),
        ('w_me', s.me),
        ('w_saying', s.widgetSaying),
        ('w_said', s.widgetSaid),
        ('w_chat', s.widgetName(HomeWidgetKind.chat)),
        ('w_no_lines', s.widgetNoLines),
      ]) {
        await HomeWidget.saveWidgetData<String>(name, value);
      }
      await HomeWidget.saveWidgetData<bool>('w_rtl', !s.en);
      for (final kind in HomeWidgetKind.values) {
        await _draw(kind);
      }
    } on Object catch (e) {
      debugPrint('Widgets are not set up: $e');
    }
  }

  /// [photos] is null where they aren't known, and the last ones stay.
  static Future<void> showFamily(
    String title,
    List<WidgetPerson> people, {
    Map<String, Uint8List?>? photos,
  }) async {
    if (!isSupported) return;
    try {
      var changed = false;
      for (final MapEntry(key: id, value: photo)
          in (photos ?? const <String, Uint8List?>{}).entries) {
        final mark = photo == null ? 0 : identityHashCode(photo);
        if (_photos[id] == mark) continue;
        _photos[id] = mark;
        changed = true;
        final folder = Directory(
          '${(await getApplicationSupportDirectory()).path}/widget',
        );
        await folder.create(recursive: true);
        final file = File('${folder.path}/$id.jpg');
        if (photo != null) await file.writeAsBytes(photo, flush: true);
        await HomeWidget.saveWidgetData<String>(
          'w_photo_$id',
          photo == null ? null : file.path,
        );
      }
      final now = jsonEncode([title, for (final p in people) p.toJson()]);
      if (now == _shown && !changed) return;
      _shown = now;
      await HomeWidget.saveWidgetData<String>('w_title', title);
      await HomeWidget.saveWidgetData<String>(
        'w_people',
        jsonEncode([for (final p in people) p.toJson()]),
      );
      await _draw(HomeWidgetKind.family);
      await _draw(HomeWidgetKind.call);
    } on Object catch (e) {
      debugPrint('The family widget stays as it was: $e');
    }
  }

  /// The last lines of the family chat, the newest last.
  static Future<void> showLines(List<WidgetLine> lines) async {
    if (!isSupported) return;
    try {
      final now = jsonEncode([
        for (final l in lines)
          {
            'name': l.name,
            'text': l.text.replaceAll('\n', ' '),
            'time': clock(l.at),
          },
      ]);
      if (now == _lines) return;
      _lines = now;
      await HomeWidget.saveWidgetData<String>('w_lines', now);
      await _draw(HomeWidgetKind.chat);
    } on Object catch (e) {
      debugPrint('The chat widget stays as it was: $e');
    }
  }

  /// Out of the family: nothing about it stays on the home screen.
  static Future<void> clear() async {
    if (!isSupported) return;
    try {
      _shown = null;
      _lines = null;
      _photos.clear();
      await HomeWidget.saveWidgetData<String>('w_lines', null);
      await HomeWidget.saveWidgetData<String>('w_people', null);
      await HomeWidget.saveWidgetData<String>('w_title', null);
      await HomeWidget.saveWidgetData<String>('w_key', null);
      final folder = Directory(
        '${(await getApplicationSupportDirectory()).path}/widget',
      );
      if (await folder.exists()) await folder.delete(recursive: true);
      await _draw(HomeWidgetKind.family);
      await _draw(HomeWidgetKind.call);
      await _draw(HomeWidgetKind.chat);
    } on Object catch (e) {
      debugPrint('Widgets are not cleared: $e');
    }
  }
}
