import 'package:latlong2/latlong.dart';

import 'models.dart';

enum FamilyError { offline, badCode, familyFull, tooSoon, other }

/// The only exception a [FamilyRepository] throws.
class FamilyException implements Exception {
  const FamilyException(this.error);

  final FamilyError error;

  String get message => switch (error) {
        FamilyError.offline => 'ما في اتصال. تأكد من النت وجرّب مرة ثانية.',
        FamilyError.badCode => 'الرمز غلط أو انتهى. اطلب رمز جديد.',
        FamilyError.familyFull => 'العيلة وصلت 20 شخص، وهذا الحد الأقصى.',
        FamilyError.tooSoon => 'سألتهم قبل شوي. انتظر ثواني.',
        FamilyError.other => 'صار خطأ. جرّب مرة ثانية.',
      };

  @override
  String toString() => 'FamilyException(${error.name})';
}

/// Everything the app needs from a server. The screens never see which one.
abstract class FamilyRepository {
  /// Null when this phone hasn't joined a family.
  Future<Family?> currentFamily();

  Future<Family> createFamily(String familyName, String myName);

  Future<Family> joinFamily(String code, String myName);

  /// Makes a new code. The old one stops working.
  Future<Family> renewInvite();

  /// Also erases this person's data from the server.
  Future<void> leaveFamily();

  Stream<List<Member>> watchMembers();

  Stream<List<Place>> watchPlaces();

  /// The last 30 days, newest first.
  Stream<List<FamilyEvent>> watchEvents();

  /// Questions and replies, each once, as they come in.
  Stream<FamilyMessage> watchMessages();

  /// The calls for help of the last hour that weren't cancelled.
  Stream<List<FamilyMessage>> watchSos();

  /// Follows the family live, until [stop].
  Future<void> start();

  Future<void> refresh();

  Future<void> stop();

  Future<void> updateMyLocation(LatLng position, {int? battery});

  Future<void> setPausedUntil(DateTime? until);

  Future<void> askWhereEveryoneIs();

  Future<void> sendReply(String text);

  Future<void> sendSos(LatLng? position);

  /// Ends this person's own call, on every phone.
  Future<void> cancelSos();

  Future<void> addPlace(String name, LatLng center, double radius);

  Future<void> setPlaceAlerts(String placeId, bool on);

  Future<void> removePlace(String placeId);

  Future<void> dispose();
}
