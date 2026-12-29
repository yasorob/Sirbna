import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../theme.dart';

/// A code to read out or copy, in groups of four.
class CodeCard extends StatelessWidget {
  const CodeCard({super.key, required this.code, this.canCopy = true});

  final String code;
  final bool canCopy;

  static String grouped(String code) =>
      RegExp('.{1,4}').allMatches(code).map((m) => m[0]).join(' ');

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      decoration: BoxDecoration(
        color: palette.soft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SelectableText(
              grouped(code),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: palette.accent,
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ),
          if (canCopy)
            TextButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: code));
                messenger.showSnackBar(SnackBar(content: Text(s.copied)));
              },
              icon: const Icon(Icons.copy_rounded, size: 20),
              label: Text(s.copy),
            ),
        ],
      ),
    );
  }
}
