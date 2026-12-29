import 'package:flutter/material.dart';

import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../theme.dart';

const _memberColors = [
  SirbnaColors.teal,
  SirbnaColors.navy,
  Color(0xFF7A3E8E),
  Color(0xFFB4462F),
  Color(0xFF2F62B5),
];

Color memberColor(int index) => _memberColors[index % _memberColors.length];

/// A person on the map: name on top, pin below with its tip on the location.
class MemberPin extends StatelessWidget {
  const MemberPin({
    super.key,
    required this.member,
    required this.color,
    required this.paused,
  });

  static const width = 110.0;
  static const height = 100.0;

  final Member member;
  final Color color;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final pinColor = paused ? SirbnaColors.slate : color;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            member.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 3),
        SizedBox(
          width: 47,
          height: 66,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              SirbnaPin(height: 66, color: pinColor, solid: true),
              Positioned(
                top: 9,
                child: Text(
                  member.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
