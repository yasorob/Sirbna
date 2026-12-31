import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

/// The family this phone belongs to, with the code that lets others in.
class Family {
  const Family({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.inviteExpiresAt,
    this.speedLimit,
  });

  final String id;
  final String name;
  final String inviteCode;
  final DateTime inviteExpiresAt;

  /// In km/h. Null when the family doesn't want speed alerts.
  final int? speedLimit;
}

/// What someone is in the family. An admin can always do everything.
enum Role { admin, deputy, member, child }

/// What an admin can allow or not for each person. The server checks them too.
/// See supabase/migrations.
enum Right { places, invite, checks, meet, messages, people, family, leave }

const _member = {Right.places, Right.invite, Right.checks, Right.meet};

/// What comes with a role until an admin changes it for someone.
Set<Right> rightsOf(Role role) => switch (role) {
      Role.admin => {...Right.values},
      Role.deputy => {
          ..._member,
          Right.messages,
          Right.people,
          Right.family,
          Right.leave,
        },
      Role.member => {..._member, Right.leave},
      Role.child => {Right.meet},
    };

/// One person in the family.
class Member {
  const Member({
    required this.id,
    required this.name,
    this.position,
    this.updatedAt,
    this.isMe = false,
    this.isAdmin = false,
    Role role = Role.member,
    this.ownRights,
    this.battery,
    this.pausedUntil,
    this.color,
    this.avatar,
    this.photo,
    this.phone,
    this.lastRead = 0,
    this.sharesRoute = false,
  }) : _role = role;

  final String id;
  final String name;

  /// Null until this person shares a location, and while they are paused.
  final LatLng? position;
  final DateTime? updatedAt;
  final bool isMe;
  final bool isAdmin;
  final Role _role;
  Role get role => isAdmin ? Role.admin : _role;

  /// Set when an admin changed what comes with the role.
  final Set<Right>? ownRights;

  Set<Right> get rights => isAdmin
      ? {...Right.values}
      : {
          ...ownRights ?? rightsOf(role),
          // Only a child needs to be allowed to leave.
          if (role != Role.child) Right.leave,
        };

  bool can(Right right) => rights.contains(right);

  /// Battery percentage, when the phone shares it.
  final int? battery;

  /// Set while this person has chosen to stop sharing for a while.
  final DateTime? pausedUntil;

  /// The look this person picked. See brand/looks.dart.
  final int? color;
  final String? avatar;

  /// A small square JPEG. Shown instead of the icon.
  final Uint8List? photo;

  final String? phone;

  /// The newest chat message this person has seen.
  final int lastRead;

  /// Whether the family can see where this person went during the day.
  final bool sharesRoute;

  bool isPausedAt(DateTime now) => pausedUntil?.isAfter(now) ?? false;

  /// Two letters, because many Arabic family names start with the same one.
  String get initials => name.length <= 2 ? name : name.substring(0, 2);

  Member withPause(DateTime? until) => Member(
        id: id,
        name: name,
        position: until == null ? position : null,
        updatedAt: until == null ? updatedAt : null,
        isMe: isMe,
        isAdmin: isAdmin,
        role: _role,
        ownRights: ownRights,
        battery: battery,
        pausedUntil: until,
        color: color,
        avatar: avatar,
        photo: photo,
        phone: phone,
        lastRead: lastRead,
        sharesRoute: sharesRoute,
      );
}

/// Which changes at a place are worth an alert.
enum AlertOn { both, arrived, left }

/// A saved place, such as home or school. There is no limit on how many.
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.center,
    this.radius = 150,
    this.alerts = true,
    this.alertOn = AlertOn.both,
    this.icon,
    this.color,
  });

  /// Empty for a place that isn't saved yet.
  final String id;
  final String name;
  final LatLng center;

  /// In meters.
  final double radius;

  /// Whether this place alerts at all, and about what.
  final bool alerts;
  final AlertOn alertOn;

  /// The look the family picked. See brand/looks.dart.
  final String? icon;
  final int? color;

  Place withAlerts(bool on) => Place(
        id: id,
        name: name,
        center: center,
        radius: radius,
        alerts: on,
        alertOn: alertOn,
        icon: icon,
        color: color,
      );
}

