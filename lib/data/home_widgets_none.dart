import 'dart:typed_data';

import '../l10n/strings.dart';
import 'home_widgets.dart';

/// Only Android has home screen widgets for this app.
class HomeWidgets {
  static bool get isSupported => false;

  static Future<String?> takeShared() async => null;

  static Future<Uri?> takeTap() async => null;

  static Future<void> giveBack(Uri tapped) async {}

  static Future<bool> any() async => false;

  static Future<bool> add(HomeWidgetKind kind) async => false;

  static Future<void> setUp(S s, String key) async {}

  static Future<void> showFamily(
    String title,
    List<WidgetPerson> people, {
    Map<String, Uint8List?>? photos,
  }) async {}

  static Future<void> showLines(List<WidgetLine> lines) async {}

  static void listen(void Function() tapped) {}

  static Future<void> clear() async {}
}
