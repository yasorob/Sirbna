import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/family_store.dart';
import '../data/models.dart';
import '../theme.dart';
import 'member_pin.dart';

/// The people on the map.
///
/// GPS can't tell apart two phones a few meters from each other, so people who
/// are that close share one pin with both names. So do pins that would cover
/// each other, until the map is zoomed in.
class MemberLayer extends StatelessWidget {
  const MemberLayer({super.key, required this.store});

  /// In meters.
  static const sameSpot = 40.0;
  static const _distance = Distance();

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final groups = <_Group>[];
    for (final (i, member) in store.members.indexed) {
      final position = member.isMe
          ? store.myPosition ?? member.position
          : member.position;
      if (position == null || member.isPausedAt(store.now)) continue;
      final spot = camera.latLngToScreenOffset(position);
      final near = groups.where((g) {
        final gap = g.spot - spot;
        return (gap.dx.abs() < 46 && gap.dy.abs() < 52) ||
            _distance.as(LengthUnit.Meter, g.position, position) < sameSpot;
      }).firstOrNull;
      if (near == null) {
        groups.add(_Group(position, spot, memberColor(i), [member]));
      } else {
        near.members.add(member);
      }
    }
    return MarkerLayer(
      markers: [
        for (final group in groups)
          Marker(
            point: group.center(store),
            width: MemberPin.width,
            height: MemberPin.height,
            child: IgnorePointer(
              child: MemberPin(
                mark: group.members.length == 1
                    ? group.members.single.initials
                    : '${group.members.length}',
                label: group.label,
                color: group.members.length == 1
                    ? group.color
                    : SirbnaColors.tealDark,
              ),
            ),
          ),
      ],
    );
  }
}

class _Group {
  _Group(this.position, this.spot, this.color, this.members);

  final LatLng position;
  final Offset spot;
  final Color color;
  final List<Member> members;

  LatLng center(FamilyStore store) {
    var lat = 0.0;
    var lng = 0.0;
    for (final m in members) {
      final at = m.isMe ? store.myPosition ?? m.position! : m.position!;
      lat += at.latitude;
      lng += at.longitude;
    }
    return LatLng(lat / members.length, lng / members.length);
  }

  String get label {
    if (members.length == 1) {
      return members.single.isMe ? 'أنا' : members.single.name;
    }
    final names = [
      for (final m in members)
        if (m.isMe) 'أنا' else m.name,
    ];
    if (names.length == 2) return '${names[0]} و${names[1]}';
    return '${names[0]} و${names[1]} +${names.length - 2}';
  }
}
