import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'background_watch.dart';
import 'models.dart';

enum FamilyError {
  offline,
  badCode,
  familyFull,
  nameTaken,
  tooSoon,
  adminOnly,
  lastAdmin,
  busy,
  callOver,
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

  Future<void> updateMyLocation(LatLng position, {int? battery});

  Future<void> setPausedUntil(DateTime? until);

  Future<void> askWhereEveryoneIs();

  Future<void> sendReply(String text);

  /// Returns the new message's id.
  Future<int> sendMessage(String text, {int? replyTo, LatLng? position});

  Future<void> deleteMessage(int id);

  /// Null takes the reaction back.
  Future<void> react(int messageId, String? emoji);

  Future<void> markRead(int upTo);

  Future<void> loadOlderMessages();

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

  /// The servers that help two phones find each other.
  Future<List<Map<String, dynamic>>> iceServers();

  Future<void> dispose();
}
