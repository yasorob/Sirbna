import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this phone, which calls for help were already closed.
abstract class SeenAlerts {
  Future<Set<int>> load();

  Future<void> save(Set<int> ids);
}

class PrefsSeenAlerts implements SeenAlerts {
  static const _key = 'closed_sos';
  static const _keep = 50;

  @override
  Future<Set<int>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final id in prefs.getStringList(_key) ?? const <String>[])
        ?int.tryParse(id),
    };
  }

  @override
  Future<void> save(Set<int> ids) async {
    final newest = ids.toList()..sort((a, b) => b.compareTo(a));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      [for (final id in newest.take(_keep)) '$id'],
    );
  }
}
