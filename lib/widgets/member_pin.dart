import 'package:flutter/material.dart';

import '../brand/looks.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../theme.dart';

/// The brand pin with a person's mark or a number in it, and a name under its tip.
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

  /// What sits in the pin's head.
  final Widget mark;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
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
                  child: mark,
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
              color: context.palette.surface,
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
    ),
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

/// A person in a circle, for lists and chat.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.member,
    required this.color,
    this.radius = 22,
  });

  final Member member;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          // Navy on navy would disappear at night.
          border: Theme.of(context).brightness == Brightness.dark
              ? Border.all(color: Colors.white54, width: 1.2)
              : null,
        ),
        child: PersonMark(
          avatar: member.avatar,
          initials: member.initials,
          size: radius * 0.72,
        ),
      );
}
