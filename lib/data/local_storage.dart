import 'package:shared_preferences/shared_preferences.dart';

/// Small key and value storage on the phone.
abstract class LocalStorage {
  Future<String?> read(String key);

  Future<void> write(String key, String? value);
}

class PrefsStorage implements LocalStorage {
  @override
  Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String key, String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }
}
