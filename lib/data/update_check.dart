import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// This build. Has to match pubspec.yaml, which a test checks.
const appVersion = '0.16.0';
const appBuild = 30;

/// Notices when a newer version is out. It installs over this one, with
/// everything kept, so nobody has to delete the app to update it.
class UpdateCheck extends ChangeNotifier {
  /// Turned on by main(), so that tests stay off the network.
  static bool enabled = false;

  /// Written by every web build, together with the APK.
  static final _latest = Uri.parse('https://yasorob.github.io/Sirbna/version.json');
  static const _pause = Duration(minutes: 10);

  DateTime? _checkedAt;
  bool _gone = false;
  int _out = appBuild;
  int _closed = appBuild;

  /// Whether to tell the person now.
  bool get isOut => _out > _closed;

  /// The newest build there is, or null when nobody answers.
  static Future<int?> latestBuild() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      final answer = await http
          .get(_latest.replace(query: 't=$now'))
          .timeout(const Duration(seconds: 10));
      return answer.statusCode == 200
          ? readBuild(utf8.decode(answer.bodyBytes))
          : null;
    } on Object catch (e) {
      debugPrint('No news about updates: $e');
      return null;
    }
  }

  @visibleForTesting
  static int? readBuild(String json) {
    final version = jsonDecode(json) as Map<String, dynamic>;
    return int.tryParse('${version['build_number']}');
  }

  Future<void> check() async {
    final last = _checkedAt;
    final now = DateTime.now();
    if (!enabled || (last != null && now.difference(last) < _pause)) return;
    _checkedAt = now;
    final build = await latestBuild();
    if (build == null) {
      _checkedAt = null;
    } else if (!_gone) {
      report(build);
    }
  }

  @visibleForTesting
  void report(int build) {
    _out = build;
    notifyListeners();
  }

  /// Until the app is opened again, or an even newer one is out.
  void close() {
    _closed = _out;
    notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}
