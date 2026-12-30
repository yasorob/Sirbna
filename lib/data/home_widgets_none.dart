import 'dart:typed_data';

import '../l10n/strings.dart';
import 'home_widgets.dart';

/// Only Android has home screen widgets for this app.
class HomeWidgets {
  static bool get isSupported => false;

  static Stream<Uri> get taps => const Stream.empty();

  static Future<bool> any() async => false;

  static Future<bool> add(HomeWidgetKind kind) async => false;

  static Future<void> setUp(S s, String key) async {}

  static Future<void> showFamily(
    String title,
    List<WidgetPerson> people, {
    Map<String, Uint8List?>? photos,
  }) async {}

  static Future<void> clear() async {}
}
