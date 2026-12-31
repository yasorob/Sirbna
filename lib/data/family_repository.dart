import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'background_watch.dart';
import 'models.dart';
import 'plans.dart';

enum FamilyError {
  offline,
  badCode,
  familyFull,
  nameTaken,
  tooSoon,
  adminOnly,
  notAllowed,
  lastAdmin,
  busy,
  callOver,
  paused,
  alreadyThere,
  meetupOver,
  badTime,
  tooMany,
  notYours,
  notShared,
  tooBig,
  other,
}

/// The only exception a [FamilyRepository] throws. S.error words it.
class FamilyException implements Exception {
  const FamilyException(this.error);

  final FamilyError error;

  @override
  String toString() => 'FamilyException(${error.name})';
}

/// Everything the app needs from a server. The screens never see which one.
abstract class FamilyRepository {
  /// Null when this phone isn't in a family.
  Future<Family?> currentFamily();

  Future<Family> createFamily(String familyName, String myName);

  Future<Family> joinFamily(String code, String myName);

  /// Comes back as the same person, after deleting the app or on a new phone.
  Future<Family> rejoinFamily(String code);

  /// Makes a new code. The old one stops working.
  Future<Family> renewInvite();

  Future<void> renameFamily(String name);

  /// Also erases this person's data from the server. With [keep], the family
  /// of the last person to leave waits for a week instead, and this returns
  /// the code that brings it back.
  Future<String?> leaveFamily({bool keep = false});

  Future<void> removeMember(String memberId);

  Future<void> setAdmin(String memberId, bool isAdmin);

  Future<void> setRole(String memberId, Role role);

  /// Null for what comes with the role.
  Future<void> setRights(String memberId, Set<Right>? rights);

  Future<void> updateProfile({
    required String name,
    required int? color,
    required String? avatar,
    required String? phone,
  });

  /// This person's own photo, as a small JPEG. Null takes it away.
  Future<void> setPhoto(Uint8List? jpeg);

  /// The code this person keeps, to come back with.
  Future<String> myReturnCode();

  /// Replaces it, for when others have seen it.
  Future<String> newReturnCode();

  /// A one-day code for someone else who lost theirs.
  Future<String> makeReturnCode(String memberId);

  Stream<List<Member>> watchMembers();

  Stream<List<Place>> watchPlaces();

  /// The last 30 days, newest first.
  Stream<List<FamilyEvent>> watchEvents();

  /// The chat, newest first. Has as many lines as [loadOlderMessages] asked for.
  Stream<List<FamilyMessage>> watchChat();

  /// Private messages between me and someone, newest first. They have numbers
  /// from the same count as the family's, so deleting, reacting and reading a
  /// photo work on both.
  Stream<List<FamilyMessage>> watchDirect();

  Stream<List<Reaction>> watchReactions();

  /// The calls for help of the last hour that weren't cancelled.
  Stream<List<FamilyMessage>> watchSos();

  /// This person's own calls of the last day, newest first.
  Stream<List<CallInfo>> watchCalls();

  /// The family itself changed, such as its name.
  Stream<void> watchFamily();

  /// Follows the family live, until [stop].
  Future<void> start();

  Future<void> refresh();

  Future<void> stop();

  /// [speed] is in km/h.
  Future<void> updateMyLocation(LatLng position, {int? battery, int? speed});

  Future<void> setPausedUntil(DateTime? until);

  Future<void> askWhereEveryoneIs();

  Future<void> sendReply(String text);

  /// Returns the new message's id. With [toId] only that person gets it.
  Future<int> sendMessage(
    String text, {
    int? replyTo,
    LatLng? position,
    String? toId,
  });

  /// Returns the new message's id. [seconds] is for a voice note.
  Future<int> sendMedia(
    MediaKind kind,
    Uint8List bytes, {
    int? seconds,
    int? replyTo,
    String? toId,
  });

  /// Null when it is no longer kept.
  Future<Uint8List?> media(int messageId);

  Future<void> deleteMessage(int id);

  /// Null takes the reaction back.
  Future<void> react(int messageId, String? emoji);

  Future<void> markRead(int upTo);

  /// I have seen what this person wrote to me in private.
  Future<void> markDirectRead(String otherId, int upTo);

  Future<void> loadOlderMessages();

  Future<void> loadOlderDirect();

  Future<void> sendSos(LatLng? position);

  /// Ends this person's own call for help, on every phone.
  Future<void> cancelSos();

  /// Adds a place, or changes it when it has an id.
  Future<void> savePlace(Place place);

  Future<void> removePlace(String placeId);

  Future<String> startCall(String memberId, String offer);

  Future<void> answerCall(String callId, String answer);

  Future<void> endCall(String callId);

  /// Gives this phone a key to hear the news with while the app is closed.
  Future<DeviceKey> registerDevice();

  /// For alerts through a browser while the app is closed. Null when the
  /// server can't send them.
  Future<String?> pushKey();

  Future<void> savePush({
    required String endpoint,
    required String p256dh,
    required String auth,
    required bool english,
    required bool places,
    required bool chat,
  });

  /// The servers that help two phones find each other.
  Future<List<Map<String, dynamic>>> iceServers();

  // Plans ---------------------------------------------------------------------

  /// Who is on the way, where the family meets, and what is watched for.
  Stream<Plans> watchPlans();

  Future<void> startTrip(String name, LatLng to, {double radius = 120});

  Future<void> stopTrip();

  /// Replaces the meeting point there was. [at] is null for right away.
  Future<void> setMeetup(String name, LatLng position, DateTime? at);

  Future<void> answerMeetup(bool coming);

  Future<void> endMeetup();

  Future<void> saveCheck(ArrivalCheck check);

  Future<void> deleteCheck(String id);

  /// This person's own choice. Turning it off erases what there was.
  Future<void> setRouteSharing(bool on);

  Future<DayRoute> routeOf(String memberId, DateTime from, DateTime to);

  /// For the whole family, in km/h. Null for no speed alerts.
  Future<void> setSpeedLimit(int? limit);

  /// Whether someone is looking. Behind other apps, the family's moves aren't
  /// read again each time, which would use up the free server's data.
  set awake(bool awake);

  Future<void> dispose();
}
