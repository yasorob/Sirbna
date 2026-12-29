/// A short, friendly Arabic label for how long ago something happened.
String agoLabel(DateTime at, DateTime now) {
  final minutes = now.difference(at).inMinutes;
  if (minutes < 1) return 'الحين';
  if (minutes < 60) return 'قبل $minutes د';
  if (minutes < 24 * 60) return 'قبل ${minutes ~/ 60} س';
  return 'قبل ${minutes ~/ (24 * 60)} يوم';
}

/// How far away someone is. Below 40 meters GPS can't tell, so it says so.
String distanceLabel(double meters) {
  if (meters < 40) return 'جنبك';
  if (meters < 1000) return 'على بعد ${(meters / 10).round() * 10} م';
  final km = meters / 1000;
  return 'على بعد ${km < 10 ? km.toStringAsFixed(1) : km.round()} كم';
}

String clockLabel(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';
