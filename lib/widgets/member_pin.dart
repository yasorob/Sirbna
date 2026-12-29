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

/// The brand pin with a letter or a number in it, and a name under its tip.
///
/// The tip is at the exact center of the box, so a marker centered on a
/// location points right at it.
class MemberPin extends StatelessWidget {
  const MemberPin({
    super.key,
    required this.mark,
    required this.label,
    required this.color,
  });

  static const width = 150.0;
  static const height = 164.0;
  static const _pinHeight = 78.0;

  final String mark;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        const Positioned(
          top: height / 2 - 5,
          child: _GroundDot(),
        ),
        Positioned(
          bottom: height / 2,
          child: SizedBox(
            width: _pinHeight * 200 / 281,
            height: _pinHeight,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                SirbnaPin(
                  height: _pinHeight,
                  color: color,
                  solid: true,
                  raised: true,
                ),
                Positioned(
                  top: 10,
                  child: Text(
                    mark,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: height / 2 + 9,
          child: Container(
            constraints: const BoxConstraints(maxWidth: width),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(color: Color(0x2612304A), blurRadius: 8),
              ],
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.6,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GroundDot extends StatelessWidget {
  const _GroundDot();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0x4012304A),
          borderRadius: BorderRadius.all(Radius.elliptical(12, 5)),
        ),
        child: SizedBox(width: 24, height: 10),
      );
}

/// The round letter used in lists.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.member, required this.color});

  final Member member;
  final Color color;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 22,
        backgroundColor: color,
        foregroundColor: Colors.white,
        child: Text(
          member.initials,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      );
}
