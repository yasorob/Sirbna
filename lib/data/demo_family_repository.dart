import 'dart:async';

import 'package:latlong2/latlong.dart';

import 'family_repository.dart';
import 'models.dart';

/// A made-up family in Riyadh, so the app can be tried without a server.
class DemoFamilyRepository implements FamilyRepository {
  static const home = LatLng(24.7743, 46.6386);
  static const school = LatLng(24.7812, 46.6502);
  static const _work = LatLng(24.7584, 46.6581);
  static const _steps = 24;

  final _members = StreamController<List<Member>>.broadcast();
  final _replies = StreamController<QuickReply>.broadcast();
  final _pending = <Timer>[];
  Timer? _ticker;
  int _step = 0;

  late List<Member> _family = _initialFamily();

  static List<Member> _initialFamily() {
    final now = DateTime.now();
    return [
      Member(
        id: 'me',
        name: 'أنا',
        position: home,
        updatedAt: now,
        isMe: true,
      ),
      Member(
        id: 'mom',
        name: 'أمي',
        position: home,
        updatedAt: now,
        battery: 81,
      ),
      Member(
        id: 'dad',
        name: 'أبوي',
        position: _work,
        updatedAt: now,
        battery: 62,
      ),
      Member(
        id: 'sara',
        name: 'سارة',
        position: school,
        updatedAt: now,
        battery: 14,
      ),
    ];
  }

  @override
  bool get isDemo => true;

  @override
  Stream<List<Member>> watchMembers() => _members.stream;

  @override
  Stream<QuickReply> watchReplies() => _replies.stream;

  @override
  Future<void> start() async {
    _emit();
    _ticker ??= Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  /// Dad drives home from work, then Sara comes home from school.
  void _tick() {
    if (_step >= _steps * 2) {
      _ticker?.cancel();
      return;
    }
    _step++;
    if (_step <= _steps) {
      _move('dad', _between(_work, home, _step / _steps));
    } else {
      _move('sara', _between(school, home, (_step - _steps) / _steps));
    }
    _emit();
  }

  static LatLng _between(LatLng a, LatLng b, double t) => LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );

  void _move(String id, LatLng to) {
    final now = DateTime.now();
    _family = [
      for (final m in _family) m.id == id ? m.moveTo(to, now) : m,
    ];
  }

  void _emit() {
    if (!_members.isClosed) _members.add(List.unmodifiable(_family));
  }

  @override
  Future<void> updateMyLocation(LatLng position) async {
    _move('me', position);
    _emit();
  }

  @override
  Future<void> setPausedUntil(DateTime? until) async {
    _family = [
      for (final m in _family) m.isMe ? m.withPause(until) : m,
    ];
    _emit();
  }

  @override
  Future<void> askWhereEveryoneIs() async {
    void later(int seconds, String name, String text) {
      _pending.add(
        Timer(Duration(seconds: seconds), () {
          if (_replies.isClosed) return;
          _replies.add(QuickReply(memberName: name, text: text));
        }),
      );
    }

    later(2, 'أمي', 'بالبيت');
    later(5, 'أبوي', 'بالطريق');
  }

  /// Does nothing on purpose. The screen tells the person that no one was
  /// alerted.
  @override
  Future<void> sendSos(LatLng position) async {}

  @override
  Future<void> dispose() async {
    _ticker?.cancel();
    for (final timer in _pending) {
      timer.cancel();
    }
    await _members.close();
    await _replies.close();
  }
}
