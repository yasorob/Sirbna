import 'package:latlong2/latlong.dart';

import 'models.dart';

/// Everything the app needs from a server.
///
/// The screens only know this class, so the demo data can be replaced by a
/// real server without touching them.
abstract class FamilyRepository {
  /// True when nothing leaves the phone. The app then says so on screen,
  /// above all next to the emergency button.
  bool get isDemo;

  Stream<List<Member>> watchMembers();

  Stream<QuickReply> watchReplies();

  Future<void> start();

  Future<void> updateMyLocation(LatLng position);

  Future<void> setPausedUntil(DateTime? until);

  Future<void> askWhereEveryoneIs();

  Future<void> sendSos(LatLng position);

  Future<void> dispose();
}
