import 'package:flutter/material.dart';

/// A fitting icon for a place, from the words in its name.
IconData placeIcon(String name) {
  bool has(List<String> words) => words.any(name.contains);
  if (has(['بيت', 'منزل', 'دار'])) return Icons.home_rounded;
  if (has(['مدرس', 'جامعة', 'روضة', 'كلية'])) return Icons.school_rounded;
  if (has(['دوام', 'شغل', 'عمل', 'مكتب'])) return Icons.work_rounded;
  if (has(['مسجد'])) return Icons.mosque_rounded;
  if (has(['نادي', 'جيم'])) return Icons.fitness_center_rounded;
  if (has(['مستشف', 'عياد'])) return Icons.local_hospital_rounded;
  return Icons.place_rounded;
}
