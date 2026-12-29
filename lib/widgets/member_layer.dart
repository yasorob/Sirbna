import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import 'member_pin.dart';

/// The people on the map.
///
/// GPS can't tell apart two phones a few meters from each other, so people who
/// are that close share one pin with both names. So do pins that would cover
/// each other, until the map is zoomed in.
class MemberLayer extends StatelessWidget {
  const MemberLayer({super.key, required this.store, this.onTap});

  /// In meters.
  static const sameSpot = 40.0;
  static const _distance = Distance();

  final FamilyStore store;
  final ValueChanged<List<Member>>? onTap;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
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
        groups.add(_Group(position, spot, lookColor(member.color, i), [member]));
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
            child: GestureDetector(
              onTap: onTap == null ? null : () => onTap!(group.members),
              child: MemberPin(
                photo: group.members.length == 1
                    ? group.members.single.photo
                    : null,
                isOld: group.members.every(store.isStale),
                mark: group.members.length == 1
                    ? PersonMark(
                        avatar: group.members.single.avatar,
                        initials: group.members.single.initials,
                        size: 20,
                      )
                    : PersonMark(
                        avatar: null,
                        initials: '${group.members.length}',
                        size: 20,
                      ),
                label: group.members.length == 1 &&
                        store.isStale(group.members.single)
                    ? '${group.label(s)} · '
                        '${s.ago(group.members.single.updatedAt!, store.now)}'
                    : group.label(s),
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

  String label(S s) {
    final names = [
      for (final m in members)
        if (m.isMe) s.me else m.name,
    ];
    if (names.length == 1) return names.single;
    final first = s.and(names[0], names[1]);
    return names.length == 2 ? first : '$first +${names.length - 2}';
  }
}
