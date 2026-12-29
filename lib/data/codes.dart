/// The two kinds of codes, by length. See supabase/migrations.
const inviteCodeLength = 10;
const returnCodeLength = 16;

/// Finds the code in what someone typed or pasted: with the spaces it is shown
/// with, with Arabic digits, or somewhere in a whole invitation.
String readCode(String text) {
  final latin = text
      .replaceAllMapped(
        RegExp('[٠-٩]'),
        (m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
      )
      .replaceAllMapped(
        RegExp('[۰-۹]'),
        (m) => '${m[0]!.codeUnitAt(0) - 0x06F0}',
      )
      .toUpperCase();
  const gap = r'[ \-]?';
  const four = '[0-9A-F]{4}';
  const alone = '(?![0-9A-Z])';
  for (final shape in [
    '(?<![0-9A-Z])$four$gap$four$gap$four$gap$four$alone',
    '(?<![0-9A-Z])$four$gap$four$gap[0-9A-F]{2}$alone',
  ]) {
    final found = RegExp(shape).allMatches(latin).lastOrNull;
    if (found != null) return _plain(found[0]!);
  }
  return _plain(latin);
}

String _plain(String text) => text.replaceAll(RegExp('[^0-9A-Z]'), '');
