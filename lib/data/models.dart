import 'package:latlong2/latlong.dart';

/// One person in the family.
class Member {
  const Member({
    required this.id,
    required this.name,
    required this.position,
    required this.updatedAt,
    this.isMe = false,
    this.battery,
    this.pausedUntil,
  });

  final String id;
  final String name;
  final LatLng position;
  final DateTime updatedAt;
  final bool isMe;

  /// Battery percentage, when the phone shares it.
  final int? battery;

  /// Set while this person has chosen to stop sharing for a while.
  final DateTime? pausedUntil;

  bool isPausedAt(DateTime now) => pausedUntil?.isAfter(now) ?? false;

  /// Two letters, because many Arabic family names start with the same one.
  String get initials => name.length <= 2 ? name : name.substring(0, 2);

  Member moveTo(LatLng position, DateTime at, {int? battery}) => Member(
        id: id,
        name: name,
        position: position,
        updatedAt: at,
        isMe: isMe,
        battery: battery ?? this.battery,
        pausedUntil: pausedUntil,
      );

  Member withPause(DateTime? until) => Member(
        id: id,
        name: name,
        position: position,
        updatedAt: updatedAt,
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

  factory Place.fromJson(Map<String, dynamic> json) => Place(
        id: json['id'] as String,
        name: json['name'] as String,
        center: LatLng(
          (json['lat'] as num).toDouble(),
          (json['lng'] as num).toDouble(),
        ),
        radius: (json['radius'] as num).toDouble(),
        alerts: json['alerts'] as bool,
      );

  final String id;
  final String name;
  final LatLng center;

  /// In meters.
  final double radius;

  /// Whether arriving and leaving shows an alert.
  final bool alerts;

  Place copyWith({bool? alerts}) => Place(
        id: id,
        name: name,
        center: center,
        radius: radius,
        alerts: alerts ?? this.alerts,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'lat': center.latitude,
        'lng': center.longitude,
        'radius': radius,
        'alerts': alerts,
      };
}

enum EventType { arrived, left }

/// One line in the history: someone arrived at or left a place.
class FamilyEvent {
  const FamilyEvent({
    required this.memberName,
    required this.placeName,
    required this.type,
    required this.at,
  });

  factory FamilyEvent.fromJson(Map<String, dynamic> json) => FamilyEvent(
        memberName: json['member'] as String,
        placeName: json['place'] as String,
        type: EventType.values.byName(json['type'] as String),
        at: DateTime.parse(json['at'] as String),
      );

  final String memberName;
  final String placeName;
  final EventType type;
  final DateTime at;

  /// Worded without a gendered verb, because the app doesn't ask for gender.
  String get title => type == EventType.arrived
      ? '$memberName: وصول إلى $placeName'
      : '$memberName: خروج من $placeName';

  Map<String, dynamic> toJson() => {
        'member': memberName,
        'place': placeName,
        'type': type.name,
        'at': at.toIso8601String(),
      };
}

/// A reply to "وينكم؟".
class QuickReply {
  const QuickReply({required this.memberName, required this.text});

  final String memberName;
  final String text;
}