enum EventType { arrived, left }

/// One line in the history: someone arrived at or left a place.
class FamilyEvent {
  const FamilyEvent({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.placeName,
    required this.type,
    required this.at,
    this.isMine = false,
    this.alert = true,
  });

  final int id;
  final String memberId;
  final String memberName;
  final String placeName;
  final EventType type;
  final DateTime at;
  final bool isMine;
  final bool alert;
}

enum MediaKind { photo, voice }

enum MessageKind { text, location, ask, reply, sos, system }

/// One line in the family's chat, or a call for help.
class FamilyMessage {
  const FamilyMessage({
    required this.id,
    required this.kind,
    required this.memberName,
    required this.at,
    this.memberId,
    this.isMine = false,
    this.text,
    this.extra,
    this.position,
    this.replyTo,
    this.isDeleted = false,
    this.isOver = false,
    this.media,
    this.seconds,
    this.withId,
    this.isSeen = false,
    this.emojis = const {},
  });

  final int id;
  final MessageKind kind;

  /// Null for a line about someone who has left.
  final String? memberId;
  final String memberName;
  final DateTime at;
  final bool isMine;

  /// What was written, or a code that the app puts into words.
  final String? text;

  /// The name or number a system line is about.
  final String? extra;

  /// For a shared location, and for a call for help from a phone that knew
  /// where it was.
  final LatLng? position;
  final int? replyTo;
  final bool isDeleted;

  /// For a call for help: whether it was cancelled.
  final bool isOver;

  /// For a photo or a voice note, which is read separately.
  final MediaKind? media;

  /// How long the voice note is.
  final int? seconds;

  /// For a private message: the other person. Null in the family's chat.
  final String? withId;

  /// For a private message: whether the one it was for has seen it, and who
  /// reacted with what.
  final bool isSeen;
  final Map<String, String> emojis;
}

/// A message on its way to the server.
class OutgoingMessage {
  const OutgoingMessage({
    required this.key,
    required this.text,
    required this.at,
    this.replyTo,
    this.position,
    this.failed = false,
    this.media,
    this.bytes,
    this.seconds,
    this.toId,
  });

  /// Who a private message is for. Null for the whole family.
  final String? toId;

  final int key;
  final String text;
  final DateTime at;
  final int? replyTo;
  final LatLng? position;
  final bool failed;
  final MediaKind? media;
  final Uint8List? bytes;
  final int? seconds;

  OutgoingMessage withFailed(bool failed) => OutgoingMessage(
        key: key,
        text: text,
        at: at,
        replyTo: replyTo,
        position: position,
        failed: failed,
        media: media,
        bytes: bytes,
        seconds: seconds,
        toId: toId,
      );
}

class Reaction {
  const Reaction({
    required this.messageId,
    required this.memberId,
    required this.emoji,
  });

  final int messageId;
  final String memberId;
  final String emoji;
}

enum CallStatus { ringing, active, ended, declined, missed }

/// A voice call as the server knows it.
enum CallOutcome { talked, missed, noAnswer, declined }

class CallInfo {
  const CallInfo({
    required this.id,
    required this.callerId,
    required this.calleeId,
    required this.status,
    required this.at,
    required this.isIncoming,
    this.offer,
    this.answer,
    this.answeredAt,
    this.endedAt,
  });

  final String id;
  final String callerId;
  final String calleeId;
  final CallStatus status;
  final DateTime at;
  final bool isIncoming;

  /// How each phone can be reached. Erased when the call ends.
  final String? offer;
  final String? answer;

  final DateTime? answeredAt;
  final DateTime? endedAt;

  String get otherId => isIncoming ? callerId : calleeId;

  /// How it went, once it is over.
  CallOutcome get outcome => switch (status) {
        CallStatus.declined => CallOutcome.declined,
        CallStatus.ended || CallStatus.active when answeredAt != null =>
          CallOutcome.talked,
        _ => isIncoming ? CallOutcome.missed : CallOutcome.noAnswer,
      };

  /// How long they talked.
  Duration? get length => switch ((answeredAt, endedAt)) {
        (final from?, final to?) => to.difference(from),
        _ => null,
      };
}
