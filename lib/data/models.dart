import 'package:latlong2/latlong.dart';

/// The family this phone belongs to, with the code that lets others in.
class Family {
  const Family({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.inviteExpiresAt,
  });

  final String id;
  final String name;
  final String inviteCode;
  final DateTime inviteExpiresAt;
}

/// One person in the family.
class Member {
  const Member({
    required this.id,
    required this.name,
    this.position,
    this.updatedAt,
    this.isMe = false,
    this.battery,
    this.pausedUntil,
  });

  final String id;
  final String name;

  /// Null until this person shares a location, and while they are paused.
  final LatLng? position;
  final DateTime? updatedAt;
  final bool isMe;

  /// Battery percentage, when the phone shares it.
  final int? battery;

  /// Set while this person has chosen to stop sharing for a while.
  final DateTime? pausedUntil;

  bool isPausedAt(DateTime now) => pausedUntil?.isAfter(now) ?? false;

  /// Two letters, because many Arabic family names start with the same one.
  String get initials => name.length <= 2 ? name : name.substring(0, 2);

  String get label => isMe ? '$name (أنا)' : name;

  Member withPause(DateTime? until) => Member(
        id: id,
        name: name,
        position: until == null ? position : null,
        updatedAt: until == null ? updatedAt : null,
        isMe: isMe,
        battery: battery,
        pausedUntil: until,
      );
}

/// A saved place, such as home or school. There is no limit on how many.
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.center,
    this.radius = 150,
    this.alerts = true,
  });

  final String id;
  final String name;
  final LatLng center;

  /// In meters.
  final double radius;

  /// Whether arriving and leaving shows an alert.
  final bool alerts;
}

enum EventType { arrived, left }

/// One line in the history: someone arrived at or left a place.
class FamilyEvent {
  const FamilyEvent({
    required this.id,
    required this.memberName,
    required this.placeName,
    required this.type,
    required this.at,
    this.isMine = false,
    this.alert = true,
  });

  final int id;
  final String memberName;
  final String placeName;
  final EventType type;
  final DateTime at;
  final bool isMine;
  final bool alert;

  /// Worded without a gendered verb, because the app doesn't ask for gender.
  String get title => type == EventType.arrived
      ? '$memberName: وصول إلى $placeName'
      : '$memberName: خروج من $placeName';
}

enum MessageKind { ask, reply, sos }

/// "وينكم؟", a reply to it, or a call for help.
class FamilyMessage {
  const FamilyMessage({
    required this.id,
    required this.kind,
    required this.memberId,
    required this.memberName,
    required this.at,
    this.isMine = false,
    this.text,
    this.position,
  });

  final int id;
  final MessageKind kind;
  final String memberId;
  final String memberName;
  final DateTime at;
  final bool isMine;
  final String? text;

  /// Only for a call for help, and only when the phone knew where it was.
  final LatLng? position;
}
