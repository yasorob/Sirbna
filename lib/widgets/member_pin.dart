import 'dart:typed_data';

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
    this.photo,
    this.isOld = false,
  });

  static const width = 150.0;
  static const height = 164.0;
  static const _pinHeight = 78.0;

  /// What sits in the pin's head.
  final Widget mark;
  final String label;
  final Color color;

  /// Fills the pin's head instead of the mark.
  final Uint8List? photo;

  /// Fades a pin that shows where someone was, not where they are.
  final bool isOld;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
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
          child: Opacity(
            opacity: isOld ? 0.55 : 1,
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
                if (photo == null)
                  Positioned(top: 10, child: mark)
                else
                  Positioned(
                    top: 4.5,
                    child: PersonPhoto(photo: photo, size: 46.5),
                  ),
              ],
            ),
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
                fontSize: 14,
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
  Widget build(BuildContext context) {
    final photo = member.photo;
    return Container(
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
        // The person's color stays around the photo as a ring.
        child: photo == null
            ? PersonMark(
                avatar: member.avatar,
                initials: member.initials,
                size: radius * 0.72,
              )
            : PersonPhoto(photo: photo, size: radius * 1.84),
      );
  }
}

class PersonPhoto extends StatelessWidget {
  const PersonPhoto({super.key, required this.photo, required this.size});

  final Uint8List photo;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
        child: Image.memory(
          photo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => SizedBox.square(dimension: size),
        ),
      );
}
