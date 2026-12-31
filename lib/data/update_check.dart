import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// This build. Has to match pubspec.yaml, which a test checks.
const appVersion = '0.10.1';
const appBuild = 18;

/// Notices when a newer version is out. It installs over this one, with
/// everything kept, so nobody has to delete the app to update it.
class UpdateCheck extends ChangeNotifier {
  /// Turned on by main(), so that tests stay off the network.
  static bool enabled = false;

  /// Written by every web build, together with the APK.
  static final _latest = Uri.parse('https://yasorob.github.io/Sirbna/version.json');
  static const _pause = Duration(hours: 3);

  DateTime? _checkedAt;
  bool _closed = false;
  bool _isOut = false;

  /// Whether to tell the person now.
  bool get isOut => _isOut && !_closed;

  Future<void> check() async {
    final last = _checkedAt;
    final now = DateTime.now();
    if (!enabled || (last != null && now.difference(last) < _pause)) return;
    _checkedAt = now;
    try {
      final answer = await http
          .get(_latest.replace(query: 't=${now.millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 10));
      if (answer.statusCode == 200) report(utf8.decode(answer.bodyBytes));
    } on Object catch (e) {
      debugPrint('No news about updates: $e');
      _checkedAt = null;
    }
  }

  @visibleForTesting
  void report(String json) {
    final version = jsonDecode(json) as Map<String, dynamic>;
    final build = int.tryParse('${version['build_number']}') ?? 0;
    _isOut = build > appBuild;
    notifyListeners();
  }

  /// Until the app is opened again.
  void close() {
    _closed = true;
    notifyListeners();
  }
}
