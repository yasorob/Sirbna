import 'package:flutter/material.dart';

import '../app.dart';

/// Switches between Arabic and English. Each is named in its own words.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: color),
      onPressed: () => settings.language = settings.isEnglish ? 'ar' : 'en',
      icon: const Icon(Icons.language_rounded),
      label: Text(settings.isEnglish ? 'العربية' : 'English'),
    );
  }
}
